import 'dart:convert';
import 'dart:typed_data';

import '../core/recurrence.dart';
import '../data/database.dart';
import '../data/event_repository.dart';
import 'backup.dart';
import 'file_gateway.dart';
import 'ics_import.dart';
import 'ics_reader.dart';
import 'ics_writer.dart';
import 'xlsx_export.dart';

/// Hasil operasi untuk ditampilkan: [cancelled] bila pengguna membatalkan pemilih berkas.
class DataResult {
  const DataResult.ok(this.message, {this.details = const []})
      : cancelled = false,
        isError = false;
  const DataResult.cancelled()
      : message = '',
        details = const [],
        cancelled = true,
        isError = false;
  const DataResult.error(this.message)
      : details = const [],
        cancelled = false,
        isError = true;

  final String message;
  final List<String> details;
  final bool cancelled;
  final bool isError;
}

/// Ekspor/impor/cadangan. Memisahkan logika dari tampilan agar bisa diuji.
class DataService {
  DataService({required this.db, required this.files, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final FileGateway files;
  final DateTime Function() _clock;

  /// Batas rentang ekspor Excel agar seri tanpa akhir tidak dijabarkan tanpa batas.
  static const int maxExportYears = 5;

  String _stamp() {
    final n = _clock();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}${two(n.month)}${two(n.day)}';
  }

  Future<DataResult> exportXlsx(DateTime from, DateTime to) async {
    final end = DateTime(from.year + maxExportYears, from.month, from.day);
    final hi = to.isAfter(end) ? end : to;
    final repo = EventRepository(db);
    final instances = await repo.watchRange(from, hi).first;
    final ids = {for (final i in instances) i.event.id};
    final reminders = await repo.remindersForEvents(ids);
    final rules = <int, RecurrenceRule?>{};
    for (final i in instances) {
      final sid = i.seriesId;
      if (sid == null || rules.containsKey(sid)) continue;
      rules[sid] = await repo.ruleOf(i);
    }
    final notes = await (db.select(db.notes)).get();
    final tasks = await (db.select(db.tasks)).get();
    final bytes = Uint8List.fromList(buildXlsx(instances: instances, reminders: reminders, rules: rules, notes: notes, tasks: tasks));
    final ok = await files.save(
      fileName: 'the-bless-${_stamp()}.xlsx',
      bytes: bytes,
      mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    if (!ok) return const DataResult.cancelled();
    return DataResult.ok('${instances.length} acara dan ${notes.length} catatan diekspor ke Excel.');
  }

  Future<DataResult> exportIcs() async {
    final events = await db.select(db.events).get();
    final reminders = await EventRepository(db).remindersForEvents({for (final e in events) e.id});
    final text = writeIcs(events, reminders);
    final ok = await files.save(
      fileName: 'the-bless-${_stamp()}.ics',
      bytes: Uint8List.fromList(utf8.encode(text)),
      mimeType: 'text/calendar',
    );
    if (!ok) return const DataResult.cancelled();
    final n = events.where((e) => e.masterId == null).length;
    return DataResult.ok('$n acara diekspor ke .ics.');
  }

  Future<DataResult> importIcsFile() async {
    final f = await files.pick();
    if (f == null) return const DataResult.cancelled();
    final text = utf8.decode(f.bytes, allowMalformed: true);
    if (!text.contains('BEGIN:VCALENDAR')) {
      return const DataResult.error('Berkas ini bukan kalender .ics.');
    }
    final parsed = parseIcs(text);
    if (parsed.events.isEmpty) {
      return DataResult.error(
          parsed.skipped > 0 ? 'Tidak ada acara yang bisa diimpor (${parsed.skipped} dilewati).' : 'Tidak ada acara di berkas ini.');
    }
    final r = await importParsed(db, parsed);
    final parts = <String>[
      if (r.added > 0) '${r.added} acara baru',
      if (r.updated > 0) '${r.updated} acara diperbarui',
      if (r.skipped > 0) '${r.skipped} dilewati (dibatalkan/rusak)',
    ];
    return DataResult.ok('Impor selesai: ${parts.join(', ')}.', details: r.warnings);
  }

  Future<DataResult> backup() async {
    final text = await buildBackup(db);
    final ok = await files.save(
      fileName: 'the-bless-cadangan-${_stamp()}.json',
      bytes: Uint8List.fromList(utf8.encode(text)),
      mimeType: 'application/json',
    );
    if (!ok) return const DataResult.cancelled();
    return const DataResult.ok('Cadangan tersimpan.');
  }

  Future<DataResult> restore() async {
    final f = await files.pick();
    if (f == null) return const DataResult.cancelled();
    try {
      final s = await restoreBackup(db, utf8.decode(f.bytes, allowMalformed: true));
      return DataResult.ok('Dipulihkan: ${s.events} acara dan ${s.notes} catatan.');
    } on FormatException catch (e) {
      return DataResult.error(e.message);
    }
  }
}
