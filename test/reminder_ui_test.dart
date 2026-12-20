import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_bless/core/format.dart';
import 'package:the_bless/data/database.dart';
import 'package:the_bless/data/event_repository.dart';
import 'package:the_bless/features/settings/reminder_health_page.dart';
import 'package:the_bless/reminders/reminder_planner.dart';
import 'package:the_bless/reminders/reminder_platform.dart';
import 'package:the_bless/reminders/reminder_scheduler.dart';
import 'package:the_bless/reminders/reminder_service.dart';

import 'fake_platform.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('label pengingat acara berjam', () {
    expect(reminderLabel(0), 'Pada waktu acara');
    expect(reminderLabel(30), '30 menit sebelumnya');
    expect(reminderLabel(120), '2 jam sebelumnya');
    expect(reminderLabel(1440), '1 hari sebelumnya');
    expect(reminderLabel(10080), '1 minggu sebelumnya');
  });

  test('label pengingat acara seharian memakai jam 09.00', () {
    expect(reminderLabel(allDayMinutes(0), allDay: true), 'Pada hari acara, 09.00');
    expect(reminderLabel(allDayMinutes(1), allDay: true), '1 hari sebelumnya, 09.00');
    expect(reminderLabel(allDayMinutes(2), allDay: true), '2 hari sebelumnya, 09.00');
    expect(reminderLabel(allDayMinutes(7), allDay: true), '1 minggu sebelumnya, 09.00');
    expect(reminderLabel(30, allDay: true), '30 menit sebelumnya'); // di luar pola
  });

  test('panduan baterai per merek', () {
    expect(vendorGuide('Xiaomi'), contains('Xiaomi'));
    expect(vendorGuide('realme'), contains('OPPO'));
    expect(vendorGuide('vivo'), contains('vivo'));
    expect(vendorGuide('samsung'), contains('Samsung'));
    expect(vendorGuide('HONOR'), contains('Huawei'));
    expect(vendorGuide('google'), contains('Tanpa batasan'));
  });

  group('halaman cek keandalan', () {
    late AppDatabase db;
    late FakePlatform platform;
    late ReminderService service;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      db = AppDatabase.forTesting(NativeDatabase.memory());
      platform = FakePlatform();
      service = ReminderService(
        platform: platform,
        scheduler: ReminderScheduler(repo: EventRepository(db), platform: platform),
      );
    });
    tearDown(() => db.close());

    Future<void> open(WidgetTester t) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: ReminderHealthPage(service: service)));
      await t.pumpAndSettle();
    }

    testWidgets('semua siap', (t) async {
      await open(t);
      expect(find.textContaining('Pengingat siap'), findsOneWidget);
      expect(find.text('Perbaiki'), findsNothing);
    });

    testWidgets('masalah ditandai dan tombol Perbaiki membuka setelan yang tepat', (t) async {
      platform
        ..notifications = false
        ..exactAllowed = false
        ..battery = false;
      await open(t);
      expect(find.textContaining('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(find.text('Perbaiki'), findsNWidgets(3));

      await t.tap(find.text('Perbaiki').at(1)); // alarm tepat waktu (notifikasi, [saluran ok], alarm, baterai)
      await t.pump();
      expect(platform.opened, [SystemSettingsPage.exactAlarm]);
    });

    testWidgets('notifikasi uji dan alarm uji memakai ID cadangan', (t) async {
      await open(t);
      await t.tap(find.text('Kirim notifikasi uji'));
      await t.pumpAndSettle();
      expect(platform.calls, contains('show $kTestNowId'));

      await t.tap(find.text('Uji alarm 1 menit lagi'));
      await t.pumpAndSettle();
      expect(platform.scheduled.containsKey(kTestAlarmId), isTrue);
      final delta = platform.scheduled[kTestAlarmId]!.fireAt.difference(DateTime.now());
      expect(delta.inSeconds, inInclusiveRange(50, 61));
    });

    testWidgets('sinkronkan sekarang mencatat waktu sinkron', (t) async {
      await open(t);
      expect(find.textContaining('Belum pernah disinkronkan'), findsOneWidget);
      await t.tap(find.text('Sinkronkan sekarang'));
      // Drift memakai I/O sungguhan, jadi beri waktu di luar jam palsu tes.
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Sinkron:'), findsOneWidget); // snackbar
      final health = await t.runAsync(service.health);
      expect(health!.lastSync, isNotNull);
    });
  });
}
