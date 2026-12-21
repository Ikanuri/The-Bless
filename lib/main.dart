import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'core/app_settings.dart';
import 'core/tz.dart';
import 'data/database.dart';
import 'data/event_repository.dart';
import 'reminders/android_reminder_platform.dart';
import 'reminders/reminder_background.dart';
import 'reminders/reminder_scheduler.dart';
import 'reminders/reminder_service.dart';
import 'startup_error.dart';
import 'widget/agenda_publisher.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await initializeDateFormatting('id_ID');
    await initLocalTzid();
    final db = AppDatabase();
    final settings = await AppSettings.load();
    final repo = EventRepository(db);

    // Pengingat bersifat tambahan: bila gagal dimulai, kalender dan catatan
    // tetap harus terbuka, dan alasannya ditampilkan di Setelan.
    ReminderService? service;
    String? reminderError;
    try {
      service = await _startReminders(repo);
    } catch (e, st) {
      debugPrint('Pengingat gagal dimulai: $e\n$st');
      reminderError = '$e';
    }

    runApp(BlessApp(database: db, reminders: service, reminderError: reminderError, settings: settings));
  } catch (e, st) {
    debugPrint('Aplikasi gagal dimulai: $e\n$st');
    runApp(StartupErrorApp(error: e, stack: st));
  }
}

Future<ReminderService> _startReminders(EventRepository repo) async {
  final platform = AndroidReminderPlatform();
  await platform.init();
  final service = ReminderService(
    platform: platform,
    scheduler: ReminderScheduler(repo: repo, platform: platform, afterSync: AgendaPublisher(repo).publish),
  )..start();
  unawaited(service.syncNow().then((_) {}, onError: (Object _) {}));
  unawaited(registerReminderRefill().catchError((Object _) {}));
  return service;
}
