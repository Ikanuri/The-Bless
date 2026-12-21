import '../core/recurrence.dart';
import '../core/tz.dart';
import '../data/series.dart';

/// Satu VEVENT yang sudah dipahami, siap disimpan.
class ParsedEvent {
  ParsedEvent({
    required this.uid,
    required this.title,
    required this.description,
    required this.location,
    required this.allDay,
    required this.start,
    required this.end,
    required this.tzid,
    this.rule,
    this.exdateKeys = const <int>{},
    this.recurrenceKey,
    this.reminders = const <int>[],
    this.colorValue,
  });

  final String uid;
  final String title;
  final String description;
  final String location;
  final bool allDay;

  /// Instan UTC (berjam) atau tengah malam UTC dari tanggalnya (seharian; [end] eksklusif).
  final DateTime start;
  final DateTime end;
  final String tzid;
  final RecurrenceRule? rule;
  final Set<int> exdateKeys;

  /// Kunci naif kemunculan yang digantikan (RECURRENCE-ID); null bila bukan override.
  final DateTime? recurrenceKey;
  final List<int> reminders;
  final int? colorValue;

  bool get isOverride => recurrenceKey != null;
}

class ParsedIcs {
  ParsedIcs(this.events, this.warnings, this.skipped);
  final List<ParsedEvent> events;

  /// Hal yang tidak bisa dibawa persis, untuk ditampilkan ke pengguna.
  final List<String> warnings;

  /// VEVENT yang dilewati seluruhnya (dibatalkan, tanpa DTSTART, rusak).
  final int skipped;
}

class _Line {
  _Line(this.name, this.params, this.value);
  final String name;
  final Map<String, String> params;
  final String value;
}

/// Nama zona Windows yang lazim di berkas Outlook, ke IANA.
const Map<String, String> _windowsZones = {
  'SE Asia Standard Time': 'Asia/Jakarta',
  'Singapore Standard Time': 'Asia/Singapore',
  'China Standard Time': 'Asia/Shanghai',
  'Tokyo Standard Time': 'Asia/Tokyo',
  'India Standard Time': 'Asia/Kolkata',
  'W. Australia Standard Time': 'Australia/Perth',
  'AUS Eastern Standard Time': 'Australia/Sydney',
  'UTC': 'UTC',
  'GMT Standard Time': 'Europe/London',
  'W. Europe Standard Time': 'Europe/Berlin',
  'Romance Standard Time': 'Europe/Paris',
  'Eastern Standard Time': 'America/New_York',
  'Central Standard Time': 'America/Chicago',
  'Mountain Standard Time': 'America/Denver',
  'Pacific Standard Time': 'America/Los_Angeles',
  'Arabian Standard Time': 'Asia/Dubai',
  'Arab Standard Time': 'Asia/Riyadh',
};

/// Membuka lipatan baris dan memecahnya menjadi (nama, parameter, nilai).
List<_Line> _contentLines(String text) {
  final raw = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  final unfolded = <String>[];
  for (final l in raw) {
    if ((l.startsWith(' ') || l.startsWith('\t')) && unfolded.isNotEmpty) {
      unfolded[unfolded.length - 1] += l.substring(1);
    } else {
      unfolded.add(l);
    }
  }
  final out = <_Line>[];
  for (final l in unfolded) {
    if (l.trim().isEmpty) continue;
    // Titik dua pertama di luar tanda kutip memisahkan nama+parameter dari nilai.
    var inQuote = false;
    var colon = -1;
    for (var i = 0; i < l.length; i++) {
      final c = l[i];
      if (c == '"') inQuote = !inQuote;
      if (c == ':' && !inQuote) {
        colon = i;
        break;
      }
    }
    if (colon < 0) continue;
    final head = l.substring(0, colon);
    final value = l.substring(colon + 1);
    final parts = _splitOutsideQuotes(head, ';');
    final params = <String, String>{};
    for (final p in parts.skip(1)) {
      final eq = p.indexOf('=');
      if (eq > 0) params[p.substring(0, eq).toUpperCase()] = p.substring(eq + 1).replaceAll('"', '');
    }
    out.add(_Line(parts.first.toUpperCase(), params, value));
  }
  return out;
}

List<String> _splitOutsideQuotes(String s, String sep) {
  final res = <String>[];
  var cur = StringBuffer();
  var inQuote = false;
  for (final c in s.split('')) {
    if (c == '"') inQuote = !inQuote;
    if (c == sep && !inQuote) {
      res.add(cur.toString());
      cur = StringBuffer();
    } else {
      cur.write(c);
    }
  }
  res.add(cur.toString());
  return res;
}

/// Membalik [icsEscape].
String icsUnescape(String s) {
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == r'\' && i + 1 < s.length) {
      final n = s[++i];
      b.write(n == 'n' || n == 'N' ? '\n' : n);
    } else {
      b.write(c);
    }
  }
  return b.toString();
}

class _Dt {
  _Dt({required this.isDate, required this.isUtc, required this.wall, this.tzid});
  final bool isDate;
  final bool isUtc;

  /// Komponen tanggal/jam apa adanya, dibungkus DateTime.utc.
  final DateTime wall;
  final String? tzid;
}

_Dt? _parseDt(_Line l) {
  final v = l.value.trim();
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$').firstMatch(v);
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  final isDate = m[4] == null || l.params['VALUE']?.toUpperCase() == 'DATE';
  final wall = DateTime.utc(y, mo, d, isDate ? 0 : int.parse(m[4]!), isDate ? 0 : int.parse(m[5]!), isDate ? 0 : int.parse(m[6] ?? '0'));
  return _Dt(isDate: isDate, isUtc: m[7] != null, wall: wall, tzid: l.params['TZID']);
}

/// Menit "sebelum" dari durasi ISO 8601 seperti -PT15M, -P1DT2H, PT0S, P1W.
int? _minutesFromDuration(String text) {
  final m = RegExp(r'^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$').firstMatch(text.trim());
  if (m == null) return null;
  final total = (int.tryParse(m[2] ?? '0') ?? 0) * 10080 +
      (int.tryParse(m[3] ?? '0') ?? 0) * 1440 +
      (int.tryParse(m[4] ?? '0') ?? 0) * 60 +
      (int.tryParse(m[5] ?? '0') ?? 0);
  final seconds = int.tryParse(m[6] ?? '0') ?? 0;
  final minutes = total + (seconds >= 30 ? 1 : 0);
  // Negatif di RFC = sebelum acara = menit positif di sini.
  return m[1] == '-' ? minutes : -minutes;
}

class _Comp {
  _Comp(this.name);
  final String name;
  final List<_Line> lines = [];
  final List<_Comp> children = [];
}

/// Membaca teks .ics. Tidak pernah melempar karena isi berkas; yang tidak
/// bisa dipahami dicatat di [ParsedIcs.warnings] atau dihitung di `skipped`.
ParsedIcs parseIcs(String text, {String? deviceTzid}) {
  final deviceZone = deviceTzid ?? localTzid;
  final warnings = <String>{};
  var skipped = 0;

  // Pohon komponen
  final root = _Comp('ROOT');
  final stack = [root];
  for (final l in _contentLines(text)) {
    if (l.name == 'BEGIN') {
      final c = _Comp(l.value.trim().toUpperCase());
      stack.last.children.add(c);
      stack.add(c);
    } else if (l.name == 'END') {
      if (stack.length > 1) stack.removeLast();
    } else {
      stack.last.lines.add(l);
    }
  }

  String zoneOf(String? tzid, {bool warn = true}) {
    if (tzid == null || tzid.isEmpty) return deviceZone;
    final mapped = _windowsZones[tzid] ?? tzid;
    ensureTzInitialized();
    final loc = locationOf(mapped);
    // locationOf jatuh ke UTC bila tidak dikenal.
    if (loc.name != mapped && mapped != 'UTC' && mapped != 'Etc/UTC') {
      if (warn) warnings.add('Zona waktu "$tzid" tidak dikenal; memakai zona perangkat.');
      return deviceZone;
    }
    return mapped;
  }

  final events = <ParsedEvent>[];
  void walk(_Comp c) {
    if (c.name == 'VEVENT') {
      final e = _parseEvent(c, zoneOf, deviceZone, warnings);
      if (e == null) {
        skipped++;
      } else {
        events.add(e);
      }
    }
    for (final ch in c.children) {
      walk(ch);
    }
  }

  walk(root);
  return ParsedIcs(events, warnings.toList(), skipped);
}

ParsedEvent? _parseEvent(
  _Comp c,
  String Function(String?, {bool warn}) zoneOf,
  String deviceZone,
  Set<String> warnings,
) {
  String? text(String name) {
    for (final l in c.lines) {
      if (l.name == name) return icsUnescape(l.value);
    }
    return null;
  }

  _Line? line(String name) {
    for (final l in c.lines) {
      if (l.name == name) return l;
    }
    return null;
  }

  final status = text('STATUS')?.toUpperCase();
  if (status == 'CANCELLED') return null;

  final startLine = line('DTSTART');
  final s = startLine == null ? null : _parseDt(startLine);
  if (s == null) return null;
  final allDay = s.isDate;

  final tzid = allDay ? deviceZone : (s.isUtc ? deviceZone : zoneOf(s.tzid));
  final loc = locationOf(tzid);

  DateTime instant(_Dt d, String zone) {
    if (d.isUtc) return d.wall;
    return instantOf(locationOf(zone), d.wall);
  }

  final DateTime start = allDay ? DateTime.utc(s.wall.year, s.wall.month, s.wall.day) : instant(s, tzid);

  DateTime end;
  final endLine = line('DTEND');
  final durLine = line('DURATION');
  final e = endLine == null ? null : _parseDt(endLine);
  if (e != null) {
    if (allDay) {
      end = DateTime.utc(e.wall.year, e.wall.month, e.wall.day);
      if (!end.isAfter(start)) end = start.add(const Duration(days: 1));
    } else {
      end = e.isDate ? start : instant(e, e.isUtc ? tzid : zoneOf(e.tzid, warn: false));
      if (end.isBefore(start)) end = start;
    }
  } else if (durLine != null) {
    final mins = _minutesFromDuration(durLine.value);
    final d = mins == null ? Duration.zero : Duration(minutes: -mins);
    end = allDay ? start.add(Duration(days: (d.inDays).clamp(1, 100000))) : start.add(d.isNegative ? Duration.zero : d);
  } else {
    end = allDay ? start.add(const Duration(days: 1)) : start;
  }

  // Aturan perulangan
  RecurrenceRule? rule;
  final rr = text('RRULE');
  final uid = (text('UID') ?? '').trim();
  final title = text('SUMMARY') ?? '';
  if (rr != null) {
    rule = RecurrenceRule.tryParse(rr);
    if (rule == null) {
      warnings.add('Aturan ulang "${rr.length > 60 ? '${rr.substring(0, 60)}…' : rr}" '
          'belum didukung; "${title.isEmpty ? '(tanpa judul)' : title}" diimpor sebagai acara tunggal.');
    } else if (allDay && rule.until != null && !rule.untilIsDate) {
      final u = rule.until!.toUtc();
      rule = rule.withEnd(count: rule.count, until: DateTime.utc(u.year, u.month, u.day), untilIsDate: true);
    }
  }
  if (c.lines.any((l) => l.name == 'RDATE')) {
    warnings.add('RDATE (tanggal tambahan) diabaikan pada "${title.isEmpty ? '(tanpa judul)' : title}".');
  }

  int keyFor(_Dt d, String zone) {
    if (allDay) return keyOf(DateTime.utc(d.wall.year, d.wall.month, d.wall.day));
    if (d.isDate) return keyOf(d.wall);
    final inst = d.isUtc ? d.wall : instantOf(locationOf(d.tzid == null ? zone : zoneOf(d.tzid, warn: false)), d.wall);
    return keyOf(wallOf(loc, inst));
  }

  final ex = <int>{};
  if (rule != null) {
    for (final l in c.lines.where((l) => l.name == 'EXDATE')) {
      for (final v in l.value.split(',')) {
        final d = _parseDt(_Line('EXDATE', l.params, v));
        if (d != null) ex.add(keyFor(d, tzid));
      }
    }
  }

  DateTime? recKey;
  final ridLine = line('RECURRENCE-ID');
  if (ridLine != null) {
    final r = _parseDt(ridLine);
    if (r != null) {
      recKey = naiveOfKey(keyFor(r, tzid));
      if (ridLine.params['RANGE']?.toUpperCase() == 'THISANDFUTURE') {
        warnings.add('Perubahan "ini dan seterusnya" pada "${title.isEmpty ? '(tanpa judul)' : title}" '
            'hanya diterapkan pada satu kemunculan.');
      }
    }
  }

  // Pengingat
  final startMin = start.millisecondsSinceEpoch ~/ 60000;
  final endMin = end.millisecondsSinceEpoch ~/ 60000;
  final reminders = <int>[];
  for (final a in c.children.where((x) => x.name == 'VALARM')) {
    _Line? al(String n) {
      for (final l in a.lines) {
        if (l.name == n) return l;
      }
      return null;
    }

    final t = al('TRIGGER');
    if (t == null) continue;
    int? minutes;
    if (t.params['VALUE']?.toUpperCase() == 'DATE-TIME') {
      final d = _parseDt(_Line('TRIGGER', const {}, t.value));
      if (d != null && !allDay && d.isUtc) minutes = startMin - d.wall.millisecondsSinceEpoch ~/ 60000;
    } else {
      minutes = _minutesFromDuration(t.value);
      if (minutes != null && t.params['RELATED']?.toUpperCase() == 'END' && !allDay) {
        minutes += endMin - startMin;
      }
    }
    if (minutes == null) continue;
    // Acara berjam: hanya pengingat pada atau sebelum mulai yang bermakna.
    if (!allDay && minutes < 0) continue;
    if (!reminders.contains(minutes)) reminders.add(minutes);
  }
  reminders.sort();

  final color = int.tryParse(text('X-BLESS-COLOR') ?? '');

  return ParsedEvent(
    uid: uid.isEmpty ? '' : uid,
    title: title.trim(),
    description: (text('DESCRIPTION') ?? '').trim(),
    location: (text('LOCATION') ?? '').trim(),
    allDay: allDay,
    start: start,
    end: end,
    tzid: tzid,
    rule: rule,
    exdateKeys: ex,
    recurrenceKey: recKey,
    reminders: reminders,
    colorValue: color,
  );
}
