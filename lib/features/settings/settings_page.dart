import 'package:material_ui/material_ui.dart';

/// Halaman Setelan. Tahap 1: kerangka; ekspor, impor, cadangan, dan cek
/// keandalan pengingat menyusul.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Setelan')),
      body: ListView(
        children: const [
          ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('The Bless'),
            subtitle: Text('Kalender, catatan, dan ekspor Excel. Offline.'),
          ),
        ],
      ),
    );
  }
}
