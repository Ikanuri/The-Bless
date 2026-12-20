/// Halaman pengaturan sistem yang bisa dibuka dari layar Cek Keandalan.
enum SystemSettingsPage { appNotifications, exactAlarm, batteryOptimization, appDetails }

/// Pengingat yang sudah terjadwal di sistem.
class PendingReminder {
  const PendingReminder(this.id, this.payload);
  final int id;
  final String? payload;
}

/// Satu notifikasi yang akan dijadwalkan. [fireAt] adalah instan absolut.
class ReminderRequest {
  const ReminderRequest({
    required this.id,
    required this.fireAt,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final DateTime fireAt;
  final String title;
  final String body;

  /// Tanda isi (waktu + teks) untuk mendeteksi perubahan tanpa menjadwalkan ulang.
  final String payload;
}

/// Batas antara logika pengingat dan sistem Android. Implementasi nyata ada di
/// `AndroidReminderPlatform`; tes memakai tiruan.
abstract class ReminderPlatform {
  Future<bool> notificationsEnabled();
  Future<bool> canScheduleExact();
  Future<bool> requestNotificationsPermission();
  Future<bool> requestExactAlarmPermission();
  Future<bool> channelEnabled();
  Future<bool> ignoringBatteryOptimizations();
  Future<String> manufacturer();
  Future<void> openSettings(SystemSettingsPage page);

  Future<List<PendingReminder>> pending();

  /// Menjadwalkan [r]. True bila tepat waktu; false bila terpaksa jatuh ke
  /// penjadwalan tidak tepat karena izin alarm tepat waktu belum ada.
  Future<bool> schedule(ReminderRequest r);
  Future<void> cancel(int id);
  Future<void> showNow(ReminderRequest r);
}
