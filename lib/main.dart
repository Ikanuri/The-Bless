import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'core/tz.dart';
import 'data/database.dart';
import 'data/event_repository.dart';
import 'reminders/android_reminder_platform.dart';
import 'reminders/reminder_background.dart';
import 'reminders/reminder_scheduler.dart';
import 'reminders/reminder_service.dart';
import 'widget/agenda_publisher.dart';
import 'core/app_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  await initLocalTzid();
  final db = AppDatabase();
  final settings = await AppSettings.load();
  final repo = EventRepository(db);

  final platform = AndroidReminderPlatform();
  await platform.init();
  final service = ReminderService(
    platform: platform,
    scheduler: ReminderScheduler(repo: repo, platform: platform, afterSync: AgendaPublisher(repo).publish),
  )..start();
  unawaited(service.syncNow());
  unawaited(registerReminderRefill().catchError((Object _) {}));

  runApp(BlessApp(database: db, reminders: service, settings: settings));
}
