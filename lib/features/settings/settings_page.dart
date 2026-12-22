import 'package:material_ui/material_ui.dart';

import '../../core/app_settings.dart';
import '../../data/database.dart';
import '../../io/data_service.dart';
import '../../io/file_gateway.dart';
import '../../reminders/reminder_service.dart';
import 'reminder_health_page.dart';

/// Halaman Setelan: pengingat, ekspor/impor, dan cadangan.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.database, this.files = const SystemFileGateway()});

  final AppDatabase database;
  final FileGateway files;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final DataService data = DataService(db: widget.database, files: widget.files);
  bool _busy = false;

  Future<void> _run(Future<DataResult> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    DataResult r;
    try {
      r = await job();
    } catch (e) {
      r = DataResult.error('Gagal: $e');
    }
    if (mounted) setState(() => _busy = false);
    if (!mounted || r.cancelled) return;
    if (r.details.isEmpty && !r.isError) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(r.message)));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(r.isError ? Icons.error_outline : Icons.info_outline),
        title: Text(r.isError ? 'Tidak berhasil' : 'Selesai'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r.message),
              if (r.details.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Perlu diketahui:', style: Theme.of(ctx).textTheme.labelLarge),
                for (final d in r.details.take(15)) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $d')),
                if (r.details.length > 15) Text('… dan ${r.details.length - 15} lainnya'),
              ],
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
      ),
    );
  }

  Future<void> _exportXlsx() async {
    final now = DateTime.now();
    final choice = await showDialog<DateTimeRange>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Rentang tanggal ekspor'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(DateTimeRange(start: DateTime(now.year), end: DateTime(now.year + 1))),
            child: Text('Tahun ini (${now.year})'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(DateTimeRange(start: DateTime(now.year, now.month), end: DateTime(now.year + 1, now.month))),
            child: const Text('12 bulan dari bulan ini'),
          ),
          SimpleDialogOption(
            onPressed: () async {
              final r = await showDateRangePicker(
                context: ctx,
                firstDate: DateTime(1970),
                lastDate: DateTime(2100),
                locale: const Locale('id', 'ID'),
                helpText: 'Pilih rentang (maksimal ${DataService.maxExportYears} tahun)',
              );
              if (r != null && ctx.mounted) {
                Navigator.of(ctx).pop(DateTimeRange(start: r.start, end: r.end.add(const Duration(days: 1))));
              }
            },
            child: const Text('Pilih sendiri…'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    await _run(() => data.exportXlsx(choice.start, choice.end));
  }

  Future<void> _restore() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pulihkan dari cadangan?'),
        content: const Text(
            'SEMUA acara, pengingat, dan catatan yang ada sekarang akan diganti dengan isi cadangan. '
            'Tindakan ini tidak bisa dibatalkan. Cadangkan dulu bila ragu.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Pilih berkas…')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(data.restore);
  }

  @override
  Widget build(BuildContext context) {
    final reminders = ReminderScope.maybeOf(context);
    final reminderError = ReminderScope.errorOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Setelan')),
      body: ListView(
        children: [
          if (_busy) const LinearProgressIndicator(),
          const _Header('Tampilan'),
          const _AppearanceTiles(),
          const Divider(),
          if (reminders != null) ...[
            const _Header('Pengingat'),
            ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('Cek Keandalan Pengingat'),
              subtitle: const Text('Izin, alarm tepat waktu, baterai, dan uji notifikasi'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ReminderHealthPage(service: reminders)),
              ),
            ),
            const Divider(),
          ],
          if (reminders == null && reminderError != null) ...[
            const _Header('Pengingat'),
            ListTile(
              leading: Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
              title: const Text('Pengingat tidak aktif'),
              subtitle: Text('Gagal dimulai: $reminderError'),
              isThreeLine: true,
            ),
            const Divider(),
          ],
          const _Header('Ekspor dan impor'),
          ListTile(
            leading: const Icon(Icons.table_chart_outlined),
            title: const Text('Ekspor ke Excel (.xlsx)'),
            subtitle: const Text('Lembar "Event" dan "Catatan"'),
            enabled: !_busy,
            onTap: _exportXlsx,
          ),
          ListTile(
            leading: const Icon(Icons.file_upload_outlined),
            title: const Text('Ekspor kalender (.ics)'),
            subtitle: const Text('Untuk dibuka di Google Calendar dan aplikasi lain'),
            enabled: !_busy,
            onTap: () => _run(data.exportIcs),
          ),
          ListTile(
            leading: const Icon(Icons.file_download_outlined),
            title: const Text('Impor kalender (.ics)'),
            subtitle: const Text('Dari Google Calendar atau aplikasi lain; impor ulang tidak menggandakan'),
            enabled: !_busy,
            onTap: () => _run(data.importIcsFile),
          ),
          const Divider(),
          const _Header('Cadangan'),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Buat cadangan'),
            subtitle: const Text('Semua acara, pengingat, dan catatan dalam satu berkas'),
            enabled: !_busy,
            onTap: () => _run(data.backup),
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Pulihkan dari cadangan'),
            subtitle: const Text('Mengganti semua data yang ada'),
            enabled: !_busy,
            onTap: _restore,
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('The Bless'),
            subtitle: Text('Kalender, catatan, dan ekspor Excel. Offline.'),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(text,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}

class _AppearanceTiles extends StatelessWidget {
  const _AppearanceTiles();

  @override
  Widget build(BuildContext context) {
    final s = SettingsScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ListTile(leading: Icon(Icons.brightness_6_outlined), title: Text('Tema')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('Sistem')),
              ButtonSegment(value: ThemeMode.light, label: Text('Terang')),
              ButtonSegment(value: ThemeMode.dark, label: Text('Gelap')),
            ],
            selected: {s.themeMode},
            onSelectionChanged: (v) => s.setThemeMode(v.first),
          ),
        ),
        const ListTile(leading: Icon(Icons.view_week_outlined), title: Text('Minggu dimulai hari')),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: DateTime.monday, label: Text('Senin')),
              ButtonSegment(value: DateTime.sunday, label: Text('Minggu')),
              ButtonSegment(value: DateTime.saturday, label: Text('Sabtu')),
            ],
            selected: {s.firstWeekday},
            onSelectionChanged: (v) => s.setFirstWeekday(v.first),
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.numbers),
          title: const Text('Tampilkan nomor minggu'),
          subtitle: const Text('Lencana di pojok kiri atas tampilan berjam'),
          value: s.showWeekNumbers,
          onChanged: s.setShowWeekNumbers,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.task_alt),
          title: const Text('Tampilkan tugas di kalender'),
          subtitle: const Text('Blok merah muda pada tampilan berjam'),
          value: s.showTasks,
          onChanged: s.setShowTasks,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.grid_view_rounded),
          title: const Text('Petak membulat'),
          subtitle: const Text('Petak per jam, bukan garis, pada tampilan berjam'),
          value: s.roundedGrid,
          onChanged: s.setRoundedGrid,
        ),
      ],
    );
  }
}
