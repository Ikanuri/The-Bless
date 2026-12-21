import 'dart:convert';

import '../core/recurrence.dart';
import '../core/tz.dart';
import '../data/database.dart';
import '../data/series.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String icsDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}${_two(d.month)}${_two(d.day)}';

String icsDateTime(DateTime d) => '${icsDate(d)}T${_two(d.hour)}${_two(d.minute)}${_two(d.second)}';

String icsUtc(DateTime d) => '${icsDateTime(d.toUtc())}Z';

/// Escape nilai teks sesuai RFC 5545.
String icsEscape(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll('\r\n', r'\n')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\n');

/// Melipat baris panjang pada 75 oktet (tanpa memotong karakter UTF-8).
String foldLine(String line) {
  if (utf8.encode(line).length <= 75) return line;
  final out = StringBuffer();
  var bytes = 0;
  var limit = 75;
  for (final rune in line.runes) {
    final ch = String.fromCharCode(rune);
    final n = utf8.encode(ch).length;
    if (bytes + n > limit) {
      out.write('\r\n ');
      bytes = 0;
      limit = 74; // satu oktet dipakai spasi pelanjut
    }
    out.write(ch);
    bytes += n;
  }
  return out.toString();
}

/// Durasi pemicu VALARM dari menit sebelum acara: positif = sebelum (negatif
/// di RFC), nol = tepat waktu, negatif (seharian, hari-H pukul 09.00) = setelah.
String triggerOf(int minutesBefore) {
  if (minutesBefore == 0) return 'PT0S';
  final sign = minutesBefore > 0 ? '-' : '';
  var m = minutesBefore.abs();
  final d = m ~/ 1440;
  m %= 1440;
  final h = m ~/ 60;
  m %= 60;
  final b = StringBuffer('${sign}P');
  if (d > 0) b.write('${d}D');
  if (h > 0 || m > 0) {
    b.write('T');
    if (h > 0) b.write('${h}H');
    if (m > 0) b.write('${m}M');
  }
  return b.toString();
}

/// Menulis semua event menjadi satu berkas .ics.
///
/// - Acara tunggal berjam: waktu UTC (`Z`), terbaca di mana pun.
/// - Acara berulang berjam: `TZID=<zona IANA>` agar jam dinding tetap benar
///   lintas DST dan BYDAY tidak bergeser. VTIMEZONE tidak disertakan; Google
///   Calendar dan Apple Calendar mengenali nama zona IANA.
/// - Acara seharian: `VALUE=DATE`.
/// - Kemunculan yang diubah ditulis sebagai VEVENT dengan RECURRENCE-ID dan UID induk.
String writeIcs(List<Event> events, Map<int, List<int>> reminders, {String calendarName = 'The Bless'}) {
  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//The Bless//Kalender 3 in 1//ID',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'X-WR-CALNAME:${icsEscape(calendarName)}',
  ];
  final byId = {for (final e in events) e.id: e};
  final ordered = [...events]..sort((a, b) {
      final c = a.startUtc.compareTo(b.startUtc);
      return c != 0 ? c : a.id.compareTo(b.id);
    });

  for (final e in ordered) {
    final master = e.masterId == null ? null : byId[e.masterId];
    if (e.masterId != null && master == null) continue; // yatim; tidak seharusnya ada
    final series = master ?? e;
    final recurring = series.rrule != null && series.rrule!.isNotEmpty;
    final useTzid = !e.allDay && (recurring || master != null);
    final zone = locationOf(series.tzid);

    String stamp(String name, DateTime instantOrDate) {
      if (e.allDay) return '$name;VALUE=DATE:${icsDate(instantOrDate.toUtc())}';
      if (useTzid) return '$name;TZID=${series.tzid}:${icsDateTime(wallOf(zone, instantOrDate))}';
      return '$name:${icsUtc(instantOrDate)}';
    }

    lines
      ..add('BEGIN:VEVENT')
      ..add('UID:${master?.uid ?? e.uid}')
      ..add('DTSTAMP:${icsUtc(e.updatedAt)}')
      ..add('CREATED:${icsUtc(e.createdAt)}')
      ..add('LAST-MODIFIED:${icsUtc(e.updatedAt)}');
    if (master != null && e.recurrenceId != null) {
      final key = naiveOf(e.recurrenceId!);
      lines.add(master.allDay
          ? 'RECURRENCE-ID;VALUE=DATE:${icsDate(key)}'
          : 'RECURRENCE-ID;TZID=${master.tzid}:${icsDateTime(key)}');
    }
    lines
      ..add(stamp('DTSTART', e.startUtc))
      ..add(stamp('DTEND', e.endUtc));
    if (master == null && recurring) lines.add('RRULE:${series.rrule}');
    if (master == null) {
      final ex = parseExdates(e.exdates).toList()..sort();
      for (final k in ex) {
        final n = naiveOfKey(k);
        lines.add(e.allDay ? 'EXDATE;VALUE=DATE:${icsDate(n)}' : 'EXDATE;TZID=${e.tzid}:${icsDateTime(n)}');
      }
    }
    lines.add('SUMMARY:${icsEscape(e.title)}');
    if (e.description.isNotEmpty) lines.add('DESCRIPTION:${icsEscape(e.description)}');
    if (e.location.isNotEmpty) lines.add('LOCATION:${icsEscape(e.location)}');
    if (e.colorValue != null) lines.add('X-BLESS-COLOR:${e.colorValue}');
    lines.add('TRANSP:${e.allDay ? 'TRANSPARENT' : 'OPAQUE'}');
    for (final m in (reminders[e.id] ?? const <int>[])) {
      lines
        ..add('BEGIN:VALARM')
        ..add('ACTION:DISPLAY')
        ..add('DESCRIPTION:${icsEscape(e.title.isEmpty ? 'Pengingat' : e.title)}')
        ..add('TRIGGER:${triggerOf(m)}')
        ..add('END:VALARM');
    }
    lines.add('END:VEVENT');
  }
  lines.add('END:VCALENDAR');
  return '${lines.map(foldLine).join('\r\n')}\r\n';
}

/// Tipe yang dipakai bersama pembaca.
typedef Rule = RecurrenceRule;
