import 'package:excel/excel.dart';

import '../core/format.dart';
import '../core/recurrence.dart';
import '../data/database.dart';
import '../data/event_instance.dart';
import '../data/note_repository.dart';
import '../data/task_repository.dart';

String _d(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _t(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Membuat berkas .xlsx dengan tiga lembar: "Event" (kemunculan pada rentang
/// yang dipilih), "Catatan", dan "Tugas". Tanggal dan jam ditulis sebagai teks ISO
/// (2026-12-25, 09:00) supaya terurut benar dan tidak bergantung pengaturan
/// regional Excel.
List<int> buildXlsx({
  required List<EventInstance> instances,
  required Map<int, List<int>> reminders,
  required Map<int, RecurrenceRule?> rules,
  required List<Note> notes,
  List<Task> tasks = const [],
}) {
  final book = Excel.createExcel();
  final defaultSheet = book.getDefaultSheet();
  final ev = book['Event'];
  final nt = book['Catatan'];
  final tk = book['Tugas'];
  if (defaultSheet != null && !const {'Event', 'Catatan', 'Tugas'}.contains(defaultSheet)) book.delete(defaultSheet);

  final header = CellStyle(bold: true, backgroundColorHex: ExcelColor.fromHexString('#E8EAF6'));
  void head(Sheet s, List<String> cols, List<double> widths) {
    s.appendRow([for (final c in cols) TextCellValue(c)]);
    for (var i = 0; i < cols.length; i++) {
      s.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).cellStyle = header;
      s.setColumnWidth(i, widths[i]);
    }
  }

  head(
    ev,
    ['Tanggal Mulai', 'Jam Mulai', 'Tanggal Selesai', 'Jam Selesai', 'Judul', 'Lokasi', 'Deskripsi', 'Seharian', 'Berulang', 'Pengingat'],
    [14, 10, 15, 11, 32, 22, 40, 10, 28, 30],
  );

  final sorted = [...instances]..sort((a, b) {
      final c = a.start.compareTo(b.start);
      return c != 0 ? c : a.end.compareTo(b.end);
    });
  for (final i in sorted) {
    final e = i.event;
    final rule = rules[i.seriesId ?? e.id];
    final lastDay = i.allDay ? i.lastDay : i.end;
    ev.appendRow([
      TextCellValue(_d(i.start)),
      i.allDay ? null : TextCellValue(_t(i.start)),
      TextCellValue(_d(lastDay)),
      i.allDay ? null : TextCellValue(_t(i.end)),
      TextCellValue(e.title),
      TextCellValue(e.location),
      TextCellValue(e.description),
      TextCellValue(i.allDay ? 'Ya' : 'Tidak'),
      TextCellValue(rule == null ? '' : describeRule(rule, i.start)),
      TextCellValue((reminders[e.id] ?? const <int>[]).map((m) => reminderLabel(m, allDay: i.allDay)).join('; ')),
    ]);
  }

  head(nt, ['Tanggal', 'Judul', 'Isi', 'Disematkan', 'Terakhir diubah'], [14, 30, 70, 12, 18]);
  for (final n in notes) {
    final date = NoteRepository.fromStored(n.noteDate);
    nt.appendRow([
      date == null ? null : TextCellValue(_d(date)),
      TextCellValue(n.title),
      TextCellValue(n.body),
      TextCellValue(n.pinned ? 'Ya' : ''),
      TextCellValue('${_d(n.updatedAt)} ${_t(n.updatedAt)}'),
    ]);
  }

  head(tk, ['Tanggal', 'Jam', 'Judul', 'Catatan', 'Selesai'], [14, 8, 36, 50, 10]);
  for (final t in tasks) {
    final m = t.dueMinute;
    tk.appendRow([
      TextCellValue(_d(TaskRepository.dateOf(t))),
      m == null ? null : TextCellValue('${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}'),
      TextCellValue(t.title),
      TextCellValue(t.notes),
      TextCellValue(t.done ? 'Ya' : 'Tidak'),
    ]);
  }

  book.setDefaultSheet('Event');
  return book.encode() ?? <int>[];
}
