import 'package:material_ui/material_ui.dart';

import '../../core/date_utils.dart';
import '../../core/format.dart';
import '../../data/database.dart';
import '../../data/task_repository.dart';
import 'task_widgets.dart';

/// Tab Tugas: tugas aktif menurut tenggat, dan bagian "Selesai" yang bisa dilipat.
class TasksPage extends StatefulWidget {
  const TasksPage({super.key, required this.database});

  final AppDatabase database;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  late final TaskRepository repo = TaskRepository(widget.database);
  late final Stream<List<Task>> _tasks = repo.watchAll();
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tugas')),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-tugas', // tiap tab dalam IndexedStack perlu tag sendiri
        tooltip: 'Tugas baru',
        onPressed: () => openTaskEditor(context, repo, TaskDraft()),
        child: const Icon(Icons.add),
      ),
      body: StreamBuilder<List<Task>>(
        stream: _tasks,
        builder: (context, snap) {
          final all = snap.data;
          if (all == null) return const SizedBox.shrink();
          if (all.isEmpty) return const Center(child: Text('Belum ada tugas'));
          final active = all.where((t) => !t.done).toList();
          final done = all.where((t) => t.done).toList()
            ..sort((a, b) => (b.completedAt ?? b.updatedAt).compareTo(a.completedAt ?? a.updatedAt));
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              if (active.isEmpty) const ListTile(title: Text('Semua tugas selesai')),
              for (final t in active) _TaskTile(task: t, repo: repo),
              if (done.isNotEmpty) ...[
                const Divider(),
                ListTile(
                  key: const ValueKey('toggle-selesai'),
                  title: Text('Selesai (${done.length})'),
                  trailing: Icon(_showDone ? Icons.expand_less : Icons.expand_more),
                  onTap: () => setState(() => _showDone = !_showDone),
                ),
                if (_showDone) for (final t in done) _TaskTile(task: t, repo: repo),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, required this.repo});

  final Task task;
  final TaskRepository repo;

  @override
  Widget build(BuildContext context) {
    final date = TaskRepository.dateOf(task);
    final overdue = !task.done && date.isBefore(dateOnly(DateTime.now()));
    final scheme = Theme.of(context).colorScheme;
    final when = fmtDayLong(date) + (task.dueMinute == null ? '' : ', ${fmtMinute(task.dueMinute!)}');
    return ListTile(
      leading: Checkbox(
        key: ValueKey('task-box-${task.id}'),
        value: task.done,
        onChanged: (v) => repo.setDone(task.id, v ?? false),
      ),
      title: Text(
        task.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          decoration: task.done ? TextDecoration.lineThrough : null,
          color: task.done ? scheme.onSurface.withValues(alpha: 0.6) : null,
        ),
      ),
      subtitle: Text(
        overdue ? 'Terlambat · $when' : when,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: overdue ? TextStyle(color: scheme.error) : null,
      ),
      onTap: () => openTask(context, repo, task),
    );
  }
}
