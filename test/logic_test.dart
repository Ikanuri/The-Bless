import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_bless/core/date_utils.dart';
import 'package:the_bless/data/database.dart';
import 'package:the_bless/data/event_instance.dart';
import 'package:the_bless/data/event_repository.dart';
import 'package:the_bless/features/calendar/layout.dart';

EventInstance inst(DateTime start, DateTime end, {bool allDay = false, int id = 1}) {
  final stamp = DateTime.utc(2026);
  return EventInstance(
    event: Event(
      id: id,
      uid: 'u$id',
      title: 'e$id',
      description: '',
      location: '',
      startUtc: start.toUtc(),
      endUtc: end.toUtc(),
      allDay: allDay,
      tzid: 'Asia/Jakarta',
      exdates: '',
      createdAt: stamp,
      updatedAt: stamp,
    ),
    start: start,
    end: end,
  );
}

void main() {
  group('date_utils', () {
    test('startOfWeek mengikuti hari pertama', () {
      final rabu = DateTime(2026, 12, 23);
      expect(startOfWeek(rabu, DateTime.monday), DateTime(2026, 12, 21));
      expect(startOfWeek(rabu, DateTime.sunday), DateTime(2026, 12, 20));
      expect(startOfWeek(DateTime(2026, 12, 21), DateTime.monday), DateTime(2026, 12, 21));
    });

    test('daysBetween & addDays melewati akhir tahun', () {
      expect(addDays(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 1));
      expect(daysBetween(DateTime(2026, 12, 20), DateTime(2027, 1, 3)), 14);
    });
  });

  group('EventInstance', () {
    test('event yang berakhir tepat tengah malam tidak menyentuh hari berikutnya', () {
      final i = inst(DateTime(2026, 12, 20, 22), DateTime(2026, 12, 21));
      expect(i.lastDay, DateTime(2026, 12, 20));
      expect(i.isMultiDay, isFalse);
    });

    test('event seharian: end eksklusif', () {
      final i = inst(DateTime(2026, 12, 24), DateTime(2026, 12, 26), allDay: true);
      expect(i.firstDay, DateTime(2026, 12, 24));
      expect(i.lastDay, DateTime(2026, 12, 25));
      expect(i.touches(DateTime(2026, 12, 25)), isTrue);
      expect(i.touches(DateTime(2026, 12, 26)), isFalse);
    });
  });

  group('layoutWeek', () {
    final senin = DateTime(2026, 12, 21);

    test('event multi-hari dipotong di batas minggu dan diberi penanda lanjut', () {
      final i = inst(DateTime(2026, 12, 25), DateTime(2026, 12, 30), allDay: true);
      final bars = layoutWeek([i], senin);
      expect(bars, hasLength(1));
      expect(bars.single.startCol, 4);
      expect(bars.single.endCol, 6);
      expect(bars.single.continuesRight, isTrue);
      expect(bars.single.continuesLeft, isFalse);

      final minggu2 = layoutWeek([i], addDays(senin, 7)).single;
      expect(minggu2.startCol, 0);
      expect(minggu2.endCol, 1);
      expect(minggu2.continuesLeft, isTrue);
    });

    test('event yang tumpang tindih diberi jalur berbeda, yang tidak, berbagi jalur', () {
      final a = inst(DateTime(2026, 12, 21), DateTime(2026, 12, 24), allDay: true, id: 1);
      final b = inst(DateTime(2026, 12, 23), DateTime(2026, 12, 25), allDay: true, id: 2);
      final c = inst(DateTime(2026, 12, 24), DateTime(2026, 12, 26), allDay: true, id: 3);
      final lanes = {for (final bar in layoutWeek([a, b, c], senin)) bar.instance.event.id: bar.lane};
      expect(lanes[1], 0);
      expect(lanes[2], 1);
      expect(lanes[3], 0); // a berakhir kolom 2, c mulai kolom 3
    });

    test('event di luar minggu diabaikan', () {
      final i = inst(DateTime(2026, 12, 10), DateTime(2026, 12, 11), allDay: true);
      expect(layoutWeek([i], senin), isEmpty);
    });
  });

  group('layoutDay', () {
    final hari = DateTime(2026, 12, 21);

    test('event tidak bertumpuk memakai lebar penuh', () {
      final a = inst(DateTime(2026, 12, 21, 9), DateTime(2026, 12, 21, 10), id: 1);
      final b = inst(DateTime(2026, 12, 21, 10), DateTime(2026, 12, 21, 11), id: 2);
      final r = layoutDay([a, b], hari);
      expect(r.map((e) => e.columns), [1, 1]);
    });

    test('event bertumpuk dibagi ke kolom berdampingan', () {
      final a = inst(DateTime(2026, 12, 21, 9), DateTime(2026, 12, 21, 11), id: 1);
      final b = inst(DateTime(2026, 12, 21, 10), DateTime(2026, 12, 21, 12), id: 2);
      final c = inst(DateTime(2026, 12, 21, 11), DateTime(2026, 12, 21, 12), id: 3);
      final r = {for (final e in layoutDay([a, b, c], hari)) e.instance.event.id: e};
      expect(r[1]!.column, 0);
      expect(r[2]!.column, 1);
      expect(r[3]!.column, 0); // c mulai saat a selesai
      expect(r.values.map((e) => e.columns), everyElement(2));
    });

    test('event lintas tengah malam dipotong ke batas hari', () {
      final i = inst(DateTime(2026, 12, 21, 22), DateTime(2026, 12, 22, 2));
      final malam1 = layoutDay([i], hari).single;
      expect(malam1.startMinute, 22 * 60);
      expect(malam1.endMinute, 24 * 60);
      final malam2 = layoutDay([i], DateTime(2026, 12, 22)).single;
      expect(malam2.startMinute, 0);
      expect(malam2.endMinute, 120);
    });

    test('event seharian tidak masuk grid jam; event pendek diberi tinggi minimal', () {
      final allDay = inst(DateTime(2026, 12, 21), DateTime(2026, 12, 22), allDay: true, id: 1);
      final pendek = inst(DateTime(2026, 12, 21, 9), DateTime(2026, 12, 21, 9, 5), id: 2);
      final r = layoutDay([allDay, pendek], hari);
      expect(r, hasLength(1));
      expect(r.single.endMinute - r.single.startMinute, 20);
    });
  });

  group('EventRepository', () {
    late AppDatabase db;
    late EventRepository repo;
    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = EventRepository(db);
    });
    tearDown(() => db.close());

    test('simpan, baca ulang, ubah, hapus (pengingat ikut)', () async {
      final id = await repo.save(EventDraft(
        title: ' Rapat ',
        start: DateTime(2026, 12, 21, 9),
        end: DateTime(2026, 12, 21, 10),
        reminders: [30, 10, 10],
      ));
      final list = await repo.watchRange(DateTime(2026, 12, 21), DateTime(2026, 12, 22)).first;
      expect(list, hasLength(1));
      expect(list.single.event.title, 'Rapat');
      expect(list.single.start, DateTime(2026, 12, 21, 9));
      expect(await repo.remindersOf(id), [10, 30]);

      final draft = await repo.draftOfInstance(list.single);
      draft.title = 'Rapat besar';
      draft.reminders = [60];
      await repo.save(EventDraft(
        id: draft.id,
        uid: draft.uid,
        title: draft.title,
        start: draft.start,
        end: draft.end.add(const Duration(hours: 1)),
        reminders: draft.reminders,
      ));
      final after = await repo.watchRange(DateTime(2026, 12, 21), DateTime(2026, 12, 22)).first;
      expect(after.single.event.title, 'Rapat besar');
      expect(after.single.end, DateTime(2026, 12, 21, 11));
      expect(await repo.remindersOf(id), [60]);

      await repo.delete(id);
      expect(await repo.watchRange(DateTime(2026, 12, 1), DateTime(2027, 1, 1)).first, isEmpty);
      expect(await db.select(db.reminders).get(), isEmpty);
    });

    test('event seharian tetap di tanggalnya, tidak bergeser', () async {
      await repo.save(EventDraft(
        title: 'Natal',
        allDay: true,
        start: DateTime(2026, 12, 25),
        end: DateTime(2026, 12, 26),
      ));
      final hari = await repo.watchRange(DateTime(2026, 12, 25), DateTime(2026, 12, 26)).first;
      expect(hari.single.start, DateTime(2026, 12, 25));
      expect(hari.single.end, DateTime(2026, 12, 26));
      expect(await repo.watchRange(DateTime(2026, 12, 24), DateTime(2026, 12, 25)).first, isEmpty);
      expect(await repo.watchRange(DateTime(2026, 12, 26), DateTime(2026, 12, 27)).first, isEmpty);
    });

    test('event multi-hari muncul di semua rentang yang disentuhnya', () async {
      await repo.save(EventDraft(
        title: 'Liburan',
        start: DateTime(2026, 12, 30, 20),
        end: DateTime(2027, 1, 2, 8),
      ));
      for (final d in [DateTime(2026, 12, 30), DateTime(2026, 12, 31), DateTime(2027, 1, 1), DateTime(2027, 1, 2)]) {
        expect(await repo.watchRange(d, addDays(d, 1)).first, hasLength(1), reason: '$d');
      }
      expect(await repo.watchRange(DateTime(2027, 1, 3), DateTime(2027, 1, 4)).first, isEmpty);
    });

    test('event yang berakhir tepat di awal rentang tidak ikut', () async {
      await repo.save(EventDraft(
        title: 'Malam',
        start: DateTime(2026, 12, 20, 22),
        end: DateTime(2026, 12, 21),
      ));
      expect(await repo.watchRange(DateTime(2026, 12, 21), DateTime(2026, 12, 22)).first, isEmpty);
    });
  });
}
