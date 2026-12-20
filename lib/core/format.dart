import 'package:intl/intl.dart';

import '../data/event_instance.dart';
import 'date_utils.dart';

const String _id = 'id_ID';

String fmtTime(DateTime d) => DateFormat('HH:mm', _id).format(d);
String fmtDayShort(DateTime d) => DateFormat('EEE, d MMM yyyy', _id).format(d);
String fmtDayLong(DateTime d) => DateFormat('EEEE, d MMMM yyyy', _id).format(d);
String fmtMonthYear(DateTime d) => DateFormat('MMMM yyyy', _id).format(d);
String fmtWeekdayShort(DateTime d) => DateFormat('E', _id).format(d);

/// Rentang waktu event dalam kalimat, mis. "Senin, 21 Desember 2026 · 09:00 – 10:00".
String describeRange(EventInstance i) {
  if (i.allDay) {
    if (!i.isMultiDay) return '${fmtDayLong(i.firstDay)} · Seharian';
    return '${fmtDayShort(i.firstDay)} – ${fmtDayShort(i.lastDay)} · Seharian';
  }
  if (isSameDay(i.start, i.lastDay) || !i.isMultiDay) {
    if (i.start == i.end) return '${fmtDayLong(i.start)} · ${fmtTime(i.start)}';
    return '${fmtDayLong(i.start)} · ${fmtTime(i.start)} – ${fmtTime(i.end)}';
  }
  return '${fmtDayShort(i.start)} ${fmtTime(i.start)} – ${fmtDayShort(i.end)} ${fmtTime(i.end)}';
}

/// Label pengingat dari jumlah menit, mis. 30 -> "30 menit sebelumnya".
String reminderLabel(int minutes) {
  if (minutes == 0) return 'Pada waktu acara';
  if (minutes % (60 * 24 * 7) == 0) return '${minutes ~/ (60 * 24 * 7)} minggu sebelumnya';
  if (minutes % (60 * 24) == 0) return '${minutes ~/ (60 * 24)} hari sebelumnya';
  if (minutes % 60 == 0) return '${minutes ~/ 60} jam sebelumnya';
  return '$minutes menit sebelumnya';
}
