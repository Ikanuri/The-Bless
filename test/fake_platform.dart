import 'package:the_bless/reminders/reminder_platform.dart';

/// Platform tiruan: mencatat apa yang dijadwalkan, tanpa menyentuh Android.
class FakePlatform implements ReminderPlatform {
  final Map<int, ReminderRequest> scheduled = {};
  final List<String> calls = [];
  bool exactAllowed = true;
  bool notifications = true;
  bool battery = true;
  String maker = 'test';
  final List<SystemSettingsPage> opened = [];

  @override
  Future<List<PendingReminder>> pending() async =>
      [for (final r in scheduled.values) PendingReminder(r.id, r.payload)];

  @override
  Future<bool> schedule(ReminderRequest r) async {
    calls.add('schedule ${r.id}');
    scheduled[r.id] = r;
    return exactAllowed;
  }

  @override
  Future<void> cancel(int id) async {
    calls.add('cancel $id');
    scheduled.remove(id);
  }

  @override
  Future<void> showNow(ReminderRequest r) async => calls.add('show ${r.id}');
  @override
  Future<bool> notificationsEnabled() async => notifications;
  @override
  Future<bool> canScheduleExact() async => exactAllowed;
  @override
  Future<bool> requestNotificationsPermission() async => true;
  @override
  Future<bool> requestExactAlarmPermission() async => exactAllowed;
  @override
  Future<bool> channelEnabled() async => true;
  @override
  Future<bool> ignoringBatteryOptimizations() async => battery;
  @override
  Future<String> manufacturer() async => maker;
  @override
  Future<void> openSettings(SystemSettingsPage page) async => opened.add(page);
}

