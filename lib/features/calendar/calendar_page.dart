import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';

/// Halaman Kalender. Tahap 1: kerangka saja; tampilan bulan/minggu/hari
/// menyusul di tahap 2.
class CalendarPage extends StatelessWidget {
  const CalendarPage({super.key, required this.database});

  final AppDatabase database;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final judul = DateFormat('MMMM yyyy', 'id_ID').format(now);
    final hari = DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(now);
    return Scaffold(
      appBar: AppBar(title: Text(judul)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.calendar_month, size: 56),
            const SizedBox(height: 12),
            Text('Hari ini', style: Theme.of(context).textTheme.labelLarge),
            Text(hari, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
      ),
    );
  }
}
