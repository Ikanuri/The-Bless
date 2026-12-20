import 'package:material_ui/material_ui.dart';

import '../../reminders/reminder_service.dart';
import 'reminder_health_page.dart';

/// Halaman Setelan. Ekspor, impor, dan cadangan menyusul di tahap 6.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final reminders = ReminderScope.maybeOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Setelan')),
      body: ListView(
        children: [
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
        child: Text(text, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}
