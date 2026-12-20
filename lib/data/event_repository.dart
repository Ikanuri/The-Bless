import 'dart:math';

import 'package:drift/drift.dart';

import '../core/date_utils.dart';
import '../core/tz.dart';
import 'database.dart';
import 'event_instance.dart';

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
  }) : reminders = reminders ?? <int>[];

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
}

class EventRepository {
  EventRepository(this.db);

  final AppDatabase db;

  /// Event yang bersinggungan dengan rentang lokal [from, to).
  Stream<List<EventInstance>> watchRange(DateTime from, DateTime to) {
    // Dilebarkan satu hari di kedua sisi: event seharian disimpan sebagai
    // tanggal UTC murni, sehingga bisa selisih hingga ±14 jam dari waktu lokal.
    final lo = from.toUtc().subtract(const Duration(days: 1));
    final hi = to.toUtc().add(const Duration(days: 1));
    final query = db.select(db.events)
      ..where((e) => e.startUtc.isSmallerThanValue(hi) & e.endUtc.isBiggerThanValue(lo))
      ..orderBy([(e) => OrderingTerm.asc(e.startUtc)]);
    return query.watch().map((rows) {
      final result = <EventInstance>[];
      for (final row in rows) {
        final instance = instanceOf(row);
        if (instance.start.isBefore(to) &&
            (instance.end.isAfter(from) || instance.start == instance.end && !instance.start.isBefore(from))) {
          result.add(instance);
        }
      }
      return result;
    });
  }

  /// Mengubah baris database menjadi kemunculan dalam waktu dinding lokal.
  static EventInstance instanceOf(Event e) {
    if (e.allDay) {
      // Drift mengembalikan DateTime dalam waktu lokal; tanggal kalender
      // tersimpan sebagai tengah malam UTC, jadi ubah ke UTC dulu.
      final s = e.startUtc.toUtc();
      final en = e.endUtc.toUtc();
      return EventInstance(
        event: e,
        start: DateTime(s.year, s.month, s.day),
        end: DateTime(en.year, en.month, en.day),
      );
    }
    return EventInstance(event: e, start: e.startUtc.toLocal(), end: e.endUtc.toLocal());
  }

  Future<List<int>> remindersOf(int eventId) async {
    final rows = await (db.select(db.reminders)
          ..where((r) => r.eventId.equals(eventId))
          ..orderBy([(r) => OrderingTerm.asc(r.minutesBefore)]))
        .get();
    return rows.map((r) => r.minutesBefore).toList();
  }

  Future<EventDraft> draftOf(Event e) async {
    final i = instanceOf(e);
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
    );
  }

  /// Menyimpan event baru atau yang sudah ada; mengembalikan id-nya.
  Future<int> save(EventDraft d) {
    return db.transaction(() async {
      final now = DateTime.now().toUtc();
      final startUtc = d.allDay
          ? DateTime.utc(d.start.year, d.start.month, d.start.day)
          : d.start.toUtc();
      var endUtc = d.allDay ? DateTime.utc(d.end.year, d.end.month, d.end.day) : d.end.toUtc();
      if (d.allDay && !endUtc.isAfter(startUtc)) {
        endUtc = startUtc.add(const Duration(days: 1));
      }
      if (!d.allDay && endUtc.isBefore(startUtc)) endUtc = startUtc;

      final int id;
      if (d.id == null) {
        id = await db.into(db.events).insert(EventsCompanion.insert(
              uid: d.uid ?? newUid(),
              title: Value(d.title.trim()),
              description: Value(d.description.trim()),
              location: Value(d.location.trim()),
              startUtc: startUtc,
              endUtc: endUtc,
              allDay: Value(d.allDay),
              tzid: Value(localTzid),
              colorValue: Value(d.colorValue),
              createdAt: now,
              updatedAt: now,
            ));
      } else {
        id = d.id!;
        await (db.update(db.events)..where((e) => e.id.equals(id))).write(EventsCompanion(
          title: Value(d.title.trim()),
          description: Value(d.description.trim()),
          location: Value(d.location.trim()),
          startUtc: Value(startUtc),
          endUtc: Value(endUtc),
          allDay: Value(d.allDay),
          colorValue: Value(d.colorValue),
          updatedAt: Value(now),
        ));
        await (db.delete(db.reminders)..where((r) => r.eventId.equals(id))).go();
      }
      for (final m in d.reminders.toSet()) {
        await db.into(db.reminders).insert(RemindersCompanion.insert(eventId: id, minutesBefore: m));
      }
      return id;
    });
  }

  Future<void> delete(int id) => (db.delete(db.events)..where((e) => e.id.equals(id))).go();

  static final Random _random = Random.secure();

  /// UID unik gaya iCalendar, dipakai pada impor/ekspor .ics.
  static String newUid() {
    final bytes = List<int>.generate(12, (_) => _random.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '$hex@thebless.app';
  }
}

/// Tanggal-tanggal yang disentuh [instance] dalam [from, to) (tanggal murni).
Iterable<DateTime> daysOf(EventInstance instance, DateTime from, DateTime to) sync* {
  var d = instance.firstDay.isBefore(from) ? dateOnly(from) : instance.firstDay;
  final last = instance.lastDay;
  while (!d.isAfter(last) && d.isBefore(to)) {
    yield d;
    d = addDays(d, 1);
  }
}
