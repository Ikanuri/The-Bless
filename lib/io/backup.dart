import 'dart:convert';

import 'package:drift/drift.dart';

import '../data/database.dart';

/// Format 2 menambahkan tugas; cadangan format 1 tetap bisa dipulihkan.
const int kBackupFormat = 2;

int _ms(DateTime d) => d.toUtc().millisecondsSinceEpoch;
DateTime _dt(Object? v) => DateTime.fromMillisecondsSinceEpoch(v as int, isUtc: true);
DateTime? _dtN(Object? v) => v == null ? null : _dt(v);

/// Cadangan penuh sebagai JSON (event, pengingat, catatan, tugas). Tidak bergantung
/// pada versi skema database, sehingga bisa dipulihkan di versi aplikasi lain.
Future<String> buildBackup(AppDatabase db) async {
  final events = await db.select(db.events).get();
  final reminders = await db.select(db.reminders).get();
  final notes = await db.select(db.notes).get();
  final tasks = await db.select(db.tasks).get();
  return const JsonEncoder.withIndent(' ').convert({
    'app': 'The Bless',
    'format': kBackupFormat,
    'createdAt': _ms(DateTime.now()),
    'events': [
      for (final e in events)
        {
          'id': e.id,
          'uid': e.uid,
          'title': e.title,
          'description': e.description,
          'location': e.location,
          'startUtc': _ms(e.startUtc),
          'endUtc': _ms(e.endUtc),
          'allDay': e.allDay,
          'tzid': e.tzid,
          'colorValue': e.colorValue,
          'rrule': e.rrule,
          'masterId': e.masterId,
          'recurrenceId': e.recurrenceId == null ? null : _ms(e.recurrenceId!),
          'exdates': e.exdates,
          'createdAt': _ms(e.createdAt),
          'updatedAt': _ms(e.updatedAt),
        },
    ],
    'reminders': [
      for (final r in reminders) {'eventId': r.eventId, 'minutesBefore': r.minutesBefore},
    ],
    'notes': [
      for (final n in notes)
        {
          'title': n.title,
          'body': n.body,
          'createdAt': _ms(n.createdAt),
          'updatedAt': _ms(n.updatedAt),
          'noteDate': n.noteDate == null ? null : _ms(n.noteDate!),
          'pinned': n.pinned,
        },
    ],
    'tasks': [
      for (final t in tasks)
        {
          'title': t.title,
          'notes': t.notes,
          'dueDate': _ms(t.dueDate),
          'dueMinute': t.dueMinute,
          'done': t.done,
          'completedAt': t.completedAt == null ? null : _ms(t.completedAt!),
          'createdAt': _ms(t.createdAt),
          'updatedAt': _ms(t.updatedAt),
        },
    ],
  });
}

class RestoreSummary {
  const RestoreSummary(this.events, this.notes);
  final int events;
  final int notes;
}

/// Mengganti SELURUH isi database dengan [text]. Semua dibaca dan diperiksa
/// dulu; bila berkas rusak, database tidak disentuh (FormatException).
Future<RestoreSummary> restoreBackup(AppDatabase db, String text) async {
  final Map<String, dynamic> j;
  try {
    j = jsonDecode(text) as Map<String, dynamic>;
  } catch (_) {
    throw const FormatException('Bukan berkas cadangan The Bless.');
  }
  if (j['app'] != 'The Bless') throw const FormatException('Bukan berkas cadangan The Bless.');
  final format = j['format'];
  if (format is! int || format > kBackupFormat) {
    throw const FormatException('Cadangan dibuat oleh versi aplikasi yang lebih baru.');
  }

  late final List<EventsCompanion> events;
  late final List<RemindersCompanion> reminders;
  late final List<NotesCompanion> notes;
  late final List<TasksCompanion> tasks;
  try {
    final evs = (j['events'] as List).cast<Map<String, dynamic>>();
    // Induk dulu agar kunci asing masih terpenuhi saat baris override disisipkan.
    evs.sort((a, b) => ((a['masterId'] != null) ? 1 : 0).compareTo((b['masterId'] != null) ? 1 : 0));
    events = [
      for (final e in evs)
        EventsCompanion.insert(
          id: Value(e['id'] as int),
          uid: e['uid'] as String,
          title: Value(e['title'] as String),
          description: Value(e['description'] as String),
          location: Value(e['location'] as String),
          startUtc: _dt(e['startUtc']),
          endUtc: _dt(e['endUtc']),
          allDay: Value(e['allDay'] as bool),
          tzid: Value(e['tzid'] as String),
          colorValue: Value(e['colorValue'] as int?),
          rrule: Value(e['rrule'] as String?),
          masterId: Value(e['masterId'] as int?),
          recurrenceId: Value(_dtN(e['recurrenceId'])),
          exdates: Value(e['exdates'] as String),
          createdAt: _dt(e['createdAt']),
          updatedAt: _dt(e['updatedAt']),
        ),
    ];
    reminders = [
      for (final r in (j['reminders'] as List).cast<Map<String, dynamic>>())
        RemindersCompanion.insert(eventId: r['eventId'] as int, minutesBefore: r['minutesBefore'] as int),
    ];
    notes = [
      for (final n in (j['notes'] as List).cast<Map<String, dynamic>>())
        NotesCompanion.insert(
          title: Value(n['title'] as String),
          body: Value(n['body'] as String),
          createdAt: _dt(n['createdAt']),
          updatedAt: _dt(n['updatedAt']),
          noteDate: Value(_dtN(n['noteDate'])),
          pinned: Value(n['pinned'] as bool),
        ),
    ];
    tasks = [
      for (final t in ((j['tasks'] as List?) ?? const []).cast<Map<String, dynamic>>())
        TasksCompanion.insert(
          title: Value(t['title'] as String),
          notes: Value(t['notes'] as String),
          dueDate: _dt(t['dueDate']),
          dueMinute: Value(t['dueMinute'] as int?),
          done: Value(t['done'] as bool),
          completedAt: Value(_dtN(t['completedAt'])),
          createdAt: _dt(t['createdAt']),
          updatedAt: _dt(t['updatedAt']),
        ),
    ];
  } catch (_) {
    throw const FormatException('Isi cadangan rusak atau tidak lengkap.');
  }

  await db.transaction(() async {
    await db.delete(db.reminders).go();
    await db.delete(db.events).go();
    await db.delete(db.notes).go();
    await db.delete(db.tasks).go();
    for (final e in events) {
      await db.into(db.events).insert(e);
    }
    for (final r in reminders) {
      await db.into(db.reminders).insert(r);
    }
    for (final n in notes) {
      await db.into(db.notes).insert(n);
    }
    for (final t in tasks) {
      await db.into(db.tasks).insert(t);
    }
  });
  return RestoreSummary(events.length, notes.length);
}
