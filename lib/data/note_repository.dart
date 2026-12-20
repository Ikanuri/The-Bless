import 'package:drift/drift.dart';

import 'database.dart';

/// Catatan teks polos, opsional dikaitkan ke satu tanggal.
class NoteDraft {
  NoteDraft({this.id, this.title = '', this.body = '', this.date, this.pinned = false});

  int? id;
  String title;
  String body;

  /// Hanya tanggal (tanpa jam); null bila tidak dikaitkan.
  DateTime? date;
  bool pinned;

  bool get isBlank => title.trim().isEmpty && body.trim().isEmpty;
}

class NoteRepository {
  NoteRepository(this.db);
  final AppDatabase db;

  static DateTime? _toStored(DateTime? d) => d == null ? null : DateTime.utc(d.year, d.month, d.day);

  /// Drift mengembalikan waktu lokal; ambil komponen tanggal dari UTC.
  static DateTime? fromStored(DateTime? d) {
    if (d == null) return null;
    final u = d.toUtc();
    return DateTime(u.year, u.month, u.day);
  }

  static String _escape(String q) =>
      q.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');

  /// Semua catatan: tersemat dulu, lalu yang terbaru diubah. [query] mencari di
  /// judul dan isi tanpa membedakan huruf besar/kecil.
  Stream<List<Note>> watchAll({String query = ''}) {
    final q = query.trim();
    final sel = db.select(db.notes);
    if (q.isNotEmpty) {
      final pattern = '%${_escape(q.toLowerCase())}%';
      sel.where((n) =>
          n.title.lower().like(pattern, escapeChar: r'\') | n.body.lower().like(pattern, escapeChar: r'\'));
    }
    sel.orderBy([
      (n) => OrderingTerm.desc(n.pinned),
      (n) => OrderingTerm.desc(n.updatedAt),
      (n) => OrderingTerm.desc(n.id),
    ]);
    return sel.watch();
  }

  /// Catatan yang dikaitkan ke [day].
  Future<List<Note>> forDay(DateTime day) {
    final d = _toStored(day)!;
    return (db.select(db.notes)
          ..where((n) => n.noteDate.equals(d))
          ..orderBy([(n) => OrderingTerm.desc(n.updatedAt)]))
        .get();
  }

  Future<NoteDraft> draftOf(int id) async {
    final n = await (db.select(db.notes)..where((t) => t.id.equals(id))).getSingle();
    return NoteDraft(id: n.id, title: n.title, body: n.body, date: fromStored(n.noteDate), pinned: n.pinned);
  }

  /// Menyimpan; mengembalikan id. Catatan kosong tidak disimpan (null), dan bila
  /// catatan lama dikosongkan, ia dihapus.
  Future<int?> save(NoteDraft d, {DateTime? now}) async {
    final t = now ?? DateTime.now();
    if (d.isBlank) {
      if (d.id != null) await delete(d.id!);
      return null;
    }
    if (d.id == null) {
      return db.into(db.notes).insert(NotesCompanion.insert(
            title: Value(d.title.trim()),
            body: Value(d.body),
            createdAt: t,
            updatedAt: t,
            noteDate: Value(_toStored(d.date)),
            pinned: Value(d.pinned),
          ));
    }
    await (db.update(db.notes)..where((n) => n.id.equals(d.id!))).write(NotesCompanion(
      title: Value(d.title.trim()),
      body: Value(d.body),
      updatedAt: Value(t),
      noteDate: Value(_toStored(d.date)),
      pinned: Value(d.pinned),
    ));
    return d.id;
  }

  Future<void> delete(int id) => (db.delete(db.notes)..where((n) => n.id.equals(id))).go();
}
