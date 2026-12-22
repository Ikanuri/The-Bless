import '../../core/date_utils.dart';
import '../../data/event_instance.dart';

/// Potongan sebuah event pada satu baris minggu (dipakai tampilan Bulan dan
/// baris "seharian" di tampilan Minggu/Hari).
class WeekBar {
  const WeekBar({
    required this.instance,
    required this.startCol,
    required this.endCol,
    required this.lane,
    required this.continuesLeft,
    required this.continuesRight,
  });

  final EventInstance instance;

  /// Kolom hari awal dan akhir (inklusif), 0..6.
  final int startCol;
  final int endCol;

  /// Jalur vertikal (0 = paling atas).
  final int lane;

  /// Event berlanjut dari minggu sebelumnya / ke minggu berikutnya.
  final bool continuesLeft;
  final bool continuesRight;
}

/// Menyusun event pada satu baris berisi [days] hari berurutan mulai [weekStart].
///
/// Event paling awal dan paling panjang ditempatkan di jalur teratas; event
/// lain mengisi jalur terendah yang kosong, seperti tampilan bulan Google.
List<WeekBar> layoutWeek(List<EventInstance> instances, DateTime weekStart, {int days = 7}) {
  final lastDay = addDays(weekStart, days - 1);
  final items = <({EventInstance i, int s, int e})>[];
  for (final i in instances) {
    if (i.lastDay.isBefore(weekStart) || i.firstDay.isAfter(lastDay)) continue;
    final s = i.firstDay.isBefore(weekStart) ? 0 : daysBetween(weekStart, i.firstDay);
    final e = i.lastDay.isAfter(lastDay) ? days - 1 : daysBetween(weekStart, i.lastDay);
    items.add((i: i, s: s, e: e));
  }
  int rank(EventInstance i) => i.allDay || i.isMultiDay ? 0 : 1; // bar penuh dulu
  items.sort((a, b) {
    final r = rank(a.i).compareTo(rank(b.i));
    if (r != 0) return r;
    final s = a.s.compareTo(b.s);
    if (s != 0) return s;
    final len = (b.e - b.s).compareTo(a.e - a.s);
    if (len != 0) return len;
    return a.i.start.compareTo(b.i.start);
  });

  final laneEnds = <int>[]; // kolom terakhir terpakai di tiap jalur
  final result = <WeekBar>[];
  for (final it in items) {
    var lane = laneEnds.indexWhere((end) => end < it.s);
    if (lane == -1) {
      lane = laneEnds.length;
      laneEnds.add(it.e);
    } else {
      laneEnds[lane] = it.e;
    }
    result.add(WeekBar(
      instance: it.i,
      startCol: it.s,
      endCol: it.e,
      lane: lane,
      continuesLeft: it.i.firstDay.isBefore(weekStart),
      continuesRight: it.i.lastDay.isAfter(lastDay),
    ));
  }
  return result;
}

/// Event berjam yang sudah ditata pada satu kolom hari (tampilan Minggu/Hari).
class PositionedEvent {
  const PositionedEvent({
    required this.instance,
    required this.startMinute,
    required this.endMinute,
    required this.column,
    required this.columns,
  });

  final EventInstance instance;

  /// Menit sejak 00:00 hari itu (sudah dipotong ke batas hari).
  final int startMinute;
  final int endMinute;

  /// Kolom ke-[column] dari [columns] kolom pada kelompok yang saling tumpang tindih.
  final int column;
  final int columns;
}

/// Menata event berjam pada [day]. Event yang tumpang tindih dibagi ke
/// kolom berdampingan; lebar tiap event = 1 / jumlah kolom pada kelompoknya.
List<PositionedEvent> layoutDay(List<EventInstance> instances, DateTime day, {int minMinutes = 20}) {
  final dayStart = dateOnly(day);
  final dayEnd = addDays(dayStart, 1);
  final items = <({EventInstance i, int s, int e})>[];
  for (final i in instances) {
    if (i.allDay) continue;
    if (!i.start.isBefore(dayEnd) || (i.end.isBefore(dayStart)) ) continue;
    if (i.end == dayStart && i.start != i.end) continue;
    final s = i.start.isBefore(dayStart) ? 0 : i.start.difference(dayStart).inMinutes;
    var e = i.end.isAfter(dayEnd) ? 24 * 60 : i.end.difference(dayStart).inMinutes;
    if (e < s + minMinutes) e = s + minMinutes; // tinggi minimal agar bisa diketuk
    if (e > 24 * 60) e = 24 * 60;
    items.add((i: i, s: s, e: e));
  }
  final cols = assignColumns([for (final it in items) (s: it.s, e: it.e)]);
  return [
    for (var k = 0; k < items.length; k++)
      PositionedEvent(
        instance: items[k].i,
        startMinute: items[k].s,
        endMinute: items[k].e,
        column: cols[k].column,
        columns: cols[k].columns,
      ),
  ];
}

/// Membagi interval [s, e) menit ke kolom berdampingan: interval yang saling
/// tumpang tindih (satu kelompok) berbagi lebar sama. Hasil sejajar dengan [items].
/// Dipakai bersama oleh acara dan tugas berjam agar tidak saling menutup.
List<({int column, int columns})> assignColumns(List<({int s, int e})> items) {
  final order = List<int>.generate(items.length, (k) => k)
    ..sort((x, y) {
      final s = items[x].s.compareTo(items[y].s);
      return s != 0 ? s : items[y].e.compareTo(items[x].e);
    });
  final result = List<({int column, int columns})>.filled(items.length, (column: 0, columns: 1));
  var cluster = <(int, int)>[]; // (indeks, kolom)
  var clusterEnd = -1;
  final colEnds = <int>[];

  void flush() {
    for (final (k, col) in cluster) {
      result[k] = (column: col, columns: colEnds.length);
    }
    cluster = [];
    colEnds.clear();
    clusterEnd = -1;
  }

  for (final k in order) {
    final it = items[k];
    if (cluster.isNotEmpty && it.s >= clusterEnd) flush();
    var col = colEnds.indexWhere((end) => end <= it.s);
    if (col == -1) {
      col = colEnds.length;
      colEnds.add(it.e);
    } else {
      colEnds[col] = it.e;
    }
    cluster.add((k, col));
    if (it.e > clusterEnd) clusterEnd = it.e;
  }
  flush();
  return result;
}
