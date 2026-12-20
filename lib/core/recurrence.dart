import 'dart:math' as math;

/// Aturan perulangan gaya RFC 5545 (RRULE) untuk The Bless.
///
/// Mendukung FREQ (harian, mingguan, bulanan, tahunan), INTERVAL, COUNT,
/// UNTIL, BYDAY (dengan ordinal), BYMONTHDAY (termasuk negatif), BYMONTH,
/// BYSETPOS, dan WKST: cakupan yang dihasilkan Google Calendar dan yang lazim
/// pada berkas .ics. Aturan di luar itu ditolak oleh [tryParse].
///
/// Semua perhitungan memakai waktu dinding "naif": DateTime.utc yang hanya
/// dipakai sebagai wadah tahun-bulan-hari-jam-menit, sehingga bebas dari DST
/// perangkat. Konversi ke instan nyata dilakukan di luar kelas ini.
enum Freq { daily, weekly, monthly, yearly }

class ByDay {
  const ByDay(this.weekday, [this.ordinal]);

  /// DateTime.monday (1) .. DateTime.sunday (7).
  final int weekday;

  /// Ordinal dalam bulan: 1 = pertama, -1 = terakhir; null = setiap hari itu.
  final int? ordinal;

  @override
  bool operator ==(Object other) => other is ByDay && other.weekday == weekday && other.ordinal == ordinal;

  @override
  int get hashCode => Object.hash(weekday, ordinal);
}

const List<String> _dayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

class RecurrenceRule {
  const RecurrenceRule({
    required this.freq,
    this.interval = 1,
    this.count,
    this.until,
    this.untilIsDate = false,
    this.byDay = const [],
    this.byMonthDay = const [],
    this.byMonth = const [],
    this.bySetPos = const [],
    this.wkst = DateTime.monday,
  });

  final Freq freq;
  final int interval;

  /// Jumlah kemunculan total (termasuk yang dikecualikan); null = tak terbatas.
  final int? count;

  /// Batas akhir inklusif. Bila [untilIsDate], tanggal (tengah malam UTC);
  /// bila tidak, instan UTC.
  final DateTime? until;
  final bool untilIsDate;

  final List<ByDay> byDay;
  final List<int> byMonthDay;
  final List<int> byMonth;
  final List<int> bySetPos;
  final int wkst;

  RecurrenceRule withEnd({int? count, DateTime? until, bool untilIsDate = false}) => RecurrenceRule(
        freq: freq,
        interval: interval,
        count: count,
        until: until,
        untilIsDate: untilIsDate,
        byDay: byDay,
        byMonthDay: byMonthDay,
        byMonth: byMonth,
        bySetPos: bySetPos,
        wkst: wkst,
      );

  RecurrenceRule copyWith({
    Freq? freq,
    int? interval,
    List<ByDay>? byDay,
    List<int>? byMonthDay,
    List<int>? byMonth,
    List<int>? bySetPos,
  }) =>
      RecurrenceRule(
        freq: freq ?? this.freq,
        interval: interval ?? this.interval,
        count: count,
        until: until,
        untilIsDate: untilIsDate,
        byDay: byDay ?? this.byDay,
        byMonthDay: byMonthDay ?? this.byMonthDay,
        byMonth: byMonth ?? this.byMonth,
        bySetPos: bySetPos ?? this.bySetPos,
        wkst: wkst,
      );

  // ---------------------------------------------------------------- teks

  static const _keys = {'FREQ', 'INTERVAL', 'COUNT', 'UNTIL', 'BYDAY', 'BYMONTHDAY', 'BYMONTH', 'BYSETPOS', 'WKST'};

  /// Mengurai teks RRULE (dengan atau tanpa awalan "RRULE:"); null bila tidak
  /// valid atau memakai bagian yang tidak didukung.
  static RecurrenceRule? tryParse(String source) {
    try {
      return _parse(source);
    } on FormatException {
      return null;
    }
  }

  static RecurrenceRule _parse(String source) {
    var text = source.trim();
    if (text.toUpperCase().startsWith('RRULE:')) text = text.substring(6);
    final parts = <String, String>{};
    for (final part in text.split(';')) {
      if (part.trim().isEmpty) continue;
      final i = part.indexOf('=');
      if (i <= 0) throw const FormatException('bagian RRULE tidak valid');
      final key = part.substring(0, i).trim().toUpperCase();
      if (!_keys.contains(key)) throw FormatException('tidak didukung: $key');
      parts[key] = part.substring(i + 1).trim();
    }
    final freq = switch (parts['FREQ']?.toUpperCase()) {
      'DAILY' => Freq.daily,
      'WEEKLY' => Freq.weekly,
      'MONTHLY' => Freq.monthly,
      'YEARLY' => Freq.yearly,
      _ => throw const FormatException('FREQ tidak didukung'),
    };
    int intOf(String? v, int fallback) => v == null ? fallback : int.parse(v);
    final interval = intOf(parts['INTERVAL'], 1);
    if (interval < 1) throw const FormatException('INTERVAL');
    final count = parts['COUNT'] == null ? null : int.parse(parts['COUNT']!);
    if (count != null && count < 1) throw const FormatException('COUNT');

    DateTime? until;
    var untilIsDate = false;
    final u = parts['UNTIL'];
    if (u != null) {
      final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})Z?)?$').firstMatch(u.toUpperCase());
      if (m == null) throw const FormatException('UNTIL');
      int g(int n) => int.parse(m.group(n)!);
      if (m.group(4) == null) {
        until = DateTime.utc(g(1), g(2), g(3));
        untilIsDate = true;
      } else {
        until = DateTime.utc(g(1), g(2), g(3), g(4), g(5), g(6));
      }
    }

    final byDay = <ByDay>[];
    final bd = parts['BYDAY'];
    if (bd != null) {
      for (final item in bd.split(',')) {
        final m = RegExp(r'^([+-]?\d{1,2})?(MO|TU|WE|TH|FR|SA|SU)$').firstMatch(item.trim().toUpperCase());
        if (m == null) throw const FormatException('BYDAY');
        byDay.add(ByDay(_dayCodes.indexOf(m.group(2)!) + 1, m.group(1) == null ? null : int.parse(m.group(1)!)));
      }
    }
    List<int> ints(String? v) => v == null || v.isEmpty ? const [] : v.split(',').map((e) => int.parse(e.trim())).toList();
    final byMonthDay = ints(parts['BYMONTHDAY']);
    if (byMonthDay.any((d) => d == 0 || d.abs() > 31)) throw const FormatException('BYMONTHDAY');
    final byMonth = ints(parts['BYMONTH']);
    if (byMonth.any((m) => m < 1 || m > 12)) throw const FormatException('BYMONTH');
    final bySetPos = ints(parts['BYSETPOS']);
    if (bySetPos.any((p) => p == 0 || p.abs() > 366)) throw const FormatException('BYSETPOS');
    final wk = parts['WKST']?.toUpperCase();
    final wkst = wk == null ? DateTime.monday : _dayCodes.indexOf(wk) + 1;
    if (wkst < 1) throw const FormatException('WKST');

    return RecurrenceRule(
      freq: freq,
      interval: interval,
      count: count,
      until: until,
      untilIsDate: untilIsDate,
      byDay: byDay,
      byMonthDay: byMonthDay,
      byMonth: byMonth,
      bySetPos: bySetPos,
      wkst: wkst,
    );
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// Teks RRULE kanonis (tanpa awalan "RRULE:").
  @override
  String toString() {
    final p = <String>['FREQ=${freq.name.toUpperCase()}'];
    if (interval > 1) p.add('INTERVAL=$interval');
    if (count != null) p.add('COUNT=$count');
    final u = until;
    if (u != null) {
      final d = '${u.year.toString().padLeft(4, '0')}${_two(u.month)}${_two(u.day)}';
      p.add(untilIsDate ? 'UNTIL=$d' : 'UNTIL=${d}T${_two(u.hour)}${_two(u.minute)}${_two(u.second)}Z');
    }
    if (byMonth.isNotEmpty) p.add('BYMONTH=${byMonth.join(',')}');
    if (byMonthDay.isNotEmpty) p.add('BYMONTHDAY=${byMonthDay.join(',')}');
    if (byDay.isNotEmpty) {
      p.add('BYDAY=${byDay.map((b) => '${b.ordinal ?? ''}${_dayCodes[b.weekday - 1]}').join(',')}');
    }
    if (bySetPos.isNotEmpty) p.add('BYSETPOS=${bySetPos.join(',')}');
    if (wkst != DateTime.monday) p.add('WKST=${_dayCodes[wkst - 1]}');
    return p.join(';');
  }

  @override
  bool operator ==(Object other) => other is RecurrenceRule && other.toString() == toString();

  @override
  int get hashCode => toString().hashCode;

  // ------------------------------------------------------------ ekspansi

  /// Kemunculan dalam waktu dinding naif, naik, dimulai dari [dtstart].
  ///
  /// [notBefore] hanya membuang kemunculan yang lebih awal; bila aturan tanpa
  /// COUNT, penelusuran melompat langsung mendekati [notBefore] sehingga cepat
  /// walau mulai dari puluhan tahun lalu. [until] tidak ditegakkan di sini
  /// (perlu zona waktu); pemanggil menghentikan iterasi sendiri.
  Iterable<DateTime> occurrences(DateTime dtstart, {DateTime? notBefore}) sync* {
    final start = DateTime.utc(dtstart.year, dtstart.month, dtstart.day);
    var p = 0;
    if (count == null && notBefore != null) p = math.max(0, _periodIndexOf(start, notBefore) - 1);
    var emitted = 0;
    var emptyRun = 0;
    while (true) {
      final dates = _periodDates(start, p);
      // DTSTART selalu kemunculan pertama, walau tidak cocok dengan aturan.
      if (p == 0 && !dates.contains(start)) {
        dates.add(start);
        dates.sort();
      }
      var any = false;
      for (final date in dates) {
        if (date.isBefore(start)) continue;
        any = true;
        emitted++;
        if (count != null && emitted > count!) return;
        final occ = DateTime.utc(date.year, date.month, date.day, dtstart.hour, dtstart.minute, dtstart.second);
        if (notBefore == null || !occ.isBefore(notBefore)) yield occ;
      }
      if (any) {
        emptyRun = 0;
      } else if (++emptyRun > 400) {
        return;
      }
      p++;
    }
  }

  DateTime _weekStart(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day - ((d.weekday - wkst + 7) % 7));

  int _periodIndexOf(DateTime start, DateTime target) {
    int days(DateTime a, DateTime b) =>
        DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
    final int n;
    switch (freq) {
      case Freq.daily:
        n = days(start, target);
      case Freq.weekly:
        n = days(_weekStart(start), _weekStart(target)) ~/ 7;
      case Freq.monthly:
        n = (target.year * 12 + target.month) - (start.year * 12 + start.month);
      case Freq.yearly:
        n = target.year - start.year;
    }
    return n < 0 ? 0 : n ~/ interval;
  }

  static int _dim(int y, int m) => DateTime.utc(y, m + 1, 0).day;

  bool _passes(DateTime d, {bool byDayWeekdayOnly = false}) {
    if (byMonth.isNotEmpty && !byMonth.contains(d.month)) return false;
    if (byMonthDay.isNotEmpty) {
      final dim = _dim(d.year, d.month);
      if (!byMonthDay.any((n) => (n > 0 ? n : dim + n + 1) == d.day)) return false;
    }
    if (byDayWeekdayOnly && byDay.isNotEmpty && !byDay.any((b) => b.weekday == d.weekday)) return false;
    return true;
  }

  List<DateTime> _periodDates(DateTime start, int p) {
    var r = <DateTime>[];
    switch (freq) {
      case Freq.daily:
        final d = DateTime.utc(start.year, start.month, start.day + p * interval);
        if (_passes(d, byDayWeekdayOnly: true)) r.add(d);
      case Freq.weekly:
        final ws = DateTime.utc(start.year, start.month, start.day - ((start.weekday - wkst + 7) % 7) + 7 * p * interval);
        final weekdays = byDay.isEmpty ? [start.weekday] : byDay.map((b) => b.weekday).toSet().toList();
        for (final wd in weekdays) {
          final d = DateTime.utc(ws.year, ws.month, ws.day + ((wd - wkst + 7) % 7));
          if (_passes(d)) r.add(d);
        }
      case Freq.monthly:
        final m0 = start.month - 1 + p * interval;
        r = _monthDates(start.year + m0 ~/ 12, m0 % 12 + 1, start.day, applyByMonth: true);
      case Freq.yearly:
        final y = start.year + p * interval;
        final months = byMonth.isNotEmpty ? byMonth : [start.month];
        for (final m in months) {
          r.addAll(_monthDates(y, m, start.day, applyByMonth: false));
        }
    }
    r = r.toSet().toList()..sort();
    if (bySetPos.isNotEmpty && r.isNotEmpty) {
      final picked = <DateTime>{};
      for (final pos in bySetPos) {
        final i = pos > 0 ? pos - 1 : r.length + pos;
        if (i >= 0 && i < r.length) picked.add(r[i]);
      }
      r = picked.toList()..sort();
    }
    return r;
  }

  List<DateTime> _monthDates(int y, int m, int defaultDay, {required bool applyByMonth}) {
    if (applyByMonth && byMonth.isNotEmpty && !byMonth.contains(m)) return [];
    final dim = _dim(y, m);
    Set<int>? md;
    if (byMonthDay.isNotEmpty) {
      md = {for (final n in byMonthDay) n > 0 ? n : dim + n + 1}..removeWhere((d) => d < 1 || d > dim);
    }
    Set<int>? bd;
    if (byDay.isNotEmpty) {
      bd = <int>{};
      final first = DateTime.utc(y, m, 1).weekday;
      final last = DateTime.utc(y, m, dim).weekday;
      for (final b in byDay) {
        final o = b.ordinal;
        if (o == null || o == 0) {
          for (var d = 1 + ((b.weekday - first + 7) % 7); d <= dim; d += 7) {
            bd.add(d);
          }
        } else if (o > 0) {
          final d = 1 + ((b.weekday - first + 7) % 7) + 7 * (o - 1);
          if (d <= dim) bd.add(d);
        } else {
          final d = dim - ((last - b.weekday + 7) % 7) - 7 * (-o - 1);
          if (d >= 1) bd.add(d);
        }
      }
    }
    final Set<int> days;
    if (md != null && bd != null) {
      days = md.intersection(bd);
    } else if (md != null) {
      days = md;
    } else if (bd != null) {
      days = bd;
    } else {
      days = defaultDay <= dim ? {defaultDay} : <int>{};
    }
    return (days.toList()..sort()).map((d) => DateTime.utc(y, m, d)).toList();
  }
}

// ------------------------------------------------------------ deskripsi

const List<String> kNamaHari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const List<String> _bulan = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];
const List<String> _bulanPendek = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

String _ordinal(int n) => switch (n) {
      1 => 'pertama',
      2 => 'kedua',
      3 => 'ketiga',
      4 => 'keempat',
      5 => 'kelima',
      -1 => 'terakhir',
      _ => n < 0 ? 'ke-${-n} dari akhir' : 'ke-$n',
    };

/// Kalimat Indonesia untuk [rule], mis. "Setiap 2 minggu pada Senin, Rabu".
/// [start] dipakai bila aturan tidak menyebut hari/tanggal sendiri.
String describeRule(RecurrenceRule rule, DateTime start) {
  final every = rule.interval == 1 ? 'Setiap' : 'Setiap ${rule.interval}';
  late String base;
  switch (rule.freq) {
    case Freq.daily:
      base = '$every hari';
    case Freq.weekly:
      final days = rule.byDay.isEmpty ? [start.weekday] : (rule.byDay.map((b) => b.weekday).toSet().toList()..sort());
      final isWeekdays = days.length == 5 && days.every((d) => d <= 5);
      if (isWeekdays && rule.interval == 1) {
        base = 'Setiap hari kerja';
      } else {
        base = '$every minggu pada ${days.map((d) => kNamaHari[d - 1]).join(', ')}';
      }
    case Freq.monthly:
      base = '$every bulan ${_monthlyAnchor(rule, start)}';
    case Freq.yearly:
      final months = rule.byMonth.isEmpty ? [start.month] : rule.byMonth;
      if (rule.byDay.isNotEmpty) {
        base = '$every tahun pada ${_monthlyAnchor(rule, start, bare: true)} ${months.map((m) => _bulan[m - 1]).join(', ')}';
      } else {
        final day = rule.byMonthDay.isEmpty ? start.day : rule.byMonthDay.first;
        base = '$every tahun pada $day ${months.map((m) => _bulan[m - 1]).join(', ')}';
      }
  }
  if (rule.count != null) return '$base, ${rule.count} kali';
  final u = rule.until;
  if (u != null) return '$base, sampai ${u.day} ${_bulanPendek[u.month - 1]} ${u.year}';
  return base;
}

String _monthlyAnchor(RecurrenceRule rule, DateTime start, {bool bare = false}) {
  if (rule.byDay.isNotEmpty) {
    final parts = rule.byDay.map((b) {
      final name = kNamaHari[b.weekday - 1];
      return b.ordinal == null ? name : 'hari $name ${_ordinal(b.ordinal!)}';
    }).join(', ');
    return bare ? parts : 'pada $parts';
  }
  final days = rule.byMonthDay.isEmpty ? [start.day] : rule.byMonthDay;
  return 'pada tanggal ${days.map((d) => d < 0 ? (d == -1 ? 'terakhir' : '${-d} dari akhir') : '$d').join(', ')}';
}

/// Pilihan aturan siap pakai untuk tanggal mulai [start] (seperti menu Google).
/// Elemen pertama selalu null (= tidak berulang).
List<RecurrenceRule?> presetRules(DateTime start) {
  final dim = DateTime.utc(start.year, start.month + 1, 0).day;
  final nth = (start.day - 1) ~/ 7 + 1;
  final isLast = start.day + 7 > dim;
  return [
    null,
    const RecurrenceRule(freq: Freq.daily),
    RecurrenceRule(freq: Freq.weekly, byDay: [ByDay(start.weekday)]),
    RecurrenceRule(freq: Freq.monthly, byMonthDay: [start.day]),
    if (nth <= 4) RecurrenceRule(freq: Freq.monthly, byDay: [ByDay(start.weekday, nth)]),
    if (isLast) RecurrenceRule(freq: Freq.monthly, byDay: [ByDay(start.weekday, -1)]),
    RecurrenceRule(freq: Freq.yearly, byMonth: [start.month], byMonthDay: [start.day]),
    RecurrenceRule(freq: Freq.weekly, byDay: [for (var d = 1; d <= 5; d++) ByDay(d)]),
  ];
}

/// Menggeser jangkar aturan dari [oldDate] ke [newDate], bila aturan memang
/// berjangkar pada tanggal lama (mis. mingguan pada hari yang sama dengan
/// tanggal mulai). Aturan lain dikembalikan apa adanya.
RecurrenceRule rebaseRule(RecurrenceRule rule, DateTime oldDate, DateTime newDate) {
  switch (rule.freq) {
    case Freq.weekly:
      if (rule.byDay.length == 1 && rule.byDay.first.weekday == oldDate.weekday && rule.byDay.first.ordinal == null) {
        return rule.copyWith(byDay: [ByDay(newDate.weekday)]);
      }
    case Freq.monthly:
      if (rule.byMonthDay.length == 1 && rule.byMonthDay.first == oldDate.day && rule.byDay.isEmpty) {
        return rule.copyWith(byMonthDay: [newDate.day]);
      }
      if (rule.byDay.length == 1 && rule.byDay.first.ordinal != null && rule.byDay.first.weekday == oldDate.weekday) {
        final o = rule.byDay.first.ordinal!;
        final nth = (newDate.day - 1) ~/ 7 + 1;
        return rule.copyWith(byDay: [ByDay(newDate.weekday, o < 0 ? -1 : nth)]);
      }
    case Freq.yearly:
      if (rule.byMonth.length == 1 && rule.byMonth.first == oldDate.month) {
        return rule.copyWith(
          byMonth: [newDate.month],
          byMonthDay: rule.byMonthDay.length == 1 && rule.byMonthDay.first == oldDate.day ? [newDate.day] : null,
        );
      }
    case Freq.daily:
      break;
  }
  return rule;
}
