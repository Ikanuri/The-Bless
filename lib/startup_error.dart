import 'package:material_ui/material_ui.dart';

/// Layar yang tampil bila aplikasi gagal mulai. Lebih baik menunjukkan galatnya
/// daripada layar kosong: pemilik bisa memotretnya dan melaporkannya.
class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({super.key, required this.error, this.stack});

  final Object error;
  final StackTrace? stack;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        appBar: AppBar(title: const Text('The Bless gagal dimulai')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Terjadi galat saat memulai aplikasi. Potret layar ini dan kirimkan untuk diperbaiki. '
                'Data Anda tidak diubah.'),
            const SizedBox(height: 16),
            SelectableText('$error', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            SelectableText('${stack ?? ''}'.split('\n').take(12).join('\n'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
          ],
        ),
      ),
    );
  }
}
