import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/task_repository.dart';
import 'task_widgets.dart';

/// Editor tugas. Tersimpan otomatis saat keluar; tugas tanpa judul tidak disimpan.
class TaskEditorPage extends StatefulWidget {
  const TaskEditorPage({super.key, required this.repo, required this.draft});

  final TaskRepository repo;
  final TaskDraft draft;

  @override
  State<TaskEditorPage> createState() => _TaskEditorPageState();
}

class _TaskEditorPageState extends State<TaskEditorPage> {
  late final TaskDraft d = widget.draft;
  late final TextEditingController _title = TextEditingController(text: d.title);
  late final TextEditingController _notes = TextEditingController(text: d.notes);
  bool _closing = false;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _saveAndClose() async {
    if (_closing) return;
    _closing = true;
    d
      ..title = _title.text
      ..notes = _notes.text;
    await widget.repo.save(d);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: d.date,
      firstDate: DateTime(1970),
      lastDate: DateTime(2100),
      locale: const Locale('id', 'ID'),
    );
    if (picked != null) setState(() => d.date = DateTime(picked.year, picked.month, picked.day));
  }

  Future<void> _pickTime() async {
    final m = d.minute ?? 9 * 60;
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60));
    if (picked != null) setState(() => d.minute = picked.hour * 60 + picked.minute);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus tugas?'),
        content: const Text('Tugas ini akan dihapus permanen.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Hapus')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _closing = true;
    if (d.id != null) await widget.repo.delete(d.id!);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _saveAndClose();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _saveAndClose),
          actions: [
            if (d.id != null)
              IconButton(tooltip: 'Hapus', icon: const Icon(Icons.delete_outline), onPressed: _delete),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            TextField(
              controller: _title,
              autofocus: d.id == null,
              textCapitalization: TextCapitalization.sentences,
              style: Theme.of(context).textTheme.headlineSmall,
              decoration: const InputDecoration(hintText: 'Judul tugas', border: InputBorder.none),
            ),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  key: const ValueKey('task-date'),
                  avatar: const Icon(Icons.event, size: 18),
                  label: Text(fmtDayLong(d.date)),
                  onPressed: _pickDate,
                ),
                if (d.minute == null)
                  ActionChip(
                    key: const ValueKey('task-time'),
                    avatar: const Icon(Icons.schedule, size: 18),
                    label: const Text('Tambah jam'),
                    onPressed: _pickTime,
                  )
                else
                  InputChip(
                    key: const ValueKey('task-time'),
                    avatar: const Icon(Icons.schedule, size: 18),
                    label: Text(fmtMinute(d.minute!)),
                    onPressed: _pickTime,
                    onDeleted: () => setState(() => d.minute = null),
                    deleteButtonTooltipMessage: 'Hapus jam',
                  ),
              ],
            ),
            if (d.id != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Selesai'),
                value: d.done,
                onChanged: (v) => setState(() => d.done = v),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _notes,
              minLines: 4,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Catatan tugas…', border: InputBorder.none),
            ),
          ],
        ),
      ),
    );
  }
}
