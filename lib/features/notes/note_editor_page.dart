import 'package:material_ui/material_ui.dart';

import '../../core/date_utils.dart';
import '../../core/format.dart';
import '../../data/note_repository.dart';

/// Editor catatan teks polos. Tersimpan otomatis saat keluar dari halaman;
/// catatan kosong tidak disimpan.
class NoteEditorPage extends StatefulWidget {
  const NoteEditorPage({super.key, required this.repo, required this.draft});

  final NoteRepository repo;
  final NoteDraft draft;

  @override
  State<NoteEditorPage> createState() => _NoteEditorPageState();
}

class _NoteEditorPageState extends State<NoteEditorPage> {
  late final NoteDraft d = widget.draft;
  late final TextEditingController _title = TextEditingController(text: d.title);
  late final TextEditingController _body = TextEditingController(text: d.body);
  bool _closing = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _saveAndClose() async {
    if (_closing) return;
    _closing = true;
    d
      ..title = _title.text
      ..body = _body.text;
    await widget.repo.save(d);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickDate() async {
    final initial = d.date ?? dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1970),
      lastDate: DateTime(2100),
      locale: const Locale('id', 'ID'),
    );
    if (picked != null) setState(() => d.date = dateOnly(picked));
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus catatan?'),
        content: const Text('Catatan ini akan dihapus permanen.'),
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
            IconButton(
              tooltip: d.pinned ? 'Lepas semat' : 'Sematkan',
              icon: Icon(d.pinned ? Icons.push_pin : Icons.push_pin_outlined),
              onPressed: () => setState(() => d.pinned = !d.pinned),
            ),
            if (d.id != null)
              IconButton(tooltip: 'Hapus', icon: const Icon(Icons.delete_outline), onPressed: _delete),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              style: Theme.of(context).textTheme.headlineSmall,
              decoration: const InputDecoration(hintText: 'Judul', border: InputBorder.none),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: d.date == null
                  ? ActionChip(
                      avatar: const Icon(Icons.event, size: 18),
                      label: const Text('Kaitkan ke tanggal'),
                      onPressed: _pickDate,
                    )
                  : InputChip(
                      avatar: const Icon(Icons.event, size: 18),
                      label: Text(fmtDayLong(d.date!)),
                      onPressed: _pickDate,
                      onDeleted: () => setState(() => d.date = null),
                      deleteButtonTooltipMessage: 'Lepas tanggal',
                    ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _body,
              autofocus: d.id == null,
              minLines: 12,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Tulis catatan…', border: InputBorder.none),
            ),
          ],
        ),
      ),
    );
  }
}
