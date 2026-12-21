import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:workmanager/workmanager.dart';

import '../core/tz.dart';
import '../data/database.dart';
import '../data/event_repository.dart';
import 'android_reminder_platform.dart';
import '../widget/agenda_publisher.dart';
import 'reminder_scheduler.dart';

const String kRefillUniqueName = 'bless-refill';
const String kRefillTaskName = 'refill-reminders';

/// Titik masuk isolat latar belakang WorkManager: mengisi ulang jendela
/// pengingat walau aplikasi tidak dibuka berhari-hari.
@pragma('vm:entry-point')
void reminderCallbackDispatcher() {
  Workmanager().executeTask((task, input) async {
    WidgetsFlutterBinding.ensureInitialized();
    AppDatabase? db;
    try {
      await initializeDateFormatting('id_ID');
      await initLocalTzid();
      final platform = AndroidReminderPlatform();
      await platform.init();
      db = AppDatabase();
      final repo = EventRepository(db);
      await ReminderScheduler(repo: repo, platform: platform, afterSync: AgendaPublisher(repo).publish).sync();
      return true;
    } catch (_) {
      return false; // WorkManager akan mencoba lagi dengan backoff.
    } finally {
      await db?.close();
    }
  });
}

/// Mendaftarkan pengisian ulang berkala (tiap 12 jam). Idempoten.
Future<void> registerReminderRefill() async {
  final wm = Workmanager();
  await wm.initialize(reminderCallbackDispatcher);
  await wm.registerPeriodicTask(
    kRefillUniqueName,
    kRefillTaskName,
    frequency: const Duration(hours: 12),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
}
