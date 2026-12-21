import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'reminder_platform.dart';

const String kReminderChannelId = 'bless_reminders_v1';
const String kReminderChannelName = 'Pengingat acara';

/// Nama drawable ikon notifikasi (android/app/src/main/res/drawable). Dirujuk lewat
/// nama, jadi wajib dilindungi di res/raw/keep.xml agar tidak dipangkas saat build rilis.
const String kNotificationIcon = 'ic_stat_bless';

/// Implementasi nyata di Android: notifikasi terjadwal dengan alarm tepat waktu
/// (`exactAllowWhileIdle`), ditambah beberapa pertanyaan ke sistem lewat
/// MethodChannel sendiri (baterai, merek perangkat).
class AndroidReminderPlatform implements ReminderPlatform {
  AndroidReminderPlatform({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  static const MethodChannel _system = MethodChannel('com.thebless.app/system');
  static const String _package = 'com.thebless.app';

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static const AndroidNotificationDetails _details = AndroidNotificationDetails(
    kReminderChannelId,
    kReminderChannelName,
    channelDescription: 'Notifikasi pengingat untuk acara kalender',
    importance: Importance.high,
    priority: Priority.high,
    category: AndroidNotificationCategory.reminder,
    visibility: NotificationVisibility.public,
  );

  /// Dipanggil sekali per proses (aplikasi maupun isolat latar belakang).
  Future<void> init() async {
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings(kNotificationIcon)),
    );
    await _android?.createNotificationChannel(const AndroidNotificationChannel(
      kReminderChannelId,
      kReminderChannelName,
      description: 'Notifikasi pengingat untuk acara kalender',
      importance: Importance.high,
    ));
  }

  @override
  Future<bool> notificationsEnabled() async => (await _android?.areNotificationsEnabled()) ?? false;

  @override
  Future<bool> canScheduleExact() async => (await _android?.canScheduleExactNotifications()) ?? false;

  @override
  Future<bool> requestNotificationsPermission() async =>
      (await _android?.requestNotificationsPermission()) ?? false;

  @override
  Future<bool> requestExactAlarmPermission() async =>
      (await _android?.requestExactAlarmsPermission()) ?? false;

  @override
  Future<bool> channelEnabled() async {
    final channels = await _android?.getNotificationChannels();
    if (channels == null) return true;
    for (final c in channels) {
      if (c.id == kReminderChannelId) return c.importance != Importance.none;
    }
    return true;
  }

  @override
  Future<bool> ignoringBatteryOptimizations() async {
    try {
      return (await _system.invokeMethod<bool>('isIgnoringBatteryOptimizations')) ?? false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<String> manufacturer() async {
    try {
      return (await _system.invokeMethod<String>('manufacturer')) ?? '';
    } on PlatformException {
      return '';
    }
  }

  @override
  Future<void> openSettings(SystemSettingsPage page) async {
    final AndroidIntent intent;
    switch (page) {
      case SystemSettingsPage.appNotifications:
        intent = const AndroidIntent(
          action: 'android.settings.APP_NOTIFICATION_SETTINGS',
          arguments: {'android.provider.extra.APP_PACKAGE': _package},
        );
      case SystemSettingsPage.exactAlarm:
        intent = const AndroidIntent(
          action: 'android.settings.REQUEST_SCHEDULE_EXACT_ALARM',
          data: 'package:$_package',
        );
      case SystemSettingsPage.batteryOptimization:
        intent = const AndroidIntent(action: 'android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS');
      case SystemSettingsPage.appDetails:
        intent = const AndroidIntent(
          action: 'android.settings.APPLICATION_DETAILS_SETTINGS',
          data: 'package:$_package',
        );
    }
    try {
      await intent.launch();
    } on PlatformException {
      // Sebagian ROM tidak punya halaman ini; jatuh ke detail aplikasi.
      if (page != SystemSettingsPage.appDetails) await openSettings(SystemSettingsPage.appDetails);
    }
  }

  @override
  Future<List<PendingReminder>> pending() async {
    final list = await _plugin.pendingNotificationRequests();
    return [for (final p in list) PendingReminder(p.id, p.payload)];
  }

  @override
  Future<bool> schedule(ReminderRequest r) async {
    final when = tz.TZDateTime.from(r.fireAt, tz.UTC);
    Future<void> go(AndroidScheduleMode mode) => _plugin.zonedSchedule(
          id: r.id,
          title: r.title,
          body: r.body,
          scheduledDate: when,
          payload: r.payload,
          notificationDetails: const NotificationDetails(android: _details),
          androidScheduleMode: mode,
        );
    try {
      await go(AndroidScheduleMode.exactAllowWhileIdle);
      return true;
    } on PlatformException catch (e) {
      if (e.code != 'exact_alarms_not_permitted') rethrow;
      await go(AndroidScheduleMode.inexactAllowWhileIdle);
      return false;
    } on ArgumentError {
      // Waktunya keburu lewat di antara perencanaan dan penjadwalan.
      return true;
    }
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> showNow(ReminderRequest r) => _plugin.show(
        id: r.id,
        title: r.title,
        body: r.body,
        notificationDetails: const NotificationDetails(android: _details),
        payload: r.payload,
      );
}
