import 'dart:math';

import 'package:drift/drift.dart';

import '../core/date_utils.dart';
import '../core/recurrence.dart';
import '../core/tz.dart';
import 'database.dart';
import 'event_instance.dart';
import 'series.dart';

/// Cakupan perubahan/penghapusan pada acara berulang (seperti Google Calendar).
enum RecurrenceScope { thisOnly, thisAndFollowing, all }

/// Data yang disunting di formulir event. Waktu dalam waktu dinding lokal;
/// untuk event seharian, [end] eksklusif (hari terakhir + 1) dan keduanya
/// tanggal murni.
class EventDraft {
  EventDraft({
    this.id,
    this.uid,
    this.title = '',
    this.description = '',
    this.location = '',
    required this.start,
    required this.end,
    this.allDay = false,
    this.colorValue,
    List<int>? reminders,
    this.rule,
    this.originalRule,
    this.seriesId,
    this.occurrenceKey,
    this.isOverride = false,
    this.originalStart,
    this.originalEnd,
  }) : reminders = reminders ?? <int>[];

  /// Id baris yang sedang dibuka (induk seri, kemunculan yang diubah, atau
  /// event biasa); null untuk event baru.
  final int? id;
  final String? uid;
  String title;
  String description;
  String location;
  DateTime start;
  DateTime end;
  bool allDay;
  int? colorValue;

  /// Menit sebelum waktu mulai.
  List<int> reminders;

  /// Aturan perulangan hasil sunting; null = tidak berulang.
  RecurrenceRule? rule;

  /// Aturan saat formulir dibuka, untuk mendeteksi perubahan.
  final RecurrenceRule? originalRule;

  /// Id induk bila yang disunting adalah kemunculan sebuah seri.
  final int? seriesId;

  /// Kunci kemunculan asli (waktu dinding naif) pada seri.
  final DateTime? occurrenceKey;

  /// Kemunculan ini sudah punya baris sendiri (pernah diubah "acara ini saja").
  final bool isOverride;

  /// Waktu kemunculan saat formulir dibuka (lokal); dasar menghitung pergeseran.
  final DateTime? originalStart;
  final DateTime? originalEnd;

  bool get isSeriesInstance => seriesId != null;
}

class EventRepository {
  EventRepository(this.db);

  final AppDatabase db;

  // ------------------------------------------------------------- membaca

  /// Kemunculan yang bersinggungan dengan rentang lokal [from, to): event
  /// biasa, kemunculan yang diubah sendiri, dan hasil penjabaran seri berulang.
  Stream<List<EventInstance>> watchRange(DateTime from, DateTime to) {
    // Dilebarkan satu hari di kedua sisi: event seharian disimpan sebagai
    // tanggal UTC murni, sehingga bisa selisih hingga ±14 jam dari waktu lokal.
    final lo = from.toUtc().subtract(const Duration(days: 1));
    final hi = to.toUtc().add(const Duration(days: 1));
    final query = db.select(db.events)
      ..where((e) =>
          (e.rrule.isNull() & e.startUtc.isSmallerThanValue(hi) & e.endUtc.isBiggerThanValue(lo)) |
          (e.rrule.isNotNull() & e.startUtc.isSmallerThanValue(hi)))
      ..orderBy([(e) => OrderingTerm.asc(e.startUtc)]);
    return query.watch().asyncMap((rows) async {
      final masters = <Event, RecurrenceRule>{};
      final plain = <Event>[];
      for (final row in rows) {
        final rule = row.rrule == null ? null : RecurrenceRule.tryParse(row.rrule!);
        if (rule != null) {
          masters[row] = rule;
        } else {
          plain.add(row);
        }
      }

      // Kemunculan yang sudah punya baris sendiri tidak boleh muncul ganda,
      // walau barisnya dipindah keluar rentang.
      final replaced = <int, Set<int>>{};
      if (masters.isNotEmpty) {
        final ids = masters.keys.map((m) => m.id).toList();
        final overrides = await (db.select(db.events)..where((e) => e.masterId.isIn(ids))).get();
        for (final o in overrides) {
          if (o.recurrenceId != null) {
            replaced.putIfAbsent(o.masterId!, () => <int>{}).add(keyOf(naiveOf(o.recurrenceId!)));
          }
        }
      }

      final result = <EventInstance>[];
      for (final row in plain) {
        final i = instanceOf(row);
        if (i.start.isBefore(to) &&
            (i.end.isAfter(from) || (i.start == i.end && !i.start.isBefore(from)))) {
          result.add(i);
        }
      }
      masters.forEach((master, rule) {
        final skip = {...parseExdates(master.exdates), ...?replaced[master.id]};
        result.addAll(expandSeries(master, rule, skip, from, to));
      });
      return result;
    });
  }

  /// Mengubah baris database menjadi kemunculan dalam waktu dinding lokal.
  static EventInstance instanceOf(Event e) {
    final seriesId = e.masterId;
    final key = e.recurrenceId == null ? null : naiveOf(e.recurrenceId!);
    if (e.allDay) {
      // Drift mengembalikan DateTime dalam waktu lokal; tanggal kalender
      // tersimpan sebagai tengah malam UTC, jadi ubah ke UTC dulu.
      final s = e.startUtc.toUtc();
      final en = e.endUtc.toUtc();
      return EventInstance(
        event: e,
        start: DateTime(s.year, s.month, s.day),
        end: DateTime(en.year, en.month, en.day),
        seriesId: seriesId,
        occurrenceKey: key,
      );
    }
    return EventInstance(
      event: e,
      start: e.startUtc.toLocal(),
      end: e.endUtc.toLocal(),
      seriesId: seriesId,
      occurrenceKey: key,
    );
  }

  Future<Event> _event(int id) => (db.select(db.events)..where((e) => e.id.equals(id))).getSingle();

  Future<List<int>> remindersOf(int eventId) async {
    final rows = await (db.select(db.reminders)
          ..where((r) => r.eventId.equals(eventId))
          ..orderBy([(r) => OrderingTerm.asc(r.minutesBefore)]))
        .get();
    return rows.map((r) => r.minutesBefore).toList();
  }

  /// Pengingat (menit sebelum) untuk banyak baris event sekaligus.
  Future<Map<int, List<int>>> remindersForEvents(Set<int> eventIds) async {
    if (eventIds.isEmpty) return {};
    final rows = await (db.select(db.reminders)..where((r) => r.eventId.isIn(eventIds))).get();
    final out = <int, List<int>>{};
    for (final r in rows) {
      out.putIfAbsent(r.eventId, () => []).add(r.minutesBefore);
    }
    return out;
  }

  /// Aturan perulangan seri dari [i]; null bila bukan acara berulang.
  Future<RecurrenceRule?> ruleOf(EventInstance i) async {
    final id = i.seriesId;
    if (id == null) return null;
    final master = i.event.id == id ? i.event : await _event(id);
    return master.rrule == null ? null : RecurrenceRule.tryParse(master.rrule!);
  }

  /// Draf penyuntingan untuk kemunculan [i] (waktu yang tampil, bukan waktu induk).
  Future<EventDraft> draftOfInstance(EventInstance i) async {
    final e = i.event;
    final rule = i.isRecurring ? await ruleOf(i) : null;
    return EventDraft(
      id: e.id,
      uid: e.uid,
      title: e.title,
      description: e.description,
      location: e.location,
      start: i.start,
      end: i.end,
      allDay: e.allDay,
      colorValue: e.colorValue,
      reminders: await remindersOf(e.id),
      rule: rule,
      originalRule: rule,
      seriesId: i.seriesId,
      occurrenceKey: i.occurrenceKey,
      isOverride: e.masterId != null,
      originalStart: i.start,
      originalEnd: i.end,
    );
  }

  // ------------------------------------------------------------- menulis

  ({DateTime start, DateTime end}) _instants(EventDraft d) {
    final startUtc = d.allDay ? DateTime.utc(d.start.year, d.start.month, d.start.day) : d.start.toUtc();
    var endUtc = d.allDay ? DateTime.utc(d.end.year, d.end.month, d.end.day) : d.end.toUtc();
    if (d.allDay && !endUtc.isAfter(startUtc)) endUtc = startUtc.add(const Duration(days: 1));
    if (!d.allDay && endUtc.isBefore(startUtc)) endUtc = startUtc;
    return (start: startUtc, end: endUtc);
  }

  Future<void> _writeReminders(int eventId, List<int> minutes) async {
    await (db.delete(db.reminders)..where((r) => r.eventId.equals(eventId))).go();
    for (final m in minutes.toSet()) {
      await db.into(db.reminders).insert(RemindersCompanion.insert(eventId: eventId, minutesBefore: m));
    }
  }

  /// Menyimpan event biasa (baru atau yang sudah ada), termasuk aturan
  /// perulangan bila diisi; mengembalikan id-nya. Untuk kemunculan sebuah seri
  /// pakai [saveInstance].
  Future<int> save(EventDraft d) {
    return db.transaction(() async {
      final now = DateTime.now().toUtc();
      final t = _instants(d);
      final rrule = d.rule?.toString();
      final int id;
      if (d.id == null) {
        id = await db.into(db.events).insert(EventsCompanion.insert(
              uid: d.uid ?? newUid(),
              title: Value(d.title.trim()),
              description: Value(d.description.trim()),
              location: Value(d.location.trim()),
              startUtc: t.start,
              endUtc: t.end,
              allDay: Value(d.allDay),
              tzid: Value(localTzid),
              colorValue: Value(d.colorValue),
              rrule: Value(rrule),
              createdAt: now,
              updatedAt: now,
            ));
      } else {
        id = d.id!;
        await (db.update(db.events)..where((e) => e.id.equals(id))).write(EventsCompanion(
          title: Value(d.title.trim()),
          description: Value(d.description.trim()),
          location: Value(d.location.trim()),
          startUtc: Value(t.start),
          endUtc: Value(t.end),
          allDay: Value(d.allDay),
          colorValue: Value(d.colorValue),
          rrule: Value(rrule),
          updatedAt: Value(now),
        ));
      }
      await _writeReminders(id, d.reminders);
      return id;
    });
  }

  /// Pergeseran waktu dinding antara kemunculan saat dibuka dan hasil sunting.
  Duration _wallDelta(Event master, EventDraft d) {
    if (d.allDay != master.allDay || d.originalStart == null) return Duration.zero;
    if (d.allDay) return Duration(days: daysBetween(dateOnly(d.originalStart!), dateOnly(d.start)));
    final loc = locationOf(master.tzid);
    return wallOf(loc, d.start.toUtc()).difference(wallOf(loc, d.originalStart!.toUtc()));
  }

  /// Menyimpan perubahan atas kemunculan sebuah seri berulang.
  Future<void> saveInstance(EventDraft d, RecurrenceScope scope) async {
    final seriesId = d.seriesId;
    if (seriesId == null) {
      await save(d);
      return;
    }
    await db.transaction(() async {
      final master = await _event(seriesId);
      final rule = master.rrule == null ? null : RecurrenceRule.tryParse(master.rrule!);
      if (rule == null) {
        await save(d);
        return;
      }
      var effective = scope;
      if (effective == RecurrenceScope.thisAndFollowing &&
          d.occurrenceKey != null &&
          d.occurrenceKey == seriesStartNaive(master)) {
        effective = RecurrenceScope.all;
      }
      switch (effective) {
        case RecurrenceScope.thisOnly:
          await _saveThisOnly(d, master);
        case RecurrenceScope.all:
          await _saveAll(d, master);
        case RecurrenceScope.thisAndFollowing:
          await _saveFollowing(d, master, rule);
      }
    });
  }

  Future<void> _saveThisOnly(EventDraft d, Event master) async {
    final now = DateTime.now().toUtc();
    final t = _instants(d);
    final int id;
    if (d.isOverride && d.id != null) {
      id = d.id!;
      await (db.update(db.events)..where((e) => e.id.equals(id))).write(EventsCompanion(
        title: Value(d.title.trim()),
        description: Value(d.description.trim()),
        location: Value(d.location.trim()),
        startUtc: Value(t.start),
        endUtc: Value(t.end),
        allDay: Value(d.allDay),
        colorValue: Value(d.colorValue),
        updatedAt: Value(now),
      ));
    } else {
      id = await db.into(db.events).insert(EventsCompanion.insert(
            // UID unik per baris; saat ekspor .ics dipetakan kembali ke UID induk.
            uid: '${master.uid}#${keyOf(d.occurrenceKey!)}',
            title: Value(d.title.trim()),
            description: Value(d.description.trim()),
            location: Value(d.location.trim()),
            startUtc: t.start,
            endUtc: t.end,
            allDay: Value(d.allDay),
            tzid: Value(master.tzid),
            colorValue: Value(d.colorValue),
            masterId: Value(master.id),
            recurrenceId: Value(d.occurrenceKey),
            createdAt: now,
            updatedAt: now,
          ));
    }
    await _writeReminders(id, d.reminders);
  }

  Future<void> _saveAll(EventDraft d, Event master) async {
    final now = DateTime.now().toUtc();
    final toggled = d.allDay != master.allDay;
    final delta = _wallDelta(master, d);
    final newRule = d.rule;

    DateTime startUtc;
    DateTime endUtc;
    if (toggled) {
      final t = _instants(d);
      startUtc = t.start;
      endUtc = t.end;
    } else if (d.allDay) {
      final ms = master.startUtc.toUtc();
      final len = daysBetween(dateOnly(d.start), dateOnly(d.end)).clamp(1, 36500);
      startUtc = DateTime.utc(ms.year, ms.month, ms.day + delta.inDays);
      endUtc = DateTime.utc(startUtc.year, startUtc.month, startUtc.day + len);
    } else {
      final loc = locationOf(master.tzid);
      startUtc = instantOf(loc, wallOf(loc, master.startUtc).add(delta));
      endUtc = startUtc.add(d.end.toUtc().difference(d.start.toUtc()));
    }

    // Seri menjadi event biasa, atau jenis seharian berubah: kunci lama tak
    // berlaku lagi, jadi pengecualian dan perubahan per-kemunculan dibuang.
    final dropKeys = newRule == null || toggled;
    if (dropKeys) {
      await (db.delete(db.events)..where((e) => e.masterId.equals(master.id))).go();
    } else if (delta != Duration.zero) {
      final overrides = await (db.select(db.events)..where((e) => e.masterId.equals(master.id))).get();
      for (final o in overrides) {
        if (o.recurrenceId == null) continue;
        await (db.update(db.events)..where((e) => e.id.equals(o.id))).write(
            EventsCompanion(recurrenceId: Value(shiftKey(naiveOf(o.recurrenceId!), delta))));
      }
    }
    final exdates = dropKeys
        ? ''
        : encodeExdates(parseExdates(master.exdates).map((k) => keyOf(shiftKey(naiveOfKey(k), delta))));

    await (db.update(db.events)..where((e) => e.id.equals(master.id))).write(EventsCompanion(
      title: Value(d.title.trim()),
      description: Value(d.description.trim()),
      location: Value(d.location.trim()),
      startUtc: Value(startUtc),
      endUtc: Value(endUtc),
      allDay: Value(d.allDay),
      colorValue: Value(d.colorValue),
      rrule: Value(newRule?.toString()),
      exdates: Value(exdates),
      updatedAt: Value(now),
    ));
    await _writeReminders(master.id, d.reminders);
  }

  Future<void> _saveFollowing(EventDraft d, Event master, RecurrenceRule rule) async {
    final now = DateTime.now().toUtc();
    final key = d.occurrenceKey!;
    final dtstart = seriesStartNaive(master);
    final before = occurrencesBefore(rule, dtstart, key);
    final toggled = d.allDay != master.allDay;
    final delta = _wallDelta(master, d);

    // Aturan seri baru: yang disunting pengguna; bila tidak diubah, sisa COUNT.
    var newRule = d.rule;
    if (newRule != null && newRule == d.originalRule && rule.count != null) {
      newRule = newRule.withEnd(count: max(1, rule.count! - before));
    }

    // 1. Seri lama berakhir tepat sebelum kemunculan ini.
    final oldRule = rule.count != null
        ? rule.withEnd(count: before)
        : (() {
            final u = untilBefore(master, key);
            return rule.withEnd(until: u.until, untilIsDate: u.isDate);
          })();
    final oldExdates = parseExdates(master.exdates);
    final movedExdates = oldExdates.where((k) => k > keyOf(key)).toSet();
    await (db.update(db.events)..where((e) => e.id.equals(master.id))).write(EventsCompanion(
      rrule: Value(oldRule.toString()),
      exdates: Value(encodeExdates(oldExdates.where((k) => k < keyOf(key)))),
      updatedAt: Value(now),
    ));

    // 2. Seri baru mulai dari kemunculan yang disunting.
    final t = _instants(d);
    final newId = await db.into(db.events).insert(EventsCompanion.insert(
          uid: newUid(),
          title: Value(d.title.trim()),
          description: Value(d.description.trim()),
          location: Value(d.location.trim()),
          startUtc: t.start,
          endUtc: t.end,
          allDay: Value(d.allDay),
          tzid: Value(master.tzid),
          colorValue: Value(d.colorValue),
          rrule: Value(newRule?.toString()),
          exdates: Value(newRule == null || toggled
              ? ''
              : encodeExdates(movedExdates.map((k) => keyOf(shiftKey(naiveOfKey(k), delta))))),
          createdAt: now,
          updatedAt: now,
        ));
    await _writeReminders(newId, d.reminders);

    // 3. Kemunculan yang sudah diubah sendiri: yang di kemunculan ini diganti
    // seri baru, yang sesudahnya pindah ke seri baru.
    final overrides = await (db.select(db.events)..where((e) => e.masterId.equals(master.id))).get();
    for (final o in overrides) {
      if (o.recurrenceId == null) continue;
      final k = naiveOf(o.recurrenceId!);
      if (keyOf(k) < keyOf(key)) continue;
      if (keyOf(k) == keyOf(key) || newRule == null || toggled) {
        await (db.delete(db.events)..where((e) => e.id.equals(o.id))).go();
      } else {
        await (db.update(db.events)..where((e) => e.id.equals(o.id))).write(EventsCompanion(
          masterId: Value(newId),
          recurrenceId: Value(shiftKey(k, delta)),
        ));
      }
    }
  }

  // ------------------------------------------------------------ menghapus

  Future<void> delete(int id) => (db.delete(db.events)..where((e) => e.id.equals(id))).go();

  /// Menghapus kemunculan [i] sesuai [scope] (diabaikan untuk event biasa).
  Future<void> deleteInstance(EventInstance i, RecurrenceScope scope) async {
    final seriesId = i.seriesId;
    if (seriesId == null) {
      await delete(i.event.id);
      return;
    }
    await db.transaction(() async {
      final master = await _event(seriesId);
      final rule = master.rrule == null ? null : RecurrenceRule.tryParse(master.rrule!);
      final key = i.occurrenceKey!;
      var effective = scope;
      if (rule == null || (effective == RecurrenceScope.thisAndFollowing && key == seriesStartNaive(master))) {
        effective = RecurrenceScope.all;
      }
      switch (effective) {
        case RecurrenceScope.all:
          await delete(seriesId);
        case RecurrenceScope.thisOnly:
          if (i.event.masterId != null) await delete(i.event.id);
          final ex = parseExdates(master.exdates)..add(keyOf(key));
          await (db.update(db.events)..where((e) => e.id.equals(seriesId)))
              .write(EventsCompanion(exdates: Value(encodeExdates(ex)), updatedAt: Value(DateTime.now().toUtc())));
        case RecurrenceScope.thisAndFollowing:
          final before = occurrencesBefore(rule!, seriesStartNaive(master), key);
          final newRule = rule.count != null
              ? rule.withEnd(count: before)
              : (() {
                  final u = untilBefore(master, key);
                  return rule.withEnd(until: u.until, untilIsDate: u.isDate);
                })();
          final ex = parseExdates(master.exdates).where((k) => k < keyOf(key));
          await (db.update(db.events)..where((e) => e.id.equals(seriesId))).write(EventsCompanion(
            rrule: Value(newRule.toString()),
            exdates: Value(encodeExdates(ex)),
            updatedAt: Value(DateTime.now().toUtc()),
          ));
          final overrides = await (db.select(db.events)..where((e) => e.masterId.equals(seriesId))).get();
          for (final o in overrides) {
            if (o.recurrenceId != null && keyOf(naiveOf(o.recurrenceId!)) >= keyOf(key)) {
              await delete(o.id);
            }
          }
      }
    });
  }

  static final Random _random = Random.secure();

  /// UID unik gaya iCalendar, dipakai pada impor/ekspor .ics.
  static String newUid() {
    final bytes = List<int>.generate(12, (_) => _random.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '$hex@thebless.app';
  }
}
