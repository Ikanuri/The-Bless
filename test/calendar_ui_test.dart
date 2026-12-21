import 'package:drift/native.dart';
import 'package:flutter/widgets.dart' show EditableText, PageView, Size;
import 'package:material_ui/material_ui.dart' show AlertDialog, Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:the_bless/app.dart';
import 'package:the_bless/data/database.dart';
import 'package:the_bless/data/event_repository.dart';

void main() {
  late AppDatabase db;
  late EventRepository repo;

  setUpAll(() async => initializeDateFormatting('id_ID'));
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = EventRepository(db);
  });
  tearDown(() => db.close());

  Future<void> boot(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BlessApp(database: db));
    await tester.pumpAndSettle();
  }

  Future<void> addToday(WidgetTester tester, String title, {int hour = 10, String location = ''}) async {
    final now = DateTime.now();
    await tester.runAsync(() => repo.save(EventDraft(
          title: title,
          location: location,
          start: DateTime(now.year, now.month, now.day, hour),
          end: DateTime(now.year, now.month, now.day, hour + 1),
          reminders: [30],
        )));
  }

  testWidgets('tampilan Bulan menampilkan acara hari ini', (tester) async {
    await addToday(tester, 'Rapat tim');
    await boot(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Rapat tim'), findsOneWidget);
  });

  testWidgets('membuat acara lewat tombol + dan formulir', (tester) async {
    await boot(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Tambahkan judul'), findsOneWidget);

    await tester.enterText(find.byType(EditableText).first, 'Makan siang');
    await tester.tap(find.text('Simpan'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    final rows = await tester.runAsync(() => db.select(db.events).get());
    expect(rows, hasLength(1));
    expect(rows!.single.title, 'Makan siang');
    expect(await tester.runAsync(() => repo.remindersOf(rows.single.id)), [30]);
  });

  testWidgets('rincian acara, lalu hapus dengan konfirmasi', (tester) async {
    await addToday(tester, 'Dokter gigi', location: 'Klinik Sehat');
    await boot(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dokter gigi'));
    await tester.pumpAndSettle();
    expect(find.text('Klinik Sehat'), findsOneWidget);
    expect(find.text('30 menit sebelumnya'), findsOneWidget);

    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus acara?'), findsOneWidget);
    await tester.tap(find.text('Hapus').last);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    expect(await tester.runAsync(() => db.select(db.events).get()), isEmpty);
    expect(find.text('Dokter gigi'), findsNothing);
  });

  testWidgets('berganti ke Minggu, Hari, dan Jadwal', (tester) async {
    await addToday(tester, 'Senam pagi', hour: 8);
    await boot(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));

    for (final mode in ['Minggu', 'Hari', 'Jadwal']) {
      await tester.tap(find.byTooltip('Tampilan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(mode).last);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      // Blok acara memakai Text.rich, jadi cari juga teks kaya.
      expect(find.textContaining('Senam pagi', findRichText: true), findsOneWidget, reason: 'mode $mode');
    }
  });

  testWidgets('acara mingguan: dibuat dari formulir, satu kemunculan dihapus', (tester) async {
    await boot(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, 'Senam');

    await tester.tap(find.text('Tidak berulang'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Setiap minggu pada'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Setiap minggu pada'), findsOneWidget);

    await tester.tap(find.text('Simpan'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    final rows = (await tester.runAsync(() => db.select(db.events).get()))!;
    expect(rows, hasLength(1));
    expect(rows.single.rrule, startsWith('FREQ=WEEKLY'));
    expect(rows.single.exdates, '');

    final before = find.text('Senam').evaluate().length;
    expect(before, greaterThanOrEqualTo(1));

    await tester.tap(find.text('Senam').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Setiap minggu pada'), findsOneWidget);
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus acara berulang'), findsOneWidget);
    expect(find.text('Acara ini dan acara berikutnya'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Hapus')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    final after = (await tester.runAsync(() => db.select(db.events).get()))!;
    expect(after, hasLength(1)); // serinya tetap ada
    expect(after.single.exdates, isNotEmpty); // satu kemunculan dikecualikan
    expect(find.text('Senam').evaluate().length, before - 1);
  });

  testWidgets('menggeser bulan mengubah judul', (tester) async {
    await boot(tester);
    final now = DateTime.now();
    const bulan = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli',
      'Agustus', 'September', 'Oktober', 'November', 'Desember'
    ];
    expect(find.text('${bulan[now.month - 1]} ${now.year}'), findsOneWidget);
    await tester.drag(find.byType(PageView).first, const Offset(-350, 0));
    await tester.pumpAndSettle();
    final next = DateTime(now.year, now.month + 1);
    expect(find.text('${bulan[next.month - 1]} ${next.year}'), findsOneWidget);
  });
}
