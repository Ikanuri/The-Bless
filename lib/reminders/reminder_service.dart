import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reminder_platform.dart';
import 'reminder_scheduler.dart';

const String _kLastSyncKey = 'reminders.lastSyncMs';

/// Potret kesehatan sistem pengingat untuk layar "Cek Keandalan".
class ReminderHealth {
  const ReminderHealth({
    required this.notifications,
    required this.exactAlarm,
    required this.channel,
    required this.batteryUnrestricted,
    required this.manufacturer,
    required this.pendingCount,
    required this.nextFire,
    required this.lastSync,
  });

  final bool notifications;
  final bool exactAlarm;
  final bool channel;
  final bool batteryUnrestricted;
  final String manufacturer;
  final int pendingCount;
  final DateTime? nextFire;
  final DateTime? lastSync;

  /// Semua syarat wajib terpenuhi (baterai hanya saran).
  bool get ready => notifications && exactAlarm && channel;
}

/// Fasad untuk antarmuka: izin, sinkronisasi, dan cek kesehatan.
class ReminderService with WidgetsBindingObserver {
  ReminderService({required this.platform, required this.scheduler});

  final ReminderPlatform platform;
  final ReminderScheduler scheduler;

  /// Hasil sinkronisasi terakhir, untuk ditampilkan di layar cek.
  final ValueNotifier<SyncResult?> lastResult = ValueNotifier<SyncResult?>(null);

  void start() {
    WidgetsBinding.instance.addObserver(this);
    scheduler.start();
  }

  Future<void> stop() async {
    WidgetsBinding.instance.removeObserver(this);
    await scheduler.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) syncNow();
  }

  /// Meminta izin yang dibutuhkan bila belum ada. Aman dipanggil berulang.
  Future<void> ensurePermissions() async {
    if (!await platform.notificationsEnabled()) {
      await platform.requestNotificationsPermission();
    }
    if (!await platform.canScheduleExact()) {
      await platform.requestExactAlarmPermission();
    }
  }

  Future<SyncResult> syncNow() async {
    final r = await scheduler.sync();
    lastResult.value = r;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kLastSyncKey, DateTime.now().millisecondsSinceEpoch);
    return r;
  }

  Future<ReminderHealth> health() async {
    final pending = await platform.pending();
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt(_kLastSyncKey);
    return ReminderHealth(
      notifications: await platform.notificationsEnabled(),
      exactAlarm: await platform.canScheduleExact(),
      channel: await platform.channelEnabled(),
      batteryUnrestricted: await platform.ignoringBatteryOptimizations(),
      manufacturer: await platform.manufacturer(),
      pendingCount: pending.where((p) => p.id >= 100).length,
      nextFire: lastResult.value?.nextFire,
      lastSync: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
    );
  }
}

/// Membuat [ReminderService] tersedia bagi layar mana pun. Null di tes yang
/// tidak menyalakan pengingat.
class ReminderScope extends InheritedWidget {
  const ReminderScope({super.key, required this.service, this.error, required super.child});

  final ReminderService? service;

  /// Alasan pengingat tidak aktif bila gagal dimulai (ditampilkan di Setelan).
  final String? error;

  static String? errorOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ReminderScope>()?.error;

  static ReminderService? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReminderScope>()?.service;

  @override
  bool updateShouldNotify(ReminderScope old) => service != old.service || error != old.error;
}
