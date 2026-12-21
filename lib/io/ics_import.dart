import 'package:drift/drift.dart';

import '../data/database.dart';
import '../data/event_repository.dart';
import '../data/series.dart';
import 'ics_reader.dart';

class ImportReport {
  const ImportReport({required this.added, required this.updated, required this.skipped, required this.warnings});

  final int added;
  final int updated;
  final int skipped;
  final List<String> warnings;

  int get total => added + updated;
}

/// Menyimpan hasil [parseIcs] ke database dalam satu transaksi.
///
/// Event dengan UID yang sudah ada diperbarui (impor ulang berkas yang sama
/// tidak menggandakan); yang baru ditambahkan.
Future<ImportReport> importParsed(AppDatabase db, ParsedIcs parsed) {
  return db.transaction(() async {
    final now = DateTime.now().toUtc();
    var added = 0;
    var updated = 0;
    final warnings = [...parsed.warnings];

    Future<void> writeReminders(int eventId, List<int> minutes) async {
      await (db.delete(db.reminders)..where((r) => r.eventId.equals(eventId))).go();
      for (final m in minutes.toSet()) {
        await db.into(db.reminders).insert(RemindersCompanion.insert(eventId: eventId, minutesBefore: m));
      }
    }

    final regular = parsed.events.where((e) => !e.isOverride).toList();
    final overrides = parsed.events.where((e) => e.isOverride).toList();
    final idOfUid = <String, int>{};

    for (final p in regular) {
      final uid = p.uid.isEmpty ? EventRepository.newUid() : p.uid;
      final existing =
          await (db.select(db.events)..where((e) => e.uid.equals(uid) & e.masterId.isNull())).getSingleOrNull();
      final rrule = p.rule?.toString();
      final ex = encodeExdates(p.exdateKeys);
      if (existing != null) {
        await (db.delete(db.events)..where((e) => e.masterId.equals(existing.id))).go();
        await (db.update(db.events)..where((e) => e.id.equals(existing.id))).write(EventsCompanion(
          title: Value(p.title),
          description: Value(p.description),
          location: Value(p.location),
          startUtc: Value(p.start),
          endUtc: Value(p.end),
          allDay: Value(p.allDay),
          tzid: Value(p.tzid),
          colorValue: Value(p.colorValue),
          rrule: Value(rrule),
          exdates: Value(ex),
          updatedAt: Value(now),
        ));
        await writeReminders(existing.id, p.reminders);
        idOfUid[uid] = existing.id;
        updated++;
      } else {
        final id = await db.into(db.events).insert(EventsCompanion.insert(
              uid: uid,
              title: Value(p.title),
              description: Value(p.description),
              location: Value(p.location),
              startUtc: p.start,
              endUtc: p.end,
              allDay: Value(p.allDay),
              tzid: Value(p.tzid),
              colorValue: Value(p.colorValue),
              rrule: Value(rrule),
              exdates: Value(ex),
              createdAt: now,
              updatedAt: now,
            ));
        await writeReminders(id, p.reminders);
        idOfUid[uid] = id;
        added++;
      }
    }

    for (final o in overrides) {
      final masterId = idOfUid[o.uid] ??
          (await (db.select(db.events)..where((e) => e.uid.equals(o.uid) & e.masterId.isNull())).getSingleOrNull())?.id;
      final key = keyOf(o.recurrenceKey!);
      final uid = '${o.uid}#$key';
      if (masterId == null) {
        // Tidak ada induk di berkas ini: simpan sebagai acara tunggal.
        warnings.add('Perubahan satu kemunculan "${o.title}" tanpa acara induk; diimpor sebagai acara tunggal.');
      }
      final exists = await (db.select(db.events)..where((e) => e.uid.equals(uid))).getSingleOrNull();
      if (exists != null) {
        await (db.delete(db.events)..where((e) => e.id.equals(exists.id))).go();
      }
      final id = await db.into(db.events).insert(EventsCompanion.insert(
            uid: uid,
            title: Value(o.title),
            description: Value(o.description),
            location: Value(o.location),
            startUtc: o.start,
            endUtc: o.end,
            allDay: Value(o.allDay),
            tzid: Value(o.tzid),
            colorValue: Value(o.colorValue),
            masterId: Value(masterId),
            recurrenceId: Value(masterId == null ? null : o.recurrenceKey),
            createdAt: now,
            updatedAt: now,
          ));
      await writeReminders(id, o.reminders);
      // Perubahan satu kemunculan bagian dari acara induknya, bukan acara baru.
      if (masterId == null) added++;
    }

    return ImportReport(added: added, updated: updated, skipped: parsed.skipped, warnings: warnings);
  });
}
