import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/date_utils.dart';
import '../../core/format.dart';
import '../../data/event_instance.dart';
import '../../data/event_repository.dart';
import 'day_events_sheet.dart';

/// Tampilan Jadwal: daftar acara per hari, mulai dari awal bulan fokus.
class ScheduleView extends StatefulWidget {
  const ScheduleView({super.key, required this.repo, required this.focused});

  final EventRepository repo;
  final DateTime focused;

  @override
  State<ScheduleView> createState() => _ScheduleViewState();
}

class _ScheduleViewState extends State<ScheduleView> {
  static const int _chunk = 90;
  int _days = _chunk;
  late DateTime _from = startOfMonth(widget.focused);
  late Stream<List<EventInstance>> _stream = _open();

  Stream<List<EventInstance>> _open() => widget.repo.watchRange(_from, addDays(_from, _days));

  @override
  void didUpdateWidget(ScheduleView old) {
    super.didUpdateWidget(old);
    final from = startOfMonth(widget.focused);
    if (from != _from) {
      _from = from;
      _days = _chunk;
      _stream = _open();
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<EventInstance>>(
      stream: _stream,
      builder: (context, snap) {
        final end = addDays(_from, _days);
        final byDay = <DateTime, List<EventInstance>>{};
        for (final i in snap.data ?? const <EventInstance>[]) {
          for (var d = i.firstDay; !d.isAfter(i.lastDay); d = addDays(d, 1)) {
            if (d.isBefore(_from) || !d.isBefore(end)) continue;
            byDay.putIfAbsent(d, () => []).add(i);
          }
        }
        final days = byDay.keys.toList()..sort();
        return ListView.builder(
          itemCount: days.length + 1,
          itemBuilder: (context, index) {
            if (index == days.length) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: days.isEmpty
                      ? const Text('Tidak ada acara pada periode ini')
                      : TextButton(
                          onPressed: () => setState(() {
                            _days += _chunk;
                            _stream = _open();
                          }),
                          child: const Text('Muat lebih banyak'),
                        ),
                ),
              );
            }
            final day = days[index];
            final list = [...byDay[day]!]..sort((a, b) {
                if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
                return a.start.compareTo(b.start);
              });
            return _DaySection(day: day, instances: list, repo: widget.repo);
          },
        );
      },
    );
  }
}

class _DaySection extends StatelessWidget {
  const _DaySection({required this.day, required this.instances, required this.repo});

  final DateTime day;
  final List<EventInstance> instances;
  final EventRepository repo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = isSameDay(day, DateTime.now());
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 64,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: today ? scheme.primary : null),
                  child: Text('${day.day}',
                      style: TextStyle(
                          fontSize: 16, color: today ? scheme.onPrimary : scheme.onSurface)),
                ),
                Text('${fmtWeekdayShort(day)}, ${DateFormat('MMM', 'id_ID').format(day)}',
                    style: Theme.of(context).textTheme.labelSmall),
              ],
            ),
          ),
        ),
        Expanded(
          child: Column(
            children: [for (final i in instances) EventTile(instance: i, repo: repo, day: day)],
          ),
        ),
      ],
    );
  }
}
