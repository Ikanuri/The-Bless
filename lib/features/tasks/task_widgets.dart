import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/database.dart';
import '../../data/task_repository.dart';
import 'task_editor_page.dart';

/// Warna dasar tugas (merah muda, seperti Google Tasks).
const Color kTaskColor = Color(0xFFD6456B);

String fmtMinute(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

Future<void> openTaskEditor(BuildContext context, TaskRepository repo, TaskDraft draft) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TaskEditorPage(repo: repo, draft: draft)));

Future<void> openTask(BuildContext context, TaskRepository repo, Task t) async {
  final draft = await repo.draftOf(t.id);
  if (context.mounted) await openTaskEditor(context, repo, draft);
}

/// Blok tugas di grid berjam. Ikon di kiri mencentang tanpa membuka rincian;
/// tugas selesai memudar dan judulnya dicoret.
class TaskBlock extends StatelessWidget {
  const TaskBlock({super.key, required this.task, required this.repo, required this.rounded});

  final Task task;
  final TaskRepository repo;
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    final done = task.done;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = done ? kTaskColor.withValues(alpha: dark ? 0.28 : 0.32) : kTaskColor;
    final fg = done ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65) : Colors.white;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(rounded ? 8 : 4),
      clipBehavior: Clip.hardEdge,
      child: InkWell(
        onTap: () => openTask(context, repo, task),
        child: Row(
          children: [
            InkWell(
              key: ValueKey('task-check-${task.id}'),
              onTap: () => repo.setDone(task.id, !done),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                child: Icon(done ? Icons.check_circle : Icons.circle_outlined, size: 14, color: fg),
              ),
            ),
            Expanded(
              child: Text(
                task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: fg,
                  decoration: done ? TextDecoration.lineThrough : null,
                  decorationColor: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chip "N tugas" untuk tugas tanpa jam pada satu hari; membuka daftar tugasnya.
class TaskDayChip extends StatelessWidget {
  const TaskDayChip({super.key, required this.tasks, required this.day, required this.repo, required this.rounded});

  final List<Task> tasks;
  final DateTime day;
  final TaskRepository repo;
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    final open = tasks.where((t) => !t.done).length;
    final allDone = open == 0;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = allDone ? kTaskColor.withValues(alpha: dark ? 0.28 : 0.32) : kTaskColor;
    final fg = allDone ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65) : Colors.white;
    final label = allDone ? '${tasks.length} selesai' : '$open tugas';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 1),
      child: Material(
        key: ValueKey('task-chip-${day.day}'),
        color: bg,
        borderRadius: BorderRadius.circular(rounded ? 8 : 4),
        clipBehavior: Clip.hardEdge,
        child: InkWell(
          onTap: () => showTaskDaySheet(context, repo, day),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: Row(
              children: [
                Icon(allDone ? Icons.check_circle : Icons.task_alt, size: 13, color: fg),
                const SizedBox(width: 2),
                Expanded(
                  child: Text(label,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: fg)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lembar bawah berisi tugas tanpa jam pada [day], bisa dicentang langsung.
Future<void> showTaskDaySheet(BuildContext context, TaskRepository repo, DateTime day) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: StreamBuilder<List<Task>>(
        stream: repo.watchRange(day, day.add(const Duration(days: 1))),
        builder: (ctx, snap) {
          final list = (snap.data ?? const <Task>[]).where((t) => t.dueMinute == null).toList();
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.6),
            child: ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(fmtDayLong(day), style: Theme.of(ctx).textTheme.titleMedium),
                ),
                if (list.isEmpty) const ListTile(title: Text('Tidak ada tugas')),
                for (final t in list)
                  CheckboxListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    value: t.done,
                    onChanged: (v) => repo.setDone(t.id, v ?? false),
                    title: Text(t.title,
                        style: TextStyle(decoration: t.done ? TextDecoration.lineThrough : null)),
                    secondary: IconButton(
                      tooltip: 'Ubah',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        openTask(context, repo, t);
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
