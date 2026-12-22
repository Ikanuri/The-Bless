import 'dart:convert';

import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:the_bless/app.dart';
import 'package:the_bless/core/tz.dart';
import 'package:the_bless/data/database.dart';
import 'package:the_bless/data/event_repository.dart';
import 'package:the_bless/data/task_repository.dart';
import 'package:the_bless/features/calendar/layout.dart';
import 'package:the_bless/io/backup.dart';
import 'package:the_bless/io/xlsx_export.dart';

void main() {
  late AppDatabase db;
  late TaskRepository repo;

  setUpAll(() async => initializeDateFormatting('id_ID'));
  setUp(() {
    ensureTzInitialized();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TaskRepository(db);
  });
  tearDown(() => db.close());

  test('assignColumns: tumpang tindih berbagi lebar, yang terpisah tidak', () {
    final r = assignColumns([(s: 600, e: 660), (s: 600, e: 630), (s: 700, e: 720)]);
    expect([(r[0].column, r[0].columns), (r[1].column, r[1].columns)], [(0, 2), (1, 2)]);
    expect((r[2].column, r[2].columns), (0, 1));
    expect(assignColumns([]), isEmpty);
  });

  group('repositori', () {
    test('tanggal bawaan hari ini; judul kosong tidak disimpan', () async {
      final now = DateTime.now();
      final id = (await repo.save(TaskDraft(title: ' Beli susu ')))!;
      final d = await repo.draftOf(id);
      expect((d.title, d.date, d.minute, d.done), ('Beli susu', DateTime(now.year, now.month, now.day), null, false));
      expect(await repo.save(TaskDraft(title: '  ')), isNull);
      expect(await db.select(db.tasks).get(), hasLength(1));
    });

    test('centang mencatat waktu selesai, batal centang menghapusnya', () async {
      final id = (await repo.save(TaskDraft(title: 'A')))!;
      final t = DateTime(2026, 12, 22, 10);
      await repo.setDone(id, true, now: t);
      var row = (await db.select(db.tasks).get()).single;
      expect((row.done, row.completedAt != null), (true, true));
      await repo.setDone(id, false);
      row = (await db.select(db.tasks).get()).single;
      expect((row.done, row.completedAt), (false, null));
    });

    test('rentang menurut tanggal tenggat, jam terurut, tanggal tidak bergeser', () async {
      await repo.save(TaskDraft(title: 'siang', date: DateTime(2026, 12, 22, 23, 59), minute: 13 * 60));
      await repo.save(TaskDraft(title: 'pagi', date: DateTime(2026, 12, 22), minute: 8 * 60));
      await repo.save(TaskDraft(title: 'besok', date: DateTime(2026, 12, 23)));
      final day = await repo.watchRange(DateTime(2026, 12, 22), DateTime(2026, 12, 23)).first;
      expect(day.map((t) => t.title), ['pagi', 'siang']);
      expect(TaskRepository.dateOf(day.first), DateTime(2026, 12, 22));
      expect(await repo.watchRange(DateTime(2026, 12, 22), DateTime(2026, 12, 24)).first, hasLength(3));
    });

    test('ubah dan hapus', () async {
      final id = (await repo.save(TaskDraft(title: 'A', minute: 600)))!;
      final d = await repo.draftOf(id)
        ..title = 'B'
        ..minute = null;
      await repo.save(d);
      final r = await repo.draftOf(id);
      expect((r.title, r.minute), ('B', null));
      await repo.delete(id);
      expect(await db.select(db.tasks).get(), isEmpty);
    });
  });

  test('migrasi v4 -> v5 membuat tabel tugas dan data lama utuh', () async {
    final old = AppDatabase.forTesting(NativeDatabase.memory(setup: (raw) {
      raw.execute('PRAGMA user_version = 4');
      raw.execute('''CREATE TABLE notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL DEFAULT '',
        body TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        note_date INTEGER NULL,
        pinned INTEGER NOT NULL DEFAULT 0 CHECK (pinned IN (0, 1)))''');
      raw.execute("INSERT INTO notes (title, body, created_at, updated_at, note_date) VALUES ('Lama', 'isi', 1, 1, 86400)");
    }));
    addTearDown(old.close);
    expect((await old.select(old.notes).get()).single.title, 'Lama');
    await TaskRepository(old).save(TaskDraft(title: 'Baru'));
    expect((await old.select(old.tasks).get()).single.title, 'Baru');
  });

  group('cadangan dan ekspor', () {
    test('cadangan memuat tugas; cadangan format 1 tanpa tugas tetap bisa dipulihkan', () async {
      await repo.save(TaskDraft(title: 'T1', notes: 'cat', date: DateTime(2026, 12, 25), minute: 570));
      final id = (await repo.save(TaskDraft(title: 'T2', date: DateTime(2026, 12, 26))))!;
      await repo.setDone(id, true);
      final backup = await buildBackup(db);
      expect(kBackupFormat, 2);

      final db2 = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db2.close);
      await TaskRepository(db2).save(TaskDraft(title: 'Akan hilang'));
      await restoreBackup(db2, backup);
      final rows = await db2.select(db2.tasks).get();
      expect(rows.map((t) => (t.title, t.done, t.dueMinute)).toSet(), {('T1', false, 570), ('T2', true, null)});
      expect(TaskRepository.dateOf(rows.firstWhere((t) => t.title == 'T1')), DateTime(2026, 12, 25));

      final v1 = jsonDecode(backup) as Map<String, dynamic>
        ..['format'] = 1
        ..remove('tasks');
      await restoreBackup(db2, jsonEncode(v1));
      expect(await db2.select(db2.tasks).get(), isEmpty);
    });

    test('xlsx punya lembar Tugas', () async {
      await repo.save(TaskDraft(title: '=SUM(A1)', date: DateTime(2026, 12, 24), minute: 9 * 60 + 5));
      final bytes = buildXlsx(instances: const [], reminders: const {}, rules: const {}, notes: const [], tasks: await db.select(db.tasks).get());
      final book = Excel.decodeBytes(bytes);
      expect(book.tables.keys, containsAll(['Event', 'Catatan', 'Tugas']));
      String cell(int c, int r) =>
          book['Tugas'].cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r)).value?.toString() ?? '';
      expect((cell(0, 1), cell(1, 1), cell(2, 1), cell(4, 1)), ('2026-12-24', '09:05', '=SUM(A1)', 'Tidak'));
    });
  });

  group('tampilan', () {
    Future<void> boot(WidgetTester t) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(BlessApp(database: db));
      await t.pumpAndSettle();
    }

    Future<void> settle(WidgetTester t) async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await t.pumpAndSettle();
    }

    testWidgets('tab Tugas: buat, centang masuk "Selesai", batal centang kembali', (t) async {
      await boot(t);
      await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Tugas')));
      await t.pumpAndSettle();
      expect(find.text('Belum ada tugas'), findsOneWidget);

      await t.tap(find.byTooltip('Tugas baru'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, 'Judul tugas'), 'Bayar listrik');
      await t.tap(find.byType(BackButton));
      await settle(t);
      expect(find.text('Bayar listrik'), findsOneWidget);

      final id = (await t.runAsync(() => db.select(db.tasks).get()))!.single.id;
      await t.tap(find.byKey(ValueKey('task-box-$id')));
      await settle(t);
      expect(find.text('Selesai (1)'), findsOneWidget);
      expect(find.text('Semua tugas selesai'), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('toggle-selesai')));
      await t.pumpAndSettle();
      expect(find.text('Bayar listrik'), findsOneWidget);
      await t.tap(find.byKey(ValueKey('task-box-$id')));
      await settle(t);
      expect(find.text('Selesai (1)'), findsNothing);
    });

    testWidgets('kalender 3 hari: blok tugas berjam, chip tanpa jam, centang dari blok, bisa disembunyikan', (t) async {
      final now = DateTime.now();
      final hour = now.hour.clamp(1, 21);
      await t.runAsync(() async {
        await repo.save(TaskDraft(title: 'Antar jaya', minute: hour * 60));
        await repo.save(TaskDraft(title: 'Beli roti'));
        await repo.save(TaskDraft(title: 'Cek stok'));
      });
      await boot(t);
      await t.tap(find.byTooltip('Tampilan'));
      await t.pumpAndSettle();
      await t.tap(find.text('3 hari').last);
      await settle(t);

      expect(find.text('Antar jaya'), findsOneWidget);
      expect(find.text('2 tugas'), findsOneWidget);

      final timed = (await t.runAsync(() => db.select(db.tasks).get()))!.firstWhere((r) => r.title == 'Antar jaya');
      await t.tap(find.byKey(ValueKey('task-check-${timed.id}')));
      await settle(t);
      final after = (await t.runAsync(() => db.select(db.tasks).get()))!.firstWhere((r) => r.id == timed.id);
      expect(after.done, isTrue);
      final text = t.widget<Text>(find.text('Antar jaya'));
      expect(text.style?.decoration, TextDecoration.lineThrough);

      await t.tap(find.byTooltip('Sembunyikan tugas'));
      await settle(t);
      expect(find.text('Antar jaya'), findsNothing);
      expect(find.text('2 tugas'), findsNothing);
    });

    testWidgets('chip tanpa jam membuka daftar dan bisa dicentang', (t) async {
      await t.runAsync(() async {
        await repo.save(TaskDraft(title: 'Beli roti'));
      });
      await boot(t);
      await t.tap(find.byTooltip('Tampilan'));
      await t.pumpAndSettle();
      await t.tap(find.text('3 hari').last);
      await settle(t);
      await t.tap(find.text('1 tugas'));
      await settle(t);
      expect(find.text('Beli roti'), findsOneWidget);
      await t.tap(find.byType(Checkbox));
      await settle(t);
      final row = (await t.runAsync(() => db.select(db.tasks).get()))!.single;
      expect(row.done, isTrue);
    });
    testWidgets('tugas dan acara pada jam sama berdampingan, tidak saling menutup', (t) async {
      final now = DateTime.now();
      final hour = now.hour.clamp(1, 21);
      await t.runAsync(() async {
        await repo.save(TaskDraft(title: 'Beli susu', minute: hour * 60));
        await EventRepository(db).save(EventDraft(
          title: 'Rapat tim',
          start: DateTime(now.year, now.month, now.day, hour),
          end: DateTime(now.year, now.month, now.day, hour + 1),
        ));
      });
      await boot(t);
      await t.tap(find.byTooltip('Tampilan'));
      await t.pumpAndSettle();
      await t.tap(find.text('Hari').last);
      await settle(t);
      final event = find.textContaining('Rapat tim', findRichText: true);
      final task = find.text('Beli susu');
      expect(event, findsOneWidget);
      expect(task, findsOneWidget);
      // Berdampingan: kolom berbeda, dan masing-masing hanya setengah lebar kolom.
      expect(t.getTopLeft(event).dx, lessThan(t.getTopLeft(task).dx));
      expect(t.getTopLeft(task).dx, greaterThan(t.getCenter(event).dx - 1));
    });

    Finder gridBackground() =>
        find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_TilePainter');

    testWidgets('ketuk petak kosong menawarkan Acara atau Tugas; Tugas terisi tanggal dan jam', (t) async {
      await boot(t);
      await t.tap(find.byTooltip('Tampilan'));
      await t.pumpAndSettle();
      await t.tap(find.text('Hari').last);
      await settle(t);
      await t.tapAt(Offset(t.getCenter(gridBackground().first).dx, 1200));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('buat-acara')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('buat-tugas')));
      await t.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Judul tugas'), findsOneWidget);
      expect(find.text('Tambah jam'), findsNothing); // jam terisi dari posisi ketukan
      await t.enterText(find.widgetWithText(TextField, 'Judul tugas'), 'Dari kalender');
      await t.tap(find.byType(BackButton));
      await settle(t);
      final row = (await t.runAsync(() => db.select(db.tasks).get()))!.single;
      expect((row.title, row.dueMinute != null), ('Dari kalender', true));
    });

    testWidgets('ketuk petak kosong → Acara membuka formulir acara', (t) async {
      await boot(t);
      await t.tap(find.byTooltip('Tampilan'));
      await t.pumpAndSettle();
      await t.tap(find.text('Hari').last);
      await settle(t);
      await t.tapAt(Offset(t.getCenter(gridBackground().first).dx, 1200));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('buat-acara')));
      await t.pumpAndSettle();
      expect(find.text('Tambahkan judul'), findsOneWidget);
    });

    testWidgets('tugas disembunyikan: ketuk petak kosong langsung ke formulir acara', (t) async {
      await boot(t);
      await t.tap(find.byTooltip('Tampilan'));
      await t.pumpAndSettle();
      await t.tap(find.text('Hari').last);
      await settle(t);
      await t.tap(find.byTooltip('Sembunyikan tugas'));
      await settle(t);
      await t.tapAt(Offset(t.getCenter(gridBackground().first).dx, 1200));
      await t.pumpAndSettle();
      expect(find.text('Tambahkan judul'), findsOneWidget);
    });
  });
}
