import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_bless/core/recurrence.dart';
import 'package:the_bless/core/tz.dart';
import 'package:timezone/timezone.dart' show TZDateTime;
import 'package:the_bless/data/database.dart';
import 'package:the_bless/data/event_instance.dart';
import 'package:the_bless/data/event_repository.dart';

DateTime z(int y, int m, int d, [int h = 2, int mi = 0]) => DateTime.utc(y, m, d, h, mi);
RecurrenceRule rule(String s) => RecurrenceRule.tryParse(s)!;

void main() {
  late AppDatabase db;
  late EventRepository repo;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    ensureTzInitialized();
    localTzid = 'Asia/Jakarta';
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = EventRepository(db);
  });
  tearDown(() => db.close());

  Future<List<EventInstance>> between(DateTime from, DateTime to) async {
    final list = await repo.watchRange(from, to).first;
    return list..sort((a, b) => a.start.compareTo(b.start));
  }

  List<DateTime> starts(List<EventInstance> l) => l.map((i) => i.start.toUtc()).toList();

  // Senin mingguan 09:00 WIB (= 02:00Z), mulai 21 Des 2026.
  Future<int> weekly({String title = 'Rapat', String r = 'FREQ=WEEKLY;BYDAY=MO', List<int>? reminders}) =>
      repo.save(EventDraft(
        title: title,
        start: z(2026, 12, 21),
        end: z(2026, 12, 21, 3),
        rule: rule(r),
        reminders: reminders ?? [30],
      ));

  final window = (from: z(2026, 12, 1, 0), to: z(2027, 2, 1, 0));
  final mondays = [z(2026, 12, 21), z(2026, 12, 28), z(2027, 1, 4), z(2027, 1, 11), z(2027, 1, 18), z(2027, 1, 25)];

  group('penjabaran seri', () {
    test('waktu tampil memakai zona perangkat, bukan zona paket timezone', () async {
      await weekly();
      final l = await between(window.from, window.to);
      for (final i in l) {
        expect(i.start, isNot(isA<TZDateTime>()), reason: 'harus DateTime biasa');
        expect(i.start.isUtc, isFalse);
        // Jam lokal harus sama dengan instan UTC + offset zona perangkat.
        expect(i.start.hour, i.start.toUtc().add(i.start.timeZoneOffset).hour);
      }
      expect(instantOf(locationOf('Asia/Jakarta'), z(2026, 12, 21, 9)), isNot(isA<TZDateTime>()));
    });

    test('mingguan muncul pada tiap Senin, pukul 09:00 WIB', () async {
      await weekly();
      final l = await between(window.from, window.to);
      expect(starts(l), mondays);
      expect(l.every((i) => i.isRecurring && i.event.title == 'Rapat'), isTrue);
      expect(l.first.end.toUtc(), z(2026, 12, 21, 3));
    });

    test('rentang yang hanya memotong ujung acara multi-hari tetap menampilkannya', () async {
      // Jumat 25 Des 09:00 WIB selama 2 hari, tiap minggu.
      await repo.save(EventDraft(
        title: 'Retret',
        start: z(2026, 12, 25),
        end: z(2026, 12, 27),
        rule: rule('FREQ=WEEKLY;BYDAY=FR'),
      ));
      final l = await between(z(2026, 12, 26, 12), z(2026, 12, 27, 0));
      expect(starts(l), [z(2026, 12, 25)]);
    });

    test('UNTIL menghentikan seri', () async {
      await weekly(r: 'FREQ=WEEKLY;BYDAY=MO;UNTIL=20270104T165959Z');
      expect(starts(await between(window.from, window.to)), mondays.take(3).toList());
    });

    test('COUNT membatasi jumlah kemunculan', () async {
      await weekly(r: 'FREQ=WEEKLY;BYDAY=MO;COUNT=4');
      expect(await between(z(2026, 12, 1, 0), z(2030, 1, 1, 0)), hasLength(4));
    });

    test('seri tahun-tahun lalu tidak lambat dan tetap benar', () async {
      await repo.save(EventDraft(
        title: 'Lama',
        start: z(2001, 1, 1),
        end: z(2001, 1, 1, 3),
        rule: rule('FREQ=DAILY'),
      ));
      final l = await between(z(2090, 5, 1, 0), z(2090, 5, 4, 0));
      expect(l, hasLength(3));
    });

    test('09:00 waktu dinding tetap saat DST (New York)', () async {
      localTzid = 'America/New_York';
      // Senin 8 Mar 2027 09:00 EST = 14:00Z; DST mulai 14 Mar.
      await repo.save(EventDraft(
        title: 'NY',
        start: z(2027, 3, 8, 14),
        end: z(2027, 3, 8, 15),
        rule: rule('FREQ=WEEKLY;BYDAY=MO'),
      ));
      final l = await between(z(2027, 3, 1, 0), z(2027, 3, 30, 0));
      expect(starts(l), [z(2027, 3, 8, 14), z(2027, 3, 15, 13), z(2027, 3, 22, 13), z(2027, 3, 29, 13)]);
    });

    test('tahunan seharian tetap di tanggalnya', () async {
      await repo.save(EventDraft(
        title: 'Natal',
        allDay: true,
        start: DateTime(2026, 12, 25),
        end: DateTime(2026, 12, 26),
        rule: rule('FREQ=YEARLY;BYMONTH=12;BYMONTHDAY=25'),
      ));
      final l = await between(DateTime(2027, 12, 20), DateTime(2027, 12, 31));
      expect(l, hasLength(1));
      expect(l.single.start, DateTime(2027, 12, 25));
      expect(l.single.end, DateTime(2027, 12, 26));
      expect(await between(DateTime(2027, 12, 26), DateTime(2028, 12, 24)), isEmpty);
    });
  });

  group('ubah', () {
    test('acara ini saja: hanya satu kemunculan berubah, tanpa ganda', () async {
      await weekly();
      final l = await between(window.from, window.to);
      final target = l[2]; // 4 Jan
      final d = await repo.draftOfInstance(target);
      d
        ..title = 'Rapat khusus'
        ..start = z(2027, 1, 5, 3)
        ..end = z(2027, 1, 5, 4);
      await repo.saveInstance(d, RecurrenceScope.thisOnly);

      final after = await between(window.from, window.to);
      expect(after, hasLength(6));
      final titles = {for (final i in after) i.start.toUtc(): i.event.title};
      expect(titles[z(2027, 1, 5, 3)], 'Rapat khusus');
      expect(titles.containsKey(z(2027, 1, 4)), isFalse);
      expect(titles[z(2027, 1, 11)], 'Rapat');
      expect(after.where((i) => i.event.title == 'Rapat'), hasLength(5));
    });

    test('kemunculan yang dipindah keluar rentang tidak muncul lagi di tempat asal', () async {
      await weekly();
      final target = (await between(window.from, window.to))[2];
      final d = await repo.draftOfInstance(target);
      d
        ..start = z(2027, 6, 1)
        ..end = z(2027, 6, 1, 3);
      await repo.saveInstance(d, RecurrenceScope.thisOnly);
      final jan = await between(z(2027, 1, 1, 0), z(2027, 1, 8, 0));
      expect(jan, isEmpty);
    });

    test('mengubah lagi kemunculan yang sudah diubah memperbarui barisnya', () async {
      await weekly();
      var target = (await between(window.from, window.to))[1];
      var d = await repo.draftOfInstance(target)..title = 'Satu';
      await repo.saveInstance(d, RecurrenceScope.thisOnly);
      target = (await between(window.from, window.to))[1];
      expect(target.event.masterId, isNotNull);
      d = await repo.draftOfInstance(target)..title = 'Dua';
      await repo.saveInstance(d, RecurrenceScope.thisOnly);
      final rows = await db.select(db.events).get();
      expect(rows.where((e) => e.masterId != null), hasLength(1));
      expect((await between(window.from, window.to))[1].event.title, 'Dua');
    });

    test('semua acara: waktu bergeser, perubahan per-kemunculan tetap cocok', () async {
      await weekly();
      var l = await between(window.from, window.to);
      final one = await repo.draftOfInstance(l[4])..title = 'Spesial'; // 18 Jan
      await repo.saveInstance(one, RecurrenceScope.thisOnly);

      l = await between(window.from, window.to);
      final d = await repo.draftOfInstance(l[3]) // 11 Jan
        ..title = 'Rapat baru'
        ..start = z(2027, 1, 11, 3)
        ..end = z(2027, 1, 11, 4);
      await repo.saveInstance(d, RecurrenceScope.all);

      final after = await between(window.from, window.to);
      expect(after, hasLength(6));
      final byStart = {for (final i in after) i.start.toUtc(): i.event.title};
      // Semua Senin pindah ke 10:00 WIB (03:00Z), kecuali yang diubah sendiri.
      expect(byStart[z(2026, 12, 21, 3)], 'Rapat baru');
      expect(byStart[z(2027, 1, 25, 3)], 'Rapat baru');
      expect(byStart[z(2027, 1, 18)], 'Spesial'); // tetap 09:00, tidak ganda
      expect(byStart.containsKey(z(2027, 1, 18, 3)), isFalse);
    });

    test('acara ini dan berikutnya: memecah seri tanpa kemunculan hilang atau ganda', () async {
      await weekly();
      final l = await between(window.from, window.to);
      final d = await repo.draftOfInstance(l[3]) // 11 Jan
        ..title = 'Rapat v2';
      await repo.saveInstance(d, RecurrenceScope.thisAndFollowing);

      final after = await between(window.from, window.to);
      expect(starts(after), mondays);
      expect(after.take(3).map((i) => i.event.title), everyElement('Rapat'));
      expect(after.skip(3).map((i) => i.event.title), everyElement('Rapat v2'));
      final masters = await (db.select(db.events)..where((e) => e.rrule.isNotNull())).get();
      expect(masters, hasLength(2));
      expect(rule(masters.firstWhere((m) => m.title == 'Rapat').rrule!).until, isNotNull);
    });

    test('memecah seri ber-COUNT membagi sisa jumlahnya', () async {
      await weekly(r: 'FREQ=WEEKLY;BYDAY=MO;COUNT=6');
      final l = await between(window.from, window.to);
      final d = await repo.draftOfInstance(l[2])..title = 'Baru'; // kemunculan ke-3
      await repo.saveInstance(d, RecurrenceScope.thisAndFollowing);

      final after = await between(z(2026, 12, 1, 0), z(2030, 1, 1, 0));
      expect(after, hasLength(6));
      expect(after.where((i) => i.event.title == 'Baru'), hasLength(4));
      final masters = await (db.select(db.events)..where((e) => e.rrule.isNotNull())).get();
      expect(masters.map((m) => rule(m.rrule!).count).toSet(), {2, 4});
    });

    test('acara ini dan berikutnya pada kemunculan pertama sama dengan semua acara', () async {
      await weekly();
      final l = await between(window.from, window.to);
      final d = await repo.draftOfInstance(l.first)..title = 'Ganti';
      await repo.saveInstance(d, RecurrenceScope.thisAndFollowing);
      expect(await (db.select(db.events)..where((e) => e.rrule.isNotNull())).get(), hasLength(1));
      expect((await between(window.from, window.to)).map((i) => i.event.title), everyElement('Ganti'));
    });

    test('mengubah aturan pada "semua acara": mingguan menjadi tidak berulang', () async {
      await weekly();
      final l = await between(window.from, window.to);
      final d = await repo.draftOfInstance(l.first)..rule = null;
      await repo.saveInstance(d, RecurrenceScope.all);
      expect(await between(window.from, window.to), hasLength(1));
    });

    test('pengingat ikut tersimpan pada seri dan kemunculan yang diubah', () async {
      final id = await weekly(reminders: [30, 10]);
      expect(await repo.remindersOf(id), [10, 30]);
      final target = (await between(window.from, window.to))[1];
      final d = await repo.draftOfInstance(target);
      expect(d.reminders, [10, 30]);
      d.reminders = [60];
      await repo.saveInstance(d, RecurrenceScope.thisOnly);
      expect(await repo.remindersOf(id), [10, 30]);
      final changed = (await between(window.from, window.to))[1];
      expect(await repo.remindersOf(changed.event.id), [60]);
    });
  });

  group('hapus', () {
    test('acara ini saja: kemunculan lain tetap', () async {
      await weekly();
      final l = await between(window.from, window.to);
      await repo.deleteInstance(l[1], RecurrenceScope.thisOnly);
      final after = await between(window.from, window.to);
      expect(starts(after), [...mondays.take(1), ...mondays.skip(2)]);
    });

    test('menghapus kemunculan yang sudah diubah: baris dan kemunculannya hilang', () async {
      await weekly();
      var l = await between(window.from, window.to);
      final d = await repo.draftOfInstance(l[2])..title = 'Beda';
      await repo.saveInstance(d, RecurrenceScope.thisOnly);
      l = await between(window.from, window.to);
      await repo.deleteInstance(l[2], RecurrenceScope.thisOnly);
      final after = await between(window.from, window.to);
      expect(after, hasLength(5));
      expect(after.where((i) => i.event.title == 'Beda'), isEmpty);
      expect((await db.select(db.events).get()).where((e) => e.masterId != null), isEmpty);
    });

    test('acara ini dan berikutnya memangkas seri', () async {
      await weekly();
      final l = await between(window.from, window.to);
      await repo.deleteInstance(l[3], RecurrenceScope.thisAndFollowing);
      expect(starts(await between(window.from, z(2030, 1, 1, 0))), mondays.take(3).toList());
    });

    test('acara ini dan berikutnya pada ber-COUNT', () async {
      await weekly(r: 'FREQ=WEEKLY;BYDAY=MO;COUNT=6');
      final l = await between(window.from, window.to);
      await repo.deleteInstance(l[2], RecurrenceScope.thisAndFollowing);
      expect(await between(window.from, z(2030, 1, 1, 0)), hasLength(2));
    });

    test('semua acara menghapus seri beserta perubahan dan pengingatnya', () async {
      await weekly();
      final l = await between(window.from, window.to);
      final d = await repo.draftOfInstance(l[1])..title = 'Beda';
      await repo.saveInstance(d, RecurrenceScope.thisOnly);
      await repo.deleteInstance((await between(window.from, window.to))[0], RecurrenceScope.all);
      expect(await db.select(db.events).get(), isEmpty);
      expect(await db.select(db.reminders).get(), isEmpty);
    });
  });

  group('migrasi v1 -> v2', () {
    test('data lama tetap utuh dan kolom baru bisa dipakai', () async {
      final old = AppDatabase.forTesting(NativeDatabase.memory(setup: (raw) {
        raw.execute('PRAGMA user_version = 1');
        raw.execute('''CREATE TABLE events (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          uid TEXT NOT NULL UNIQUE,
          title TEXT NOT NULL DEFAULT '',
          description TEXT NOT NULL DEFAULT '',
          location TEXT NOT NULL DEFAULT '',
          start_utc INTEGER NOT NULL,
          end_utc INTEGER NOT NULL,
          all_day INTEGER NOT NULL DEFAULT 0 CHECK (all_day IN (0, 1)),
          tzid TEXT NOT NULL DEFAULT 'Asia/Jakarta',
          color_value INTEGER NULL,
          rrule TEXT NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL)''');
        raw.execute('''CREATE TABLE reminders (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          event_id INTEGER NOT NULL REFERENCES events (id) ON DELETE CASCADE,
          minutes_before INTEGER NOT NULL)''');
        raw.execute('''CREATE TABLE notes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL DEFAULT '',
          body TEXT NOT NULL DEFAULT '',
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL)''');
        raw.execute("INSERT INTO events (uid, title, start_utc, end_utc, created_at, updated_at) "
            "VALUES ('lama@x', 'Acara lama', 1798000000, 1798003600, 1, 1)");
        raw.execute('INSERT INTO reminders (event_id, minutes_before) VALUES (1, 30)');
        raw.execute("INSERT INTO notes (title, body, created_at, updated_at) VALUES ('Catatan', 'isi', 1, 1)");
      }));
      addTearDown(old.close);

      final rows = await old.select(old.events).get();
      expect(rows, hasLength(1));
      expect(rows.single.title, 'Acara lama');
      expect(rows.single.exdates, '');
      expect(rows.single.masterId, isNull);
      expect(await old.select(old.reminders).get(), hasLength(1));
      expect((await old.select(old.notes).getSingle()).body, 'isi');

      // Kolom baru berfungsi: seri + override + cascade.
      final r = EventRepository(old);
      final id = await r.save(EventDraft(
        title: 'Baru',
        start: z(2026, 12, 21),
        end: z(2026, 12, 21, 3),
        rule: rule('FREQ=DAILY'),
      ));
      final i = (await r.watchRange(z(2026, 12, 21, 0), z(2026, 12, 23, 0)).first)
        ..sort((a, b) => a.start.compareTo(b.start));
      final d = await r.draftOfInstance(i.first)..title = 'Satu';
      await r.saveInstance(d, RecurrenceScope.thisOnly);
      await r.delete(id);
      expect((await old.select(old.events).get()).map((e) => e.title), ['Acara lama']);
    });
  });
}
