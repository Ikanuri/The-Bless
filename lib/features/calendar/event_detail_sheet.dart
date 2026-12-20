import 'package:material_ui/material_ui.dart';

import '../../core/event_colors.dart';
import '../../core/recurrence.dart';
import '../../core/format.dart';
import '../../data/event_instance.dart';
import '../../data/event_repository.dart';
import 'event_actions.dart';

/// Lembar rincian event: judul, waktu, lokasi, deskripsi, pengingat.
class EventDetailSheet extends StatelessWidget {
  const EventDetailSheet({super.key, required this.repo, required this.instance});

  final EventRepository repo;
  final EventInstance instance;

  @override
  Widget build(BuildContext context) {
    final e = instance.event;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 12),
                  child: CircleAvatar(radius: 7, backgroundColor: colorFromValue(e.colorValue)),
                ),
                Expanded(child: Text(instance.displayTitle, style: text.headlineSmall)),
              ],
            ),
            const SizedBox(height: 12),
            _Line(icon: Icons.schedule, text: describeRange(instance)),
            if (instance.isRecurring)
              FutureBuilder<RecurrenceRule?>(
                future: repo.ruleOf(instance),
                builder: (context, snap) {
                  final rule = snap.data;
                  if (rule == null) return const SizedBox.shrink();
                  return _Line(icon: Icons.repeat, text: describeRule(rule, instance.start));
                },
              ),
            if (e.location.isNotEmpty) _Line(icon: Icons.place_outlined, text: e.location),
            if (e.description.isNotEmpty) _Line(icon: Icons.notes, text: e.description),
            FutureBuilder<List<int>>(
              future: repo.remindersOf(e.id),
              builder: (context, snap) {
                final list = snap.data ?? const <int>[];
                if (list.isEmpty) return const SizedBox.shrink();
                return _Line(
                  icon: Icons.notifications_outlined,
                  text: list.map((m) => reminderLabel(m, allDay: e.allDay)).join('\n'),
                );
              },
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    final deleted = await deleteWithConfirm(context, repo, instance);
                    if (deleted && context.mounted) Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Hapus'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () async {
                    final navigator = Navigator.of(context);
                    final parent = navigator.context;
                    navigator.pop();
                    await editEvent(parent, repo, instance);
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Ubah'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool?> confirmDelete(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Hapus acara?'),
      content: const Text('Acara ini akan dihapus dari kalender.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Hapus')),
      ],
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 16),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
