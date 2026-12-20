import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../reminders/reminder_planner.dart';
import '../../reminders/reminder_platform.dart';
import '../../reminders/reminder_service.dart';

/// Panduan pengaturan baterai per merek. Nama menu bisa berbeda antar versi.
String vendorGuide(String manufacturer) {
  final m = manufacturer.toLowerCase();
  if (RegExp(r'xiaomi|redmi|poco').hasMatch(m)) {
    return 'Xiaomi/Redmi/POCO: buka Info aplikasi → Hemat daya → pilih "Tanpa batasan", '
        'lalu aktifkan "Mulai otomatis". Kunci aplikasi di layar Recent bila perlu.';
  }
  if (RegExp(r'oppo|realme|oneplus').hasMatch(m)) {
    return 'OPPO/realme/OnePlus: buka Info aplikasi → Penggunaan baterai → izinkan aktivitas latar belakang '
        'dan "Mulai otomatis". Matikan optimasi baterai untuk The Bless.';
  }
  if (RegExp(r'vivo|iqoo').hasMatch(m)) {
    return 'vivo/iQOO: buka Setelan → Baterai → Konsumsi daya latar belakang → The Bless → "Izinkan". '
        'Aktifkan juga "Mulai otomatis".';
  }
  if (m.contains('samsung')) {
    return 'Samsung: buka Setelan → Baterai → Batas penggunaan di latar belakang, dan pastikan '
        'The Bless tidak ada di daftar "Aplikasi tidur".';
  }
  if (RegExp(r'huawei|honor').hasMatch(m)) {
    return 'Huawei/Honor: buka Info aplikasi → Baterai → Peluncuran aplikasi → matikan "Kelola otomatis", '
        'lalu aktifkan Peluncuran otomatis, Peluncuran sekunder, dan Berjalan di latar belakang.';
  }
  return 'Pastikan penggunaan baterai The Bless diatur "Tanpa batasan" dan aplikasi tidak '
      'dimatikan otomatis saat tidak dipakai.';
}

/// Layar "Cek Keandalan Pengingat": menunjukkan apa yang membuat notifikasi
/// bisa gagal dan memberi tombol untuk memperbaikinya serta mengujinya.
class ReminderHealthPage extends StatefulWidget {
  const ReminderHealthPage({super.key, required this.service});

  final ReminderService service;

  @override
  State<ReminderHealthPage> createState() => _ReminderHealthPageState();
}

class _ReminderHealthPageState extends State<ReminderHealthPage> with WidgetsBindingObserver {
  ReminderHealth? _health;
  bool _busy = false;

  ReminderService get s => widget.service;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Kembali dari halaman setelan sistem: periksa ulang.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final h = await s.health();
    if (mounted) setState(() => _health = h);
  }

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _refresh();
  }

  void _toast(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _testNow() => _run(() async {
        await s.ensurePermissions();
        await s.platform.showNow(ReminderRequest(
          id: kTestNowId,
          fireAt: DateTime.now(),
          title: 'Uji notifikasi The Bless',
          body: 'Jika ini muncul, notifikasi dasar berfungsi.',
          payload: 'uji',
        ));
      });

  Future<void> _testAlarm() => _run(() async {
        await s.ensurePermissions();
        final at = DateTime.now().add(const Duration(minutes: 1));
        final exact = await s.platform.schedule(ReminderRequest(
          id: kTestAlarmId,
          fireAt: at,
          title: 'Uji alarm The Bless',
          body: 'Dijadwalkan 1 menit lalu. Tepat waktu = alarm andal.',
          payload: 'uji-alarm',
        ));
        _toast(exact
            ? 'Terjadwal. Kunci layar dan tunggu sekitar 1 menit.'
            : 'Terjadwal, tetapi TIDAK tepat waktu: izin alarm belum diberikan.');
      });

  @override
  Widget build(BuildContext context) {
    final h = _health;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Cek Keandalan Pengingat')),
      body: h == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                children: [
                  _Banner(ready: h.ready),
                  _StatusTile(
                    ok: h.notifications,
                    title: 'Izin notifikasi',
                    okText: 'Aktif',
                    badText: 'Mati. Pengingat tidak akan tampil.',
                    onFix: () => s.platform.openSettings(SystemSettingsPage.appNotifications),
                  ),
                  _StatusTile(
                    ok: h.channel,
                    title: 'Saluran "Pengingat acara"',
                    okText: 'Aktif',
                    badText: 'Dimatikan di setelan sistem.',
                    onFix: () => s.platform.openSettings(SystemSettingsPage.appNotifications),
                  ),
                  _StatusTile(
                    ok: h.exactAlarm,
                    title: 'Alarm tepat waktu',
                    okText: 'Diizinkan',
                    badText: 'Belum diizinkan. Pengingat bisa meleset beberapa menit.',
                    onFix: () => s.platform.openSettings(SystemSettingsPage.exactAlarm),
                  ),
                  _StatusTile(
                    ok: h.batteryUnrestricted,
                    title: 'Penghematan baterai',
                    okText: 'Tanpa batasan',
                    badText: 'Dibatasi. Disarankan dimatikan agar pengingat tetap andal.',
                    warnOnly: true,
                    onFix: () => s.platform.openSettings(SystemSettingsPage.batteryOptimization),
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.schedule),
                    title: Text('${h.pendingCount} pengingat terjadwal'),
                    subtitle: Text([
                      h.nextFire == null
                          ? 'Tidak ada pengingat mendatang'
                          : 'Berikutnya: ${fmtDayLong(h.nextFire!.toLocal())} ${fmtTime(h.nextFire!.toLocal())}',
                      h.lastSync == null
                          ? 'Belum pernah disinkronkan'
                          : 'Sinkron terakhir: ${fmtDayShort(h.lastSync!)} ${fmtTime(h.lastSync!)}',
                    ].join('\n')),
                    isThreeLine: true,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _busy ? null : () => _run(() async {
                                final r = await s.syncNow();
                                _toast('Sinkron: ${r.scheduled} baru, ${r.cancelled} dibatalkan, ${r.kept} tetap.');
                              }),
                          icon: const Icon(Icons.sync),
                          label: const Text('Sinkronkan sekarang'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _testNow,
                          icon: const Icon(Icons.notifications_active_outlined),
                          label: const Text('Kirim notifikasi uji'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _testAlarm,
                          icon: const Icon(Icons.alarm),
                          label: const Text('Uji alarm 1 menit lagi'),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Card(
                      color: scheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Khusus perangkat ini', style: Theme.of(context).textTheme.titleSmall),
                            const SizedBox(height: 8),
                            Text(vendorGuide(h.manufacturer)),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () => s.platform.openSettings(SystemSettingsPage.appDetails),
                              child: const Text('Buka info aplikasi'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.ready});
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ready ? scheme.primaryContainer : scheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(ready ? Icons.check_circle : Icons.error_outline),
          const SizedBox(width: 12),
          Expanded(
            child: Text(ready
                ? 'Pengingat siap. Lakukan uji alarm untuk memastikan di perangkat ini.'
                : 'Ada yang perlu diperbaiki agar pengingat berbunyi tepat waktu.'),
          ),
        ],
      ),
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({
    required this.ok,
    required this.title,
    required this.okText,
    required this.badText,
    required this.onFix,
    this.warnOnly = false,
  });

  final bool ok;
  final String title;
  final String okText;
  final String badText;
  final bool warnOnly;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(
        ok ? Icons.check_circle : (warnOnly ? Icons.warning_amber : Icons.cancel),
        color: ok ? Colors.green : (warnOnly ? Colors.orange : scheme.error),
      ),
      title: Text(title),
      subtitle: Text(ok ? okText : badText),
      trailing: ok ? null : TextButton(onPressed: onFix, child: const Text('Perbaiki')),
    );
  }
}
