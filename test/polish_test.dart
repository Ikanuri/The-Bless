import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_bless/app.dart';
import 'package:the_bless/core/app_settings.dart';
import 'package:the_bless/core/tz.dart';
import 'package:the_bless/data/database.dart';
import 'package:the_bless/data/event_repository.dart';
import 'package:the_bless/widget/agenda_publisher.dart';
import 'package:the_bless/widget/agenda_snapshot.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('pengaturan', () {
    test('tersimpan dan dimuat kembali', () async {
      SharedPreferences.setMockInitialValues({});
      final a = await AppSettings.load();
      expect((a.themeMode, a.firstWeekday), (ThemeMode.system, DateTime.monday));
      await a.setThemeMode(ThemeMode.dark);
      await a.setFirstWeekday(DateTime.sunday);
      final b = await AppSettings.load();
      expect((b.themeMode, b.firstWeekday), (ThemeMode.dark, DateTime.sunday));
    });

    test('nilai tersimpan yang tidak sah jatuh ke bawaan', () async {
      SharedPreferences.setMockInitialValues({'settings.themeMode': 'ungu', 'settings.firstWeekday': 3});
      final s = await AppSettings.load();
      expect((s.themeMode, s.firstWeekday), (ThemeMode.system, DateTime.monday));
    });

    test('perubahan memberi tahu pendengar, perubahan sama tidak', () async {
      final s = AppSettings();
      var n = 0;
      s.addListener(() => n++);
      await s.setThemeMode(ThemeMode.light);
      await s.setThemeMode(ThemeMode.light);
      await s.setFirstWeekday(DateTime.saturday);
      expect(n, 2);
    });
  });

  group('agenda widget', () {
    late AppDatabase db;
    late EventRepository repo;
    final now = DateTime(2026, 12, 21, 10);

    setUp(() {
      ensureTzInitialized();
      localTzid = 'Asia/Jakarta';
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = EventRepository(db);
    });
    tearDown(() => db.close());

    Future<Map<String, dynamic>> snapshot({int limit = kAgendaLimit}) async {
      final list = await repo.watchRange(now.subtract(const Duration(days: 2)), now.add(const Duration(days: 30))).first;
      return jsonDecode(buildAgendaJson(list, now, limit: limit)) as Map<String, dynamic>;
    }

    Future<void> add(String t, DateTime s, DateTime e, {bool allDay = false}) =>
        repo.save(EventDraft(title: t, start: s, end: e, allDay: allDay)).then((_) {});

    test('hanya yang belum berakhir, terurut; yang sedang berlangsung ikut', () async {
      await add('Kemarin', DateTime(2026, 12, 20, 9), DateTime(2026, 12, 20, 10));
      await add('Selesai tadi', DateTime(2026, 12, 21, 8), DateTime(2026, 12, 21, 9));
      await add('Berlangsung', DateTime(2026, 12, 21, 9, 30), DateTime(2026, 12, 21, 11));
      await add('Nanti', DateTime(2026, 12, 21, 15), DateTime(2026, 12, 21, 16));
      await add('Besok', DateTime(2026, 12, 22, 9), DateTime(2026, 12, 22, 10));
      final items = (await snapshot())['items'] as List;
      expect(items.map((i) => i['title']), ['Berlangsung', 'Nanti', 'Besok']);
      expect(items[1]['when'], contains('15:00'));
      expect(items[0]['endMs'], DateTime(2026, 12, 21, 11).millisecondsSinceEpoch);
    });

    test('acara seharian: hari ini ikut, kemarin tidak; berlaku sampai akhir hari terakhir', () async {
      await add('Libur kemarin', DateTime(2026, 12, 20), DateTime(2026, 12, 21), allDay: true);
      await add('Libur hari ini', DateTime(2026, 12, 21), DateTime(2026, 12, 22), allDay: true);
      final items = (await snapshot())['items'] as List;
      expect(items.map((i) => i['title']), ['Libur hari ini']);
      expect(items.single['when'], contains('Seharian'));
      expect(items.single['endMs'], DateTime(2026, 12, 22).millisecondsSinceEpoch);
    });

    test('dibatasi jumlahnya dan kosong tidak error', () async {
      expect((await snapshot())['items'], isEmpty);
      for (var i = 0; i < 10; i++) {
        await add('E$i', DateTime(2026, 12, 22, 8 + i), DateTime(2026, 12, 22, 9 + i));
      }
      final items = (await snapshot(limit: 4))['items'] as List;
      expect(items.map((i) => i['title']), ['E0', 'E1', 'E2', 'E3']);
    });

    test('publisher menulis ke SharedPreferences dengan kunci yang dibaca widget native', () async {
      SharedPreferences.setMockInitialValues({});
      await add('Nanti', DateTime(2026, 12, 21, 15), DateTime(2026, 12, 21, 16));
      final json = await AgendaPublisher(repo, clock: () => now).publish();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('widget_agenda'), json);
      expect(((jsonDecode(json) as Map)['items'] as List).single['title'], 'Nanti');
    });
  });

  group('tampilan', () {
    late AppDatabase db;
    setUp(() {
      ensureTzInitialized();
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });
    tearDown(() => db.close());

    Future<void> openApp(WidgetTester t, AppSettings s) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(BlessApp(database: db, settings: s));
      await t.pumpAndSettle();
    }

    testWidgets('tema gelap dari pengaturan, dan bisa diganti dari Setelan', (t) async {
      final s = AppSettings();
      await openApp(t, s);
      ThemeMode mode() => t.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;
      expect(mode(), ThemeMode.system);

      await t.tap(find.text('Setelan').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Gelap'));
      await t.pumpAndSettle();
      expect(s.themeMode, ThemeMode.dark);
      expect(mode(), ThemeMode.dark);
    });

    testWidgets('hari pertama minggu mengubah kepala kolom kalender', (t) async {
      final s = AppSettings();
      await openApp(t, s);
      List<String> header() => [
            for (final w in t.widgetList<Text>(find.byType(Text)))
              if (const {'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'}.contains(w.data)) w.data!,
          ].take(7).toList();
      expect(header().first, 'Sen');

      await t.tap(find.text('Setelan').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Minggu').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Kalender').last);
      await t.pumpAndSettle();
      expect(header().first, 'Min');
      expect(header().last, 'Sab');
    });
  });
}
