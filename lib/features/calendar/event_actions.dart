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
  final draft = await repo.draftOf(instance.event);
  if (!context.mounted) return;
  await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => EventEditorPage(repo: repo, draft: draft)),
  );
}

Future<void> openEvent(BuildContext context, EventRepository repo, EventInstance instance) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => EventDetailSheet(repo: repo, instance: instance),
  );
}
