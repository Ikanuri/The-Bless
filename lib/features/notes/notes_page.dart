import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';

/// Halaman Catatan teks polos. Tahap 1: kerangka; isi di tahap 5.
class NotesPage extends StatelessWidget {
  const NotesPage({super.key, required this.database});

  final AppDatabase database;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Catatan')),
      body: const Center(child: Text('Belum ada catatan')),
    );
  }
}
