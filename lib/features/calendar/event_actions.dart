import 'package:material_ui/material_ui.dart';

import '../../core/date_utils.dart';
import '../../data/event_instance.dart';
import '../../data/event_repository.dart';
import 'event_detail_sheet.dart';
import 'event_editor_page.dart';

/// Waktu mulai bawaan untuk event baru pada [day]: jam penuh berikutnya bila
/// hari ini, selain itu pukul 09:00.
DateTime defaultStart(DateTime day, {DateTime? now}) {
  final n = now ?? DateTime.now();
  if (isSameDay(day, n)) {
    final next = DateTime(n.year, n.month, n.day, n.hour + 1);
    return next.day == n.day ? next : combine(day, 23, 0);
  }
  return combine(day, 9, 0);
}

Future<void> createEvent(
  BuildContext context,
  EventRepository repo, {
  DateTime? day,
  DateTime? start,
}) async {
  final s = start ?? defaultStart(day ?? DateTime.now());
  final draft = EventDraft(
    start: s,
    end: DateTime(s.year, s.month, s.day, s.hour + 1, s.minute),
    reminders: [30],
  );
  await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => EventEditorPage(repo: repo, draft: draft)),
  );
}

Future<void> editEvent(BuildContext context, EventRepository repo, EventInstance instance) async {
  final draft = await repo.draftOfInstance(instance);
  if (!context.mounted) return;
  await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => EventEditorPage(repo: repo, draft: draft, instance: instance)),
  );
}

/// Menanyakan cakupan perubahan untuk acara berulang. Null bila dibatalkan.
Future<RecurrenceScope?> askScope(BuildContext context, {required String title, required String action}) {
  var selected = RecurrenceScope.thisOnly;
  return showDialog<RecurrenceScope>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(title),
        content: RadioGroup<RecurrenceScope>(
          groupValue: selected,
          onChanged: (v) => setState(() => selected = v ?? selected),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioListTile<RecurrenceScope>(value: RecurrenceScope.thisOnly, title: Text('Acara ini')),
              RadioListTile<RecurrenceScope>(
                  value: RecurrenceScope.thisAndFollowing, title: Text('Acara ini dan acara berikutnya')),
              RadioListTile<RecurrenceScope>(value: RecurrenceScope.all, title: Text('Semua acara')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(selected), child: Text(action)),
        ],
      ),
    ),
  );
}

/// Konfirmasi lalu hapus. Acara berulang menanyakan cakupan dulu.
/// Mengembalikan true bila benar-benar dihapus.
Future<bool> deleteWithConfirm(BuildContext context, EventRepository repo, EventInstance instance) async {
  if (instance.isRecurring) {
    final scope = await askScope(context, title: 'Hapus acara berulang', action: 'Hapus');
    if (scope == null) return false;
    await repo.deleteInstance(instance, scope);
    return true;
  }
  final ok = await confirmDelete(context);
  if (ok != true) return false;
  await repo.delete(instance.event.id);
  return true;
}

Future<void> openEvent(BuildContext context, EventRepository repo, EventInstance instance) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => EventDetailSheet(repo: repo, instance: instance),
  );
}
