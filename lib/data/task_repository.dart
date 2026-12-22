import 'package:drift/drift.dart';

import '../core/date_utils.dart';
import 'database.dart';

/// Isian formulir tugas.
class TaskDraft {
  TaskDraft({this.id, this.title = '', this.notes = '', DateTime? date, this.minute, this.done = false})
      : date = dateOnly(date ?? DateTime.now());

  int? id;
  String title;
  String notes;

  /// Tanggal tenggat (tanpa jam); selalu terisi.
  DateTime date;

  /// Menit sejak tengah malam; null = tanpa jam.
  int? minute;
  bool done;

  bool get isBlank => title.trim().isEmpty;
}

class TaskRepository {
  TaskRepository(this.db);
  final AppDatabase db;

  static DateTime _toStored(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  /// Drift mengembalikan waktu lokal; ambil komponen tanggal dari UTC.
  static DateTime dateOf(Task t) {
    final u = t.dueDate.toUtc();
    return DateTime(u.year, u.month, u.day);
  }

  /// Tugas dengan tenggat pada [from] (termasuk) sampai [to] (tidak termasuk).
  Stream<List<Task>> watchRange(DateTime from, DateTime to) {
    final a = _toStored(from), b = _toStored(to);
    return (db.select(db.tasks)
          ..where((t) => t.dueDate.isBiggerOrEqualValue(a) & t.dueDate.isSmallerThanValue(b))
          ..orderBy([(t) => OrderingTerm.asc(t.dueMinute), (t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  /// Semua tugas: urutan tenggat, lalu jam (tanpa jam di depan), lalu id.
  Stream<List<Task>> watchAll() => (db.select(db.tasks)
        ..orderBy([
          (t) => OrderingTerm.asc(t.dueDate),
          (t) => OrderingTerm.asc(t.dueMinute),
          (t) => OrderingTerm.asc(t.id),
        ]))
      .watch();

  Future<TaskDraft> draftOf(int id) async {
    final t = await (db.select(db.tasks)..where((r) => r.id.equals(id))).getSingle();
    return TaskDraft(id: t.id, title: t.title, notes: t.notes, date: dateOf(t), minute: t.dueMinute, done: t.done);
  }

  /// Menyimpan; mengembalikan id. Judul kosong tidak disimpan (null); tugas lama
  /// yang dikosongkan dihapus.
  Future<int?> save(TaskDraft d, {DateTime? now}) async {
    final t = now ?? DateTime.now();
    if (d.isBlank) {
      if (d.id != null) await delete(d.id!);
      return null;
    }
    final minute = d.minute?.clamp(0, 1439);
    if (d.id == null) {
      return db.into(db.tasks).insert(TasksCompanion.insert(
            title: Value(d.title.trim()),
            notes: Value(d.notes),
            dueDate: _toStored(d.date),
            dueMinute: Value(minute),
            done: Value(d.done),
            completedAt: Value(d.done ? t : null),
            createdAt: t,
            updatedAt: t,
          ));
    }
    final old = await (db.select(db.tasks)..where((r) => r.id.equals(d.id!))).getSingle();
    await (db.update(db.tasks)..where((r) => r.id.equals(d.id!))).write(TasksCompanion(
      title: Value(d.title.trim()),
      notes: Value(d.notes),
      dueDate: Value(_toStored(d.date)),
      dueMinute: Value(minute),
      done: Value(d.done),
      completedAt: Value(d.done ? (old.completedAt ?? t) : null),
      updatedAt: Value(t),
    ));
    return d.id;
  }

  /// Centang atau batal centang satu tugas.
  Future<void> setDone(int id, bool done, {DateTime? now}) {
    final t = now ?? DateTime.now();
    return (db.update(db.tasks)..where((r) => r.id.equals(id))).write(TasksCompanion(
      done: Value(done),
      completedAt: Value(done ? t : null),
      updatedAt: Value(t),
    ));
  }

  Future<void> delete(int id) => (db.delete(db.tasks)..where((r) => r.id.equals(id))).go();
}
