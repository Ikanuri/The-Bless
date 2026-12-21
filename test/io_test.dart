import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_bless/core/recurrence.dart';
import 'package:the_bless/core/tz.dart';
import 'package:the_bless/data/database.dart';
import 'package:the_bless/data/event_repository.dart';
import 'package:the_bless/data/note_repository.dart';
import 'package:the_bless/io/backup.dart';
import 'package:the_bless/io/ics_import.dart';
import 'package:the_bless/io/ics_reader.dart';
import 'package:the_bless/io/ics_writer.dart';
import 'package:the_bless/io/xlsx_export.dart';

DateTime z(int y, int m, int d, [int h = 2, int mi = 0]) => DateTime.utc(y, m, d, h, mi);
RecurrenceRule rule(String s) => RecurrenceRule.tryParse(s)!;

void main() {
  late AppDatabase db;
  late EventRepository repo;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    ensureTzInitialized();
    localTzid = 'Asia/Jakarta';
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = EventRepository(db);
  });
  tearDown(() => db.close());

  Future<String> exportAll(AppDatabase d) async {
    final events = await d.select(d.events).get();
    final rem = await EventRepository(d).remindersForEvents({for (final e in events) e.id});
    return writeIcs(events, rem);
  }

  final from = DateTime(2026, 12, 1);
  final to = DateTime(2027, 3, 1);
  Future<List<String>> snapshot(AppDatabase d) async {
    final list = await EventRepository(d).watchRange(from, to).first;
    list.sort((a, b) {
      final c = a.start.compareTo(b.start);
      return c != 0 ? c : a.displayTitle.compareTo(b.displayTitle);
    });
    return [for (final i in list) '${i.displayTitle}|${i.start.toIso8601String()}|${i.end.toIso8601String()}|${i.allDay}'];
  }

  group('penulis', () {
    test('format dasar: CRLF, pelipatan, escape, UTC untuk acara tunggal', () async {
      await repo.save(EventDraft(
        title: 'Rapat; penting, sekali',
        description: 'Baris 1\nBaris 2 ${'x' * 120}',
        location: r'Ruang A\B',
        start: z(2026, 12, 21, 2),
        end: z(2026, 12, 21, 3),
        reminders: [30, 1440, 0],
      ));
      final ics = await exportAll(db);
      expect(ics, startsWith('BEGIN:VCALENDAR\r\n'));
      expect(ics, endsWith('END:VCALENDAR\r\n'));
      expect(ics.replaceAll('\r\n', '').contains('\n'), isFalse); // tidak ada LF liar
      expect(ics, contains(r'SUMMARY:Rapat\; penting\, sekali'));
      expect(ics, contains(r'LOCATION:Ruang A\\B'));
      expect(ics, contains('DTSTART:20261221T020000Z'));
      expect(ics, contains('DTEND:20261221T030000Z'));
      for (final l in ics.split('\r\n')) {
        expect(l.length, lessThanOrEqualTo(75), reason: l);
      }
      expect(ics, contains('TRIGGER:-PT30M'));
      expect(ics, contains('TRIGGER:-P1D'));
      expect(ics, contains('TRIGGER:PT0S'));
    });

    test('seharian memakai VALUE=DATE dengan akhir eksklusif; pengingat 09.00', () async {
      await repo.save(EventDraft(
        title: 'Natal',
        allDay: true,
        start: DateTime(2026, 12, 25),
        end: DateTime(2026, 12, 26),
        reminders: [-540, 900],
      ));
      final ics = await exportAll(db);
      expect(ics, contains('DTSTART;VALUE=DATE:20261225'));
      expect(ics, contains('DTEND;VALUE=DATE:20261226'));
      expect(ics, contains('TRIGGER:PT9H'));
      expect(ics, contains('TRIGGER:-PT15H')); // sama dengan yang ditulis Google
    });

    test('acara berulang: TZID, RRULE, EXDATE, dan override dengan UID induk', () async {
      final id = await repo.save(EventDraft(
        title: 'Senam',
        start: z(2026, 12, 20, 19), // Senin 21 Des 02:00 WIB; BYDAY harus tetap MO
        end: z(2026, 12, 20, 20),
        rule: rule('FREQ=WEEKLY;BYDAY=MO'),
      ));
      final list = await repo.watchRange(from, to).first
        ..sort((a, b) => a.start.compareTo(b.start));
      await repo.deleteInstance(list[1], RecurrenceScope.thisOnly);
      final d = await repo.draftOfInstance(list[2])..title = 'Senam khusus';
      await repo.saveInstance(d, RecurrenceScope.thisOnly);
      expect(id, isPositive);

      final ics = await exportAll(db);
      expect(ics, contains('DTSTART;TZID=Asia/Jakarta:20261221T020000'));
      expect(ics, contains('RRULE:FREQ=WEEKLY;BYDAY=MO'));
      expect(ics, contains('EXDATE;TZID=Asia/Jakarta:20261228T020000'));
      expect(ics, contains('RECURRENCE-ID;TZID=Asia/Jakarta:20270104T020000'));
      final uids = RegExp(r'UID:(.+)').allMatches(ics).map((m) => m[1]).toList();
      expect(uids, hasLength(2));
      expect(uids[0], uids[1]); // override memakai UID induk
      expect(ics, isNot(contains('#')));
    });
  });

  group('pembaca', () {
    const google = 'BEGIN:VCALENDAR\r\n'
        'PRODID:-//Google Inc//Google Calendar 70.9054//EN\r\n'
        'VERSION:2.0\r\n'
        'X-WR-TIMEZONE:Asia/Jakarta\r\n'
        'BEGIN:VTIMEZONE\r\n'
        'TZID:Asia/Jakarta\r\n'
        'BEGIN:STANDARD\r\nTZOFFSETFROM:+0700\r\nTZOFFSETTO:+0700\r\nTZNAME:WIB\r\nDTSTART:19700101T000000\r\nEND:STANDARD\r\n'
        'END:VTIMEZONE\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART;TZID=Asia/Jakarta:20261221T090000\r\n'
        'DTEND;TZID=Asia/Jakarta:20261221T100000\r\n'
        'RRULE:FREQ=WEEKLY;BYDAY=MO\r\n'
        'EXDATE;TZID=Asia/Jakarta:20261228T090000\r\n'
        'UID:seri1@google.com\r\n'
        'SUMMARY:Senam\\, pagi\r\n'
        'DESCRIPTION:Baris satu\\nBaris dua yang sangat panjang sekali sampai harus\r\n'
        '  dilipat oleh Google\r\n'
        'LOCATION:Lapangan\r\n'
        'BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:Reminder\r\nTRIGGER:-PT30M\r\nEND:VALARM\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART;TZID=Asia/Jakarta:20270104T110000\r\n'
        'DTEND;TZID=Asia/Jakarta:20270104T120000\r\n'
        'RECURRENCE-ID;TZID=Asia/Jakarta:20270104T090000\r\n'
        'UID:seri1@google.com\r\n'
        'SUMMARY:Senam siang\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART;VALUE=DATE:20261225\r\n'
        'DTEND;VALUE=DATE:20261226\r\n'
        'UID:natal@google.com\r\n'
        'SUMMARY:Natal\r\n'
        'BEGIN:VALARM\r\nACTION:DISPLAY\r\nTRIGGER:-PT15H\r\nEND:VALARM\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART:20261230T030000Z\r\n'
        'DTEND:20261230T040000Z\r\n'
        'UID:utc@google.com\r\n'
        'SUMMARY:Janji\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART:20261231T030000Z\r\n'
        'DTEND:20261231T040000Z\r\n'
        'UID:batal@google.com\r\n'
        'STATUS:CANCELLED\r\n'
        'SUMMARY:Batal\r\n'
        'END:VEVENT\r\n'
        'END:VCALENDAR\r\n';

    test('sampel gaya Google dipahami penuh', () {
      final p = parseIcs(google);
      expect(p.skipped, 1); // yang dibatalkan
      expect(p.warnings, isEmpty);
      final seri = p.events.firstWhere((e) => e.title == 'Senam, pagi');
      expect(seri.tzid, 'Asia/Jakarta');
      expect(seri.start, z(2026, 12, 21, 2));
      expect(seri.end, z(2026, 12, 21, 3));
      expect(seri.rule.toString(), 'FREQ=WEEKLY;BYDAY=MO');
      expect(seri.exdateKeys, hasLength(1));
      expect(seri.reminders, [30]);
      expect(seri.description, startsWith('Baris satu\nBaris dua'));
      expect(seri.description, contains('harus dilipat oleh Google')); // lipatan terbuka tanpa spasi ganda hilang
      final ov = p.events.firstWhere((e) => e.isOverride);
      expect(ov.title, 'Senam siang');
      expect(ov.recurrenceKey, z(2027, 1, 4, 9));
      final natal = p.events.firstWhere((e) => e.title == 'Natal');
      expect(natal.allDay, isTrue);
      expect(natal.start, DateTime.utc(2026, 12, 25));
      expect(natal.end, DateTime.utc(2026, 12, 26));
      expect(natal.reminders, [900]);
      final janji = p.events.firstWhere((e) => e.title == 'Janji');
      expect(janji.start, z(2026, 12, 30, 3));
    });

    test('yang tidak didukung dilaporkan, bukan membuat impor gagal', () {
      final p = parseIcs('BEGIN:VCALENDAR\r\n'
          'BEGIN:VEVENT\r\nUID:a\r\nDTSTART:20261221T030000Z\r\nDTEND:20261221T040000Z\r\n'
          'RRULE:FREQ=YEARLY;BYWEEKNO=20\r\nSUMMARY:Aneh\r\nEND:VEVENT\r\n'
          'BEGIN:VEVENT\r\nUID:b\r\nDTSTART;TZID=Zona Antah Berantah:20261221T030000\r\nSUMMARY:Zona\r\nEND:VEVENT\r\n'
          'BEGIN:VEVENT\r\nUID:c\r\nSUMMARY:Tanpa tanggal\r\nEND:VEVENT\r\n'
          'END:VCALENDAR\r\n');
      expect(p.events, hasLength(2));
      expect(p.skipped, 1);
      expect(p.events.firstWhere((e) => e.title == 'Aneh').rule, isNull);
      expect(p.warnings.any((w) => w.contains('belum didukung')), isTrue);
      expect(p.warnings.any((w) => w.contains('Zona waktu')), isTrue);
    });

    test('nama zona Windows dipetakan; waktu mengambang memakai zona perangkat', () {
      final p = parseIcs('BEGIN:VCALENDAR\r\n'
          'BEGIN:VEVENT\r\nUID:w\r\nDTSTART;TZID=SE Asia Standard Time:20261221T090000\r\nDTEND;TZID=SE Asia Standard Time:20261221T100000\r\nSUMMARY:W\r\nEND:VEVENT\r\n'
          'BEGIN:VEVENT\r\nUID:f\r\nDTSTART:20261221T090000\r\nDTEND:20261221T100000\r\nSUMMARY:F\r\nEND:VEVENT\r\n'
          'END:VCALENDAR\r\n');
      expect(p.warnings, isEmpty);
      expect(p.events[0].start, z(2026, 12, 21, 2));
      expect(p.events[1].start, z(2026, 12, 21, 2)); // perangkat = Jakarta
    });

    test('sampah tidak membuat pembaca melempar', () {
      expect(parseIcs('').events, isEmpty);
      expect(parseIcs('bukan ics sama sekali').events, isEmpty);
      expect(parseIcs('BEGIN:VCALENDAR\nBEGIN:VEVENT\nDTSTART:xx\nEND:VEVENT').skipped, 1);
    });

    test('durasi pemicu: hari, minggu, absolut', () {
      final p = parseIcs('BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:d\r\nDTSTART:20261221T030000Z\r\nDURATION:PT90M\r\nSUMMARY:D\r\n'
          'BEGIN:VALARM\r\nTRIGGER:-P1W\r\nEND:VALARM\r\n'
          'BEGIN:VALARM\r\nTRIGGER:-P1DT2H\r\nEND:VALARM\r\n'
          'BEGIN:VALARM\r\nTRIGGER;VALUE=DATE-TIME:20261221T023000Z\r\nEND:VALARM\r\n'
          'BEGIN:VALARM\r\nTRIGGER:PT10M\r\nEND:VALARM\r\n' // setelah mulai: dibuang
          'END:VEVENT\r\nEND:VCALENDAR\r\n');
      final e = p.events.single;
      expect(e.end.difference(e.start), const Duration(minutes: 90));
      expect(e.reminders, [30, 1560, 10080]);
    });
  });

  group('round trip lewat database', () {
    Future<void> seed() async {
      await repo.save(EventDraft(
          title: 'Tunggal', location: 'Kantor', start: z(2026, 12, 22, 3), end: z(2026, 12, 22, 4), reminders: [15, 60]));
      await repo.save(EventDraft(
          title: 'Libur', allDay: true, start: DateTime(2026, 12, 25), end: DateTime(2026, 12, 27), reminders: [-540]));
      await repo.save(EventDraft(
          title: 'Senam', start: z(2026, 12, 20, 19), end: z(2026, 12, 20, 20), rule: rule('FREQ=WEEKLY;BYDAY=MO;COUNT=8'), reminders: [10]));
      await repo.save(EventDraft(
          title: 'Gajian',
          allDay: true,
          start: DateTime(2026, 12, 25),
          end: DateTime(2026, 12, 26),
          rule: rule('FREQ=MONTHLY;BYMONTHDAY=25')));
      final l = await repo.watchRange(from, to).first.then((v) => v.where((i) => i.displayTitle == 'Senam').toList()
        ..sort((a, b) => a.start.compareTo(b.start)));
      await repo.deleteInstance(l[1], RecurrenceScope.thisOnly);
      final d = await repo.draftOfInstance(l[3])..title = 'Senam khusus';
      d.start = d.start.add(const Duration(hours: 2));
      d.end = d.end.add(const Duration(hours: 2));
      await repo.saveInstance(d, RecurrenceScope.thisOnly);
    }

    test('ekspor lalu impor ke database kosong memberi tampilan yang sama', () async {
      await seed();
      final before = await snapshot(db);
      expect(before.length, greaterThan(8));
      final ics = await exportAll(db);

      final db2 = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db2.close);
      final report = await importParsed(db2, parseIcs(ics));
      expect(report.warnings, isEmpty);
      expect(report.skipped, 0);
      expect(await snapshot(db2), before);

      // Pengingat ikut utuh.
      final r2 = await EventRepository(db2).watchRange(from, to).first;
      final tunggal = r2.firstWhere((i) => i.displayTitle == 'Tunggal');
      expect(await EventRepository(db2).remindersOf(tunggal.event.id), [15, 60]);
      final libur = r2.firstWhere((i) => i.displayTitle == 'Libur');
      expect(await EventRepository(db2).remindersOf(libur.event.id), [-540]);
    });

    test('impor ulang berkas yang sama tidak menggandakan; perubahan memperbarui', () async {
      await seed();
      final ics = await exportAll(db);
      final before = await snapshot(db);
      final r1 = await importParsed(db, parseIcs(ics));
      expect(r1.added, 0);
      expect(r1.updated, greaterThan(0));
      expect(await snapshot(db), before);
      expect(await db.select(db.events).get(), hasLength(5)); // 4 acara + 1 override (yang dihapus hanya EXDATE)

      final edited = ics.replaceFirst('SUMMARY:Tunggal', 'SUMMARY:Tunggal diubah');
      final r2 = await importParsed(db, parseIcs(edited));
      expect(r2.added, 0);
      expect((await snapshot(db)).any((s) => s.startsWith('Tunggal diubah|')), isTrue);
    });
  });

  group('cadangan', () {
    test('cadangan lalu pulihkan mengembalikan semuanya, termasuk catatan', () async {
      await repo.save(EventDraft(title: 'A', start: z(2026, 12, 22, 3), end: z(2026, 12, 22, 4), reminders: [5]));
      await repo.save(EventDraft(
          title: 'Seri', start: z(2026, 12, 20, 19), end: z(2026, 12, 20, 20), rule: rule('FREQ=DAILY;COUNT=5')));
      final l = await repo.watchRange(from, to).first.then((v) => v.where((i) => i.displayTitle == 'Seri').toList()
        ..sort((a, b) => a.start.compareTo(b.start)));
      await repo.deleteInstance(l[1], RecurrenceScope.thisOnly);
      final d = await repo.draftOfInstance(l[2])..title = 'Seri khusus';
      await repo.saveInstance(d, RecurrenceScope.thisOnly);
      await NoteRepository(db).save(NoteDraft(title: 'N', body: 'isi', date: DateTime(2026, 12, 25), pinned: true));
      final before = await snapshot(db);
      final backup = await buildBackup(db);

      final db2 = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db2.close);
      await EventRepository(db2).save(EventDraft(title: 'Akan hilang', start: z(2026, 12, 22), end: z(2026, 12, 23)));
      final s = await restoreBackup(db2, backup);
      expect(s.notes, 1);
      expect(await snapshot(db2), before);
      final n = await NoteRepository(db2).watchAll().first;
      expect((n.single.title, n.single.pinned), ('N', true));
      expect(NoteRepository.fromStored(n.single.noteDate), DateTime(2026, 12, 25));
      final a = (await EventRepository(db2).watchRange(from, to).first).firstWhere((i) => i.displayTitle == 'A');
      expect(await EventRepository(db2).remindersOf(a.event.id), [5]);
    });

    test('berkas rusak ditolak dan database tidak berubah', () async {
      await repo.save(EventDraft(title: 'Aman', start: z(2026, 12, 22), end: z(2026, 12, 23)));
      for (final bad in ['', 'bukan json', '{"app":"Lain"}', '{"app":"The Bless","format":99}', '{"app":"The Bless","format":1,"events":[{"x":1}]}']) {
        await expectLater(restoreBackup(db, bad), throwsFormatException, reason: bad);
      }
      expect((await db.select(db.events).get()).single.title, 'Aman');
    });
  });

  test('xlsx: dua lembar dengan isi yang benar', () async {
    await repo.save(EventDraft(
        title: 'Rapat', location: 'Kantor', start: DateTime(2026, 12, 22, 9), end: DateTime(2026, 12, 22, 10), reminders: [30]));
    await repo.save(EventDraft(title: 'Libur', allDay: true, start: DateTime(2026, 12, 25), end: DateTime(2026, 12, 27), reminders: [-540]));
    await repo.save(EventDraft(
        title: 'Senam', start: DateTime(2026, 12, 21, 7), end: DateTime(2026, 12, 21, 8), rule: rule('FREQ=WEEKLY;COUNT=3')));
    await NoteRepository(db).save(NoteDraft(title: '=SUM(A1)', body: 'isi\nbaris dua', date: DateTime(2026, 12, 24)));

    final instances = await repo.watchRange(from, to).first;
    final ids = {for (final i in instances) i.event.id};
    final bytes = buildXlsx(
      instances: instances,
      reminders: await repo.remindersForEvents(ids),
      rules: {
        for (final i in instances)
          if (i.seriesId != null) i.seriesId!: rule('FREQ=WEEKLY;COUNT=3'),
      },
      notes: await db.select(db.notes).get(),
    );
    final book = Excel.decodeBytes(bytes);
    expect(book.tables.keys, containsAll(['Event', 'Catatan']));
    expect(book.tables.keys.contains('Sheet1'), isFalse);
    String cell(String sheet, int c, int r) =>
        book[sheet].cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r)).value?.toString() ?? '';
    expect(cell('Event', 0, 0), 'Tanggal Mulai');
    // Terurut menurut waktu: Senam(21), Rapat(22), Senam(28), Libur(25 → setelah 22) dst.
    final rows = [for (var r = 1; r < book['Event'].maxRows; r++) cell('Event', 4, r)];
    expect(rows.where((t) => t == 'Senam'), hasLength(3));
    final rapat = rows.indexOf('Rapat') + 1;
    expect(cell('Event', 0, rapat), '2026-12-22');
    expect(cell('Event', 1, rapat), '09:00');
    expect(cell('Event', 3, rapat), '10:00');
    expect(cell('Event', 5, rapat), 'Kantor');
    expect(cell('Event', 9, rapat), '30 menit sebelumnya');
    final libur = rows.indexOf('Libur') + 1;
    expect((cell('Event', 0, libur), cell('Event', 2, libur), cell('Event', 7, libur)), ('2026-12-25', '2026-12-26', 'Ya'));
    expect(cell('Event', 9, libur), 'Pada hari acara, 09.00');
    expect(cell('Catatan', 0, 1), '2026-12-24');
    expect(cell('Catatan', 1, 1), '=SUM(A1)'); // tetap teks, bukan rumus
    expect(cell('Catatan', 2, 1), 'isi\nbaris dua');
  });
}
