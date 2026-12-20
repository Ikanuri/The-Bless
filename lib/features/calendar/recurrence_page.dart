import 'package:material_ui/material_ui.dart';

import '../../core/date_utils.dart';
import '../../core/format.dart';
import '../../core/recurrence.dart';
import '../../core/tz.dart';

/// Halaman perulangan kustom: interval, hari, pola bulanan, dan akhir.
class RecurrencePage extends StatefulWidget {
  const RecurrencePage({super.key, required this.start, required this.allDay, required this.initial});

  final DateTime start;
  final bool allDay;
  final RecurrenceRule initial;

  @override
  State<RecurrencePage> createState() => _RecurrencePageState();
}

enum _End { never, onDate, afterCount }

class _RecurrencePageState extends State<RecurrencePage> {
  late Freq _freq = widget.initial.freq;
  late int _interval = widget.initial.interval;
  late final Set<int> _weekdays = {
    ...(widget.initial.byDay.isEmpty ? [widget.start.weekday] : widget.initial.byDay.map((b) => b.weekday)),
  };
  late bool _monthlyByWeekday = widget.initial.byDay.isNotEmpty && widget.initial.freq == Freq.monthly;
  late int _ordinal = widget.initial.byDay.isNotEmpty && widget.initial.byDay.first.ordinal != null
      ? widget.initial.byDay.first.ordinal!
      : (widget.start.day - 1) ~/ 7 + 1;
  late _End _end = widget.initial.count != null
      ? _End.afterCount
      : widget.initial.until != null
          ? _End.onDate
          : _End.never;
  late int _count = widget.initial.count ?? 10;
  late DateTime _untilDate = _initialUntil();

  late final TextEditingController _intervalCtl = TextEditingController(text: '$_interval');
  late final TextEditingController _countCtl = TextEditingController(text: '$_count');

  DateTime _initialUntil() {
    final u = widget.initial.until;
    if (u == null) return addDays(dateOnly(widget.start), 30);
    if (widget.initial.untilIsDate) return DateTime(u.year, u.month, u.day);
    final w = wallOf(locationOf(localTzid), u);
    return DateTime(w.year, w.month, w.day);
  }

  @override
  void dispose() {
    _intervalCtl.dispose();
    _countCtl.dispose();
    super.dispose();
  }

  int get _nth => (widget.start.day - 1) ~/ 7 + 1;
  bool get _isLast => widget.start.day + 7 > daysInMonth(widget.start.year, widget.start.month);

  RecurrenceRule _build() {
    final byDay = switch (_freq) {
      Freq.weekly => ([..._weekdays]..sort()).map((w) => ByDay(w)).toList(),
      Freq.monthly when _monthlyByWeekday => [ByDay(widget.start.weekday, _ordinal)],
      _ => <ByDay>[],
    };
    var rule = RecurrenceRule(
      freq: _freq,
      interval: _interval,
      byDay: byDay,
      byMonthDay: _freq == Freq.monthly && !_monthlyByWeekday ? [widget.start.day] : const [],
      byMonth: _freq == Freq.yearly ? [widget.start.month] : const [],
    );
    if (_freq == Freq.yearly) rule = rule.copyWith(byMonthDay: [widget.start.day]);
    switch (_end) {
      case _End.never:
        return rule;
      case _End.afterCount:
        return rule.withEnd(count: _count);
      case _End.onDate:
        if (widget.allDay) {
          return rule.withEnd(until: DateTime.utc(_untilDate.year, _untilDate.month, _untilDate.day), untilIsDate: true);
        }
        final instant = instantOf(
            locationOf(localTzid), DateTime.utc(_untilDate.year, _untilDate.month, _untilDate.day, 23, 59, 59));
        return rule.withEnd(until: instant);
    }
  }

  Future<void> _pickUntil() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _untilDate,
      firstDate: dateOnly(widget.start),
      lastDate: DateTime(2199),
    );
    if (picked != null) setState(() => _untilDate = picked);
  }

  static const _unit = {Freq.daily: 'hari', Freq.weekly: 'minggu', Freq.monthly: 'bulan', Freq.yearly: 'tahun'};

  @override
  Widget build(BuildContext context) {
    final first = DateTime(2026, 12, 21); // Senin, hanya untuk nama hari
    return Scaffold(
      appBar: AppBar(
        title: const Text('Perulangan kustom'),
        leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop()),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: _weekdays.isEmpty && _freq == Freq.weekly ? null : () => Navigator.of(context).pop(_build()),
              child: const Text('Selesai'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              const Text('Ulangi setiap'),
              const SizedBox(width: 12),
              SizedBox(
                width: 64,
                child: TextField(
                  controller: _intervalCtl,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  onChanged: (v) => setState(() => _interval = (int.tryParse(v) ?? 1).clamp(1, 999)),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<Freq>(
                value: _freq,
                onChanged: (f) => setState(() => _freq = f ?? _freq),
                items: [for (final f in Freq.values) DropdownMenuItem(value: f, child: Text(_unit[f]!))],
              ),
            ],
          ),
          if (_freq == Freq.weekly) ...[
            const SizedBox(height: 16),
            const Text('Ulangi pada'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (var w = 1; w <= 7; w++)
                  FilterChip(
                    label: Text(fmtWeekdayShort(addDays(first, w - 1))),
                    selected: _weekdays.contains(w),
                    onSelected: (on) => setState(() => on ? _weekdays.add(w) : _weekdays.remove(w)),
                  ),
              ],
            ),
          ],
          if (_freq == Freq.monthly) ...[
            const SizedBox(height: 8),
            RadioGroup<bool>(
              groupValue: _monthlyByWeekday,
              onChanged: (v) => setState(() => _monthlyByWeekday = v ?? false),
              child: Column(
                children: [
                  RadioListTile<bool>(value: false, title: Text('Setiap bulan pada tanggal ${widget.start.day}')),
                  RadioListTile<bool>(
                    value: true,
                    title: Text(_ordinalLabel(_isLast && _ordinal == -1 ? -1 : _nth)),
                  ),
                ],
              ),
            ),
            if (_monthlyByWeekday && _isLast && _nth == 4)
              SwitchListTile(
                title: const Text('Gunakan "terakhir" bukan "keempat"'),
                value: _ordinal == -1,
                onChanged: (v) => setState(() => _ordinal = v ? -1 : 4),
              ),
          ],
          const Divider(height: 32),
          const Text('Berakhir'),
          RadioGroup<_End>(
            groupValue: _end,
            onChanged: (v) => setState(() => _end = v ?? _end),
            child: Column(
              children: [
                const RadioListTile<_End>(value: _End.never, title: Text('Tidak pernah')),
                RadioListTile<_End>(
                  value: _End.onDate,
                  title: Row(
                    children: [
                      const Text('Pada'),
                      const SizedBox(width: 12),
                      TextButton(onPressed: _end == _End.onDate ? _pickUntil : null, child: Text(fmtDayShort(_untilDate))),
                    ],
                  ),
                ),
                RadioListTile<_End>(
                  value: _End.afterCount,
                  title: Row(
                    children: [
                      const Text('Setelah'),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 56,
                        child: TextField(
                          controller: _countCtl,
                          enabled: _end == _End.afterCount,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          onChanged: (v) => setState(() => _count = (int.tryParse(v) ?? 1).clamp(1, 9999)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Text('kali'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(describeRule(_build(), widget.start), style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }

  String _ordinalLabel(int o) {
    final rule = RecurrenceRule(freq: Freq.monthly, byDay: [ByDay(widget.start.weekday, o)]);
    return describeRule(rule, widget.start);
  }
}
