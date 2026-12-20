import '../core/date_utils.dart';
import '../core/recurrence.dart';
import '../core/tz.dart';
import 'database.dart';
import 'event_instance.dart';

/// Kunci kemunculan: detik epoch dari waktu dinding naif (DateTime.utc).
int keyOf(DateTime naive) => naive.toUtc().millisecondsSinceEpoch ~/ 1000;

DateTime naiveOfKey(int key) => DateTime.fromMillisecondsSinceEpoch(key * 1000, isUtc: true);

/// Drift mengembalikan DateTime dalam waktu lokal; nilai naif disimpan sebagai
/// UTC, jadi ubah kembali ke UTC untuk membaca komponennya.
DateTime naiveOf(DateTime stored) => stored.toUtc();

Set<int> parseExdates(String text) =>
    text.isEmpty ? <int>{} : text.split(',').map(int.parse).toSet();

String encodeExdates(Iterable<int> keys) => (keys.toList()..sort()).join(',');

/// Waktu dinding naif mulai seri [master] pada zonanya (tanggal untuk seharian).
DateTime seriesStartNaive(Event master) {
  if (master.allDay) {
    final s = master.startUtc.toUtc();
    return DateTime.utc(s.year, s.month, s.day);
  }
  return wallOf(locationOf(master.tzid), master.startUtc);
}

/// Apakah kemunculan [occ] (naif) sudah melewati UNTIL pada [rule].
bool _pastUntil(RecurrenceRule rule, DateTime occ, bool allDay, String tzid) {
  final u = rule.until;
  if (u == null) return false;
  if (allDay || rule.untilIsDate) {
    return DateTime.utc(occ.year, occ.month, occ.day).isAfter(DateTime.utc(u.year, u.month, u.day));
  }
  return instantOf(locationOf(tzid), occ).isAfter(u);
}

/// Menjabarkan seri [master] menjadi kemunculan yang bersinggungan dengan
/// rentang lokal [from, to), melewati kunci pada [skip] (pengecualian dan
/// kemunculan yang sudah digantikan baris sendiri).
List<EventInstance> expandSeries(
  Event master,
  RecurrenceRule rule,
  Set<int> skip,
  DateTime from,
  DateTime to,
) {
  final out = <EventInstance>[];
  final dtstart = seriesStartNaive(master);

  if (master.allDay) {
    final e = master.endUtc.toUtc();
    final days = DateTime.utc(e.year, e.month, e.day).difference(dtstart).inDays.clamp(1, 36500);
    final fromN = DateTime.utc(from.year, from.month, from.day - days);
    final toN = DateTime.utc(to.year, to.month, to.day + 1);
    for (final occ in rule.occurrences(dtstart, notBefore: fromN)) {
      if (!occ.isBefore(toN) || _pastUntil(rule, occ, true, master.tzid)) break;
      if (skip.contains(keyOf(occ))) continue;
      final start = DateTime(occ.year, occ.month, occ.day);
      final end = DateTime(occ.year, occ.month, occ.day + days);
      if (start.isBefore(to) && end.isAfter(from)) {
        out.add(EventInstance(
            event: master, start: start, end: end, seriesId: master.id, occurrenceKey: occ));
      }
    }
    return out;
  }

  final loc = locationOf(master.tzid);
  final duration = master.endUtc.difference(master.startUtc);
  final fromN = wallOf(loc, from).subtract(duration + const Duration(days: 1));
  final toN = wallOf(loc, to).add(const Duration(days: 1));
  for (final occ in rule.occurrences(dtstart, notBefore: fromN)) {
    if (occ.isAfter(toN) || _pastUntil(rule, occ, false, master.tzid)) break;
    if (skip.contains(keyOf(occ))) continue;
    final startInstant = instantOf(loc, occ);
    final start = startInstant.toLocal();
    final end = startInstant.add(duration).toLocal();
    final overlaps = start.isBefore(to) &&
        (end.isAfter(from) || (start == end && !start.isBefore(from)));
    if (overlaps) {
      out.add(EventInstance(
          event: master, start: start, end: end, seriesId: master.id, occurrenceKey: occ));
    }
  }
  return out;
}

/// Jumlah kemunculan seri sebelum kunci [key] (dipakai saat memecah seri).
int occurrencesBefore(RecurrenceRule rule, DateTime dtstart, DateTime key) =>
    rule.occurrences(dtstart).takeWhile((o) => o.isBefore(key)).length;

/// UNTIL tepat sebelum kemunculan [key] pada seri [master].
({DateTime until, bool isDate}) untilBefore(Event master, DateTime key) {
  if (master.allDay) {
    return (until: DateTime.utc(key.year, key.month, key.day - 1), isDate: true);
  }
  final instant = instantOf(locationOf(master.tzid), key);
  return (until: instant.subtract(const Duration(seconds: 1)), isDate: false);
}

DateTime shiftKey(DateTime key, Duration delta) => key.add(delta);

/// Hari kalender antara dua tanggal lokal (b - a).
int dayDelta(DateTime a, DateTime b) => daysBetween(a, b);
