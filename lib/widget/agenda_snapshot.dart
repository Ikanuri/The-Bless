import 'dart:convert';

import '../core/date_utils.dart';
import '../core/format.dart';
import '../data/event_instance.dart';

const String kAgendaPrefsKey = 'widget_agenda';
const int kAgendaLimit = 6;

/// Isi widget layar utama: acara yang belum berakhir, terdekat dulu, sudah
/// diformat. Widget native hanya menampilkan; ia menyaring yang sudah lewat
/// dengan `endMs` sehingga tetap benar walau data belum diperbarui.
String buildAgendaJson(List<EventInstance> instances, DateTime now, {int limit = kAgendaLimit}) {
  final upcoming = instances.where((i) {
    if (i.allDay) return !addDays(dateOnly(i.lastDay), 1).isBefore(dateOnly(now).add(const Duration(days: 1)));
    return i.end.isAfter(now) || (i.start == i.end && !i.start.isBefore(now));
  }).toList()
    ..sort((a, b) {
      final c = a.start.compareTo(b.start);
      return c != 0 ? c : a.displayTitle.compareTo(b.displayTitle);
    });

  Map<String, Object?> item(EventInstance i) {
    final startDay = i.allDay ? i.firstDay : dateOnly(i.start);
    final when = i.allDay ? '${fmtDayShort(startDay)} · Seharian' : '${fmtDayShort(startDay)} · ${fmtTime(i.start)}';
    // Batas "masih relevan": seharian sampai akhir hari terakhir; berjam sampai selesai.
    final endMs = (i.allDay ? addDays(i.lastDay, 1) : (i.end.isAfter(i.start) ? i.end : i.start.add(const Duration(minutes: 1))))
        .millisecondsSinceEpoch;
    return {'title': i.displayTitle, 'when': when, 'endMs': endMs, 'color': i.event.colorValue};
  }

  return jsonEncode({
    'updatedMs': now.millisecondsSinceEpoch,
    'items': [for (final i in upcoming.take(limit)) item(i)],
  });
}
