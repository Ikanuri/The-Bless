import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_bless/app.dart';
import 'package:the_bless/core/app_settings.dart';
import 'package:the_bless/core/date_utils.dart';
import 'package:the_bless/core/tz.dart';
import 'package:the_bless/data/database.dart';

void main() {
  setUpAll(() async => initializeDateFormatting('id_ID'));

  test('nomor minggu ISO', () {
    expect(isoWeekNumber(DateTime(2026, 12, 21)), 52);
    expect(isoWeekNumber(DateTime(2026, 1, 1)), 1);
    expect(isoWeekNumber(DateTime(2021, 1, 3)), 53);
    expect(isoWeekNumber(DateTime(2024, 12, 30)), 1);
  });

  test('pengaturan baru: bawaan, batas, dan tersimpan', () async {
    SharedPreferences.setMockInitialValues({});
    final a = await AppSettings.load();
    expect((a.customDays, a.showWeekNumbers, a.roundedGrid), (5, true, true));
    await a.setCustomDays(99);
    expect(a.customDays, kMaxCustomDays);
    await a.setCustomDays(0);
    expect(a.customDays, kMinCustomDays);
    await a.setCustomDays(4);
    await a.setShowWeekNumbers(false);
    await a.setRoundedGrid(false);
    final b = await AppSettings.load();
    expect((b.customDays, b.showWeekNumbers, b.roundedGrid), (4, false, false));
  });

  group('tampilan berjam banyak hari', () {
    late AppDatabase db;
    setUp(() {
      ensureTzInitialized();
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });
    tearDown(() => db.close());

    Future<void> open(WidgetTester t, AppSettings s) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(BlessApp(database: db, settings: s));
      await t.pumpAndSettle();
    }

    Future<void> pick(WidgetTester t, String label) async {
      await t.tap(find.byTooltip('Tampilan'));
      await t.pumpAndSettle();
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }

    int headers(WidgetTester t) => t
        .widgetList<Text>(find.byType(Text))
        .where((w) => const {'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'}.contains(w.data))
        .length;

    testWidgets('3 hari: tiga kolom dan lencana nomor minggu', (t) async {
      final s = AppSettings();
      await open(t, s);
      await pick(t, '3 hari');
      expect(headers(t), 3);
      expect(find.byKey(const ValueKey('week-number')), findsOneWidget);
    });

    testWidgets('kustom memakai jumlah hari dari dialog dan menyimpannya', (t) async {
      final s = AppSettings();
      await open(t, s);
      await t.tap(find.byTooltip('Tampilan'));
      await t.pumpAndSettle();
      await t.tap(find.text('Atur jumlah hari kustom…'));
      await t.pumpAndSettle();
      await t.tap(find.text('4 hari'));
      await t.pumpAndSettle();
      expect(s.customDays, 4);
      expect(headers(t), 4);
    });

    testWidgets('nomor minggu bisa dimatikan', (t) async {
      final s = AppSettings(showWeekNumbers: false);
      await open(t, s);
      await pick(t, '3 hari');
      expect(find.byKey(const ValueKey('week-number')), findsNothing);
    });

    testWidgets('geser halaman maju sebanyak jumlah hari, tombol Hari ini kembali', (t) async {
      final s = AppSettings();
      await open(t, s);
      await pick(t, '3 hari');
      String firstDay() => t
          .widgetList<Text>(find.byType(Text))
          .map((w) => w.data)
          .firstWhere((d) => d != null && int.tryParse(d) != null && int.parse(d) <= 31 && d != '${isoWeekNumber(DateTime.now())}')!;
      final before = firstDay();
      await t.fling(find.byType(PageView).first, const Offset(-600, 0), 2000);
      await t.pumpAndSettle();
      expect(firstDay(), isNot(before));
      await t.tap(find.byTooltip('Hari ini'));
      await t.pumpAndSettle();
      expect(headers(t), 3);
    });

    testWidgets('petak membulat bisa diganti garis tanpa galat', (t) async {
      for (final rounded in [true, false]) {
        final s = AppSettings(roundedGrid: rounded);
        await open(t, s);
        await pick(t, 'Minggu');
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      }
    });
  });
}
