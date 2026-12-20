import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:the_bless/core/recurrence.dart';
import 'package:the_bless/core/tz.dart';
import 'package:the_bless/data/database.dart';
import 'package:the_bless/data/event_instance.dart';
import 'package:the_bless/data/event_repository.dart';
import 'package:the_bless/reminders/reminder_planner.dart';
import 'package:the_bless/reminders/reminder_platform.dart';
import 'package:the_bless/reminders/reminder_scheduler.dart';

import 'fake_platform.dart';

DateTime z(int y, int m, int d, [int h = 2, int mi = 0]) => DateTime.utc(y, m, d, h, mi);

void main() {
  late AppDatabase db;
  late EventRepository repo;
  late FakePlatform platform;
  final now = z(2026, 12, 20, 0);

  ReminderScheduler scheduler({int cap = 150}) =>
      ReminderScheduler(repo: repo, platform: platform, clock: () => now, cap: cap);

  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  setUp(() {
    ensureTzInitialized();
    localTzid = 'Asia/Jakarta';
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = EventRepository(db);
    platform = FakePlatform();
  });
  tearDown(() => db.close());

  Future<int> add(String title, DateTime start, {Duration length = const Duration(hours: 1), List<int> reminders = const [30], String rule = '', String location = ''}) =>
      repo.save(EventDraft(
        title: title,
        location: location,
        start: start,
        end: start.add(length),
        reminders: [...reminders],
        rule: rule.isEmpty ? null : RecurrenceRule.tryParse(rule),
      ));

  Future<List<ReminderRequest>> plan({int cap = 150, Duration horizon = const Duration(days: 60)}) async {
    final horizonEnd = now.add(horizon);
    final instances = await repo.watchRange(now, horizonEnd.add(const Duration(days: 8))).first;
    final rem = await repo.remindersForEvents({for (final i in instances) i.event.id});
    return planReminders(instances: instances, remindersByEvent: rem, now: now, horizonEnd: horizonEnd, cap: cap);
  }

  group('perencana', () {
    test('tiap pengingat berbunyi tepat sebelum acara, terurut', () async {
      await add('Rapat', z(2026, 12, 21), reminders: [30, 10]);
      final p = await plan();
      expect(p.map((r) => r.fireAt), [z(2026, 12, 21, 1, 30), z(2026, 12, 21, 1, 50)]);
      expect(p.first.title, 'Rapat');
      expect(p.first.body, matches(RegExp(r'\d{2}:\d{2}')));
    });

    test('pengingat yang sudah lewat atau di luar cakrawala dilewati', () async {
      await add('Lewat', z(2026, 12, 19)); // kemarin
      await add('Sebentar lagi', z(2026, 12, 20, 0, 20)); // 30 menit sebelumnya sudah lewat
      await add('Jauh', z(2027, 6, 1));
      await add('Pas', z(2026, 12, 22));
      expect((await plan()).map((r) => r.title), ['Pas']);
    });

    test('acara seharian: pukul 09.00 di hari acara dan sehari sebelumnya', () async {
      await repo.save(EventDraft(
        title: 'Natal',
        allDay: true,
        start: DateTime(2026, 12, 25),
        end: DateTime(2026, 12, 26),
        reminders: [-540, 900],
      ));
      final p = await plan();
      expect(p.map((r) => r.fireAt), [DateTime(2026, 12, 24, 9).toUtc(), DateTime(2026, 12, 25, 9).toUtc()]);
      expect(p.first.body, startsWith('Seharian'));
    });

    test('acara berulang menghasilkan pengingat per kemunculan', () async {
      await add('Senam', z(2026, 12, 21), rule: 'FREQ=WEEKLY;BYDAY=MO');
      final p = await plan(horizon: const Duration(days: 22));
      expect(p, hasLength(3));
      expect(p[1].fireAt, z(2026, 12, 28, 1, 30));
    });

    test('kemunculan yang diubah memakai pengingatnya sendiri', () async {
      await add('Senam', z(2026, 12, 21), rule: 'FREQ=WEEKLY;BYDAY=MO');
      final list = await repo.watchRange(now, z(2027, 1, 20, 0)).first
        ..sort((a, b) => a.start.compareTo(b.start));
      final d = await repo.draftOfInstance(list[1]);
      d.reminders = [60];
      await repo.saveInstance(d, RecurrenceScope.thisOnly);
      final p = await plan(horizon: const Duration(days: 22));
      expect(p.map((r) => r.fireAt), [z(2026, 12, 21, 1, 30), z(2026, 12, 28, 1, 0), z(2027, 1, 4, 1, 30)]);
    });

    test('batas jumlah: hanya yang terdekat', () async {
      for (var i = 1; i <= 10; i++) {
        await add('E$i', z(2026, 12, 20 + i));
      }
      final p = await plan(cap: 3);
      expect(p.map((r) => r.title), ['E1', 'E2', 'E3']);
    });

    test('ID stabil, unik, dan di luar rentang cadangan', () async {
      await add('A', z(2026, 12, 21), reminders: [30, 10]);
      await add('B', z(2026, 12, 21), reminders: [30, 10]);
      final a = await plan();
      final b = await plan();
      expect(a.map((r) => r.id), b.map((r) => r.id));
      expect(a.map((r) => r.id).toSet(), hasLength(4));
      expect(a.every((r) => r.id >= kReservedIdLimit), isTrue);
    });
  });

  group('penjadwal', () {
    test('sinkronisasi pertama menjadwalkan, kedua tidak mengubah apa pun', () async {
      await add('Rapat', z(2026, 12, 21));
      await add('Senam', z(2026, 12, 22), rule: 'FREQ=WEEKLY;BYDAY=TU');
      final s = scheduler();
      final r1 = await s.sync();
      expect(r1.scheduled, r1.total);
      expect(r1.total, greaterThan(5));
      expect(platform.scheduled, hasLength(r1.total));
      expect(r1.nextFire, z(2026, 12, 21, 1, 30));

      platform.calls.clear();
      final r2 = await s.sync();
      expect((r2.scheduled, r2.cancelled, r2.kept), (0, 0, r1.total));
      expect(platform.calls, isEmpty);
    });

    test('mengubah waktu acara menjadwalkan ulang hanya yang berubah', () async {
      final id = await add('Rapat', z(2026, 12, 21));
      await add('Lain', z(2026, 12, 23));
      final s = scheduler();
      await s.sync();
      final before = platform.scheduled.keys.toSet();

      final i = (await repo.watchRange(now, z(2026, 12, 22, 0)).first).single;
      final d = await repo.draftOfInstance(i);
      d.start = z(2026, 12, 21, 5);
      d.end = z(2026, 12, 21, 6);
      expect(d.id, id);
      await repo.save(d);

      final r = await s.sync();
      expect(r.scheduled, 1);
      expect(platform.scheduled.values.map((x) => x.fireAt), contains(z(2026, 12, 21, 4, 30)));
      expect(platform.scheduled.keys.toSet().intersection(before).length, greaterThanOrEqualTo(1));
    });

    test('menghapus acara atau satu kemunculan membatalkan pengingatnya', () async {
      final id = await add('Senam', z(2026, 12, 21), rule: 'FREQ=WEEKLY;BYDAY=MO');
      final s = scheduler(cap: 150);
      final r1 = await s.sync();

      final list = await repo.watchRange(now, z(2027, 1, 10, 0)).first
        ..sort((a, b) => a.start.compareTo(b.start));
      await repo.deleteInstance(list[1], RecurrenceScope.thisOnly);
      final r2 = await s.sync();
      expect(r2.cancelled, 1);
      expect(r2.total, r1.total - 1);

      await repo.delete(id);
      final r3 = await s.sync();
      expect(r3.total, 0);
      expect(platform.scheduled, isEmpty);
    });

    test('notifikasi uji (ID cadangan) tidak ikut dibatalkan', () async {
      platform.scheduled[kTestAlarmId] = ReminderRequest(
          id: kTestAlarmId, fireAt: z(2026, 12, 20, 1), title: 'uji', body: '', payload: 'uji');
      await scheduler().sync();
      expect(platform.scheduled.containsKey(kTestAlarmId), isTrue);
    });

    test('bendera "tidak tepat waktu" bila izin alarm tepat waktu belum ada', () async {
      platform.exactAllowed = false;
      await add('Rapat', z(2026, 12, 21));
      final r = await scheduler().sync();
      expect(r.degraded, isTrue);
      expect(r.total, 1);
    });

    test('sinkronisasi bersamaan berjalan berurutan tanpa menggandakan', () async {
      await add('Rapat', z(2026, 12, 21));
      final s = scheduler();
      final results = await Future.wait([s.sync(), s.sync(), s.sync()]);
      expect(platform.scheduled, hasLength(1));
      expect(results.map((r) => r.scheduled).reduce((a, b) => a + b), 1);
    });

    test('start(): perubahan data otomatis disinkronkan', () async {
      final s = scheduler();
      s.start();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(platform.scheduled, isEmpty);

      await add('Baru', z(2026, 12, 21));
      await Future<void>.delayed(const Duration(milliseconds: 900));
      expect(platform.scheduled, hasLength(1));
      await s.stop();
    });
  });

  test('fireTimeOf: acara berjam memakai selisih absolut', () async {
    await add('X', z(2026, 12, 21));
    final i = (await repo.watchRange(now, z(2026, 12, 22, 0)).first).single;
    expect(fireTimeOf(i, 30), z(2026, 12, 21, 1, 30));
    expect(fireTimeOf(i, 1440), z(2026, 12, 20, 2));
  });

  test('EventInstance: tipe', () {
    expect(EventInstance, isNotNull);
  });
}
