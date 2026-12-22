import 'package:material_ui/material_ui.dart';

import '../../core/app_settings.dart';
import '../../core/format.dart';
import '../../data/database.dart';
import '../../data/note_repository.dart';
import 'note_editor_page.dart';

/// Halaman Catatan teks polos: daftar, pencarian, dan editor.
class NotesPage extends StatefulWidget {
  const NotesPage({super.key, required this.database});

  final AppDatabase database;

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  late final NoteRepository repo = NoteRepository(widget.database);
  String _query = '';
  Stream<List<Note>>? _notes;
  NoteSort? _sortUsed;

  NoteSort get _sort => NoteSort.byName(SettingsScope.of(context).notesSort);

  /// Aliran dibuat ulang hanya bila pencarian atau urutan berubah.
  Stream<List<Note>> _stream() {
    if (_notes == null || _sortUsed != _sort) {
      _sortUsed = _sort;
      _notes = repo.watchAll(query: _query, sort: _sort);
    }
    return _notes!;
  }

  Future<void> _open(NoteDraft draft) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NoteEditorPage(repo: repo, draft: draft)));

  Future<void> _openExisting(Note n) async => _open(await repo.draftOf(n.id));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Catatan'),
        actions: [
          PopupMenuButton<NoteSort>(
            icon: const Icon(Icons.sort),
            tooltip: 'Urutkan',
            initialValue: _sort,
            onSelected: (v) => SettingsScope.of(context).setNotesSort(v.name),
            itemBuilder: (_) => [for (final v in NoteSort.values) PopupMenuItem(value: v, child: Text(v.label))],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-catatan', // tab Kalender sudah memakai tag bawaan
        tooltip: 'Catatan baru',
        onPressed: () => _open(NoteDraft()),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() {
                _query = v;
                _notes = repo.watchAll(query: v, sort: _sort);
              }),
              decoration: InputDecoration(
                hintText: 'Cari catatan',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(28)),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Note>>(
              stream: _stream(),
              builder: (context, snap) {
                final notes = snap.data;
                if (notes == null) return const SizedBox.shrink();
                if (notes.isEmpty) {
                  return Center(child: Text(_query.trim().isEmpty ? 'Belum ada catatan' : 'Tidak ada yang cocok'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: notes.length,
                  itemBuilder: (context, i) => _NoteTile(note: notes[i], onTap: () => _openExisting(notes[i])),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({required this.note, required this.onTap});

  final Note note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = NoteRepository.dateOf(note);
    final title = note.title.isNotEmpty ? note.title : _firstLine(note.body);
    final preview = note.title.isNotEmpty ? note.body.trim() : _rest(note.body);
    return ListTile(
      onTap: onTap,
      leading: note.pinned ? const Icon(Icons.push_pin, size: 20) : const Icon(Icons.sticky_note_2_outlined, size: 20),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        fmtDayLong(date) + (preview.isNotEmpty ? '\n${preview.replaceAll('\n', ' ')}' : ''),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  static String _firstLine(String s) => s.trim().split('\n').first;
  static String _rest(String s) {
    final lines = s.trim().split('\n');
    return lines.length > 1 ? lines.skip(1).join('\n').trim() : '';
  }
}
