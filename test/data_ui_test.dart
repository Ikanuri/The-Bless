import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:the_bless/core/recurrence.dart';
import 'package:the_bless/core/tz.dart';
import 'package:the_bless/data/database.dart';
import 'package:the_bless/data/event_repository.dart';
import 'package:the_bless/features/settings/settings_page.dart';
import 'package:the_bless/io/data_service.dart';
import 'package:the_bless/io/file_gateway.dart';

class FakeFiles implements FileGateway {
  final List<({String name, Uint8List bytes, String mime})> saved = [];
  PickedFile? toPick;
  bool cancelSave = false;

  @override
  Future<bool> save({required String fileName, required Uint8List bytes, required String mimeType}) async {
    if (cancelSave) return false;
    saved.add((name: fileName, bytes: bytes, mime: mimeType));
    return true;
  }

  @override
  Future<PickedFile?> pick() async => toPick;
}

PickedFile text(String s, [String name = 'x.ics']) => PickedFile(name, Uint8List.fromList(utf8.encode(s)));

void main() {
  late AppDatabase db;
  late FakeFiles files;
  late DataService svc;

  setUpAll(() => initializeDateFormatting('id_ID'));
  setUp(() {
    ensureTzInitialized();
    localTzid = 'Asia/Jakarta';
    db = AppDatabase.forTesting(NativeDatabase.memory());
    files = FakeFiles();
    svc = DataService(db: db, files: files, clock: () => DateTime(2026, 12, 21));
  });
  tearDown(() => db.close());

  Future<void> add(String title) => EventRepository(db)
      .save(EventDraft(title: title, start: DateTime.utc(2026, 12, 22, 3), end: DateTime.utc(2026, 12, 22, 4)))
      .then((_) {});

  group('DataService', () {
    test('ekspor xlsx: nama berkas, tipe, dan pesan', () async {
      await add('Rapat');
      final r = await svc.exportXlsx(DateTime(2026), DateTime(2027));
      expect(r.isError, isFalse);
      expect(files.saved.single.name, 'the-bless-20261221.xlsx');
      expect(files.saved.single.mime, contains('spreadsheetml'));
      expect(files.saved.single.bytes.sublist(0, 2), [0x50, 0x4B]); // zip "PK"
      expect(r.message, contains('1 acara'));
    });

    test('rentang ekspor dibatasi lima tahun', () async {
      await EventRepository(db).save(EventDraft(
        title: 'Harian',
        start: DateTime.utc(2026, 1, 1, 3),
        end: DateTime.utc(2026, 1, 1, 4),
        rule: RecurrenceRule.tryParse('FREQ=DAILY'),
      ));
      final r = await svc.exportXlsx(DateTime(2026), DateTime(2100));
      expect(r.isError, isFalse);
      expect(r.message, contains('${365 * 5 + 1} acara')); // 2026-01-01 .. 2030-12-31
    });

    test('dibatalkan di pemilih berkas tidak dianggap galat', () async {
      files.cancelSave = true;
      expect((await svc.exportIcs()).cancelled, isTrue);
      expect((await svc.backup()).cancelled, isTrue);
      expect((await svc.importIcsFile()).cancelled, isTrue); // toPick null
      expect((await svc.restore()).cancelled, isTrue);
    });

    test('ekspor .ics lalu impor kembali ke database lain', () async {
      await add('Rapat');
      await svc.exportIcs();
      expect(files.saved.single.name, 'the-bless-20261221.ics');
      expect(files.saved.single.mime, 'text/calendar');

      final db2 = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db2.close);
      final f2 = FakeFiles()..toPick = PickedFile('a.ics', files.saved.single.bytes);
      final r = await DataService(db: db2, files: f2).importIcsFile();
      expect(r.message, contains('1 acara baru'));
      expect((await db2.select(db2.events).get()).single.title, 'Rapat');
    });

    test('impor menolak berkas yang bukan .ics dan yang kosong', () async {
      files.toPick = text('halo dunia');
      expect((await svc.importIcsFile()).isError, isTrue);
      files.toPick = text('BEGIN:VCALENDAR\r\nEND:VCALENDAR\r\n');
      final r = await svc.importIcsFile();
      expect(r.isError, isTrue);
      expect(r.message, contains('Tidak ada acara'));
    });

    test('impor melaporkan peringatan', () async {
      files.toPick = text('BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:a\r\nDTSTART:20261221T030000Z\r\n'
          'RRULE:FREQ=YEARLY;BYWEEKNO=3\r\nSUMMARY:Aneh\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n');
      final r = await svc.importIcsFile();
      expect(r.isError, isFalse);
      expect(r.details, isNotEmpty);
    });

    test('cadangan lalu pulihkan; berkas salah ditolak tanpa merusak data', () async {
      await add('Asli');
      await svc.backup();
      expect(files.saved.single.name, 'the-bless-cadangan-20261221.json');
      await add('Tambahan');

      files.toPick = PickedFile('c.json', files.saved.single.bytes);
      final r = await svc.restore();
      expect(r.message, contains('1 acara'));
      expect((await db.select(db.events).get()).map((e) => e.title), ['Asli']);

      files.toPick = text('{"bukan":"cadangan"}', 'x.json');
      final bad = await svc.restore();
      expect(bad.isError, isTrue);
      expect((await db.select(db.events).get()).map((e) => e.title), ['Asli']);
    });
  });

  group('halaman setelan', () {
    Future<void> open(WidgetTester t) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: SettingsPage(database: db, files: files),
      ));
      await t.pump();
    }

    Future<void> settle(WidgetTester t) async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
    }

    testWidgets('ekspor .ics menampilkan pemberitahuan', (t) async {
      await open(t);
      await t.tap(find.text('Ekspor kalender (.ics)'));
      await settle(t);
      expect(files.saved, hasLength(1));
      expect(find.textContaining('diekspor ke .ics'), findsOneWidget);
    });

    testWidgets('impor berkas salah menampilkan dialog galat', (t) async {
      files.toPick = text('bukan kalender');
      await open(t);
      await t.tap(find.text('Impor kalender (.ics)'));
      await settle(t);
      expect(find.text('Tidak berhasil'), findsOneWidget);
      expect(find.textContaining('bukan kalender .ics'), findsOneWidget);
    });

    testWidgets('pulihkan meminta konfirmasi; Batal tidak memilih berkas', (t) async {
      files.toPick = text('{}');
      await open(t);
      await t.tap(find.text('Pulihkan dari cadangan'));
      await t.pumpAndSettle();
      expect(find.textContaining('SEMUA acara'), findsOneWidget);
      await t.tap(find.text('Batal'));
      await settle(t);
      expect(find.text('Tidak berhasil'), findsNothing);
    });
  });
}
