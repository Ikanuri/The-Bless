import 'package:material_ui/material_ui.dart';

import '../../core/date_utils.dart';
import '../../core/event_colors.dart';
import '../../core/format.dart';
import '../../data/event_instance.dart';
import '../../data/event_repository.dart';
import 'day_events_sheet.dart';
import 'event_actions.dart';
import 'layout.dart';
import 'paged_calendar.dart';

const double _dayHeaderHeight = 26;
const double _laneHeight = 17;

int monthIndexOf(DateTime d) => (d.year - 2000) * 12 + d.month - 1;

/// Tampilan Bulan: kisi minggu, dengan bar acara yang menyambung antar hari.
class MonthView extends StatelessWidget {
  const MonthView({
    super.key,
    required this.repo,
    required this.focused,
    required this.firstWeekday,
    required this.onFocusChanged,
  });

  final EventRepository repo;
  final DateTime focused;
  final int firstWeekday;
  final ValueChanged<DateTime> onFocusChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final start = startOfWeek(DateTime(2026, 12, 21), firstWeekday);
    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    fmtWeekdayShort(addDays(start, i)),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: PagedCalendar(
            focused: focused,
            itemCount: 12 * 200,
            indexOf: monthIndexOf,
            dateAt: (i, current) {
              final y = 2000 + i ~/ 12;
              final m = i % 12 + 1;
              return DateTime(y, m, current.day.clamp(1, daysInMonth(y, m)));
            },
            onFocusChanged: onFocusChanged,
            pageBuilder: (context, i) => _MonthPage(
              key: ValueKey('month-$i-$firstWeekday'),
              repo: repo,
              month: DateTime(2000 + i ~/ 12, i % 12 + 1),
              firstWeekday: firstWeekday,
            ),
          ),
        ),
      ],
    );
  }
}

class _MonthPage extends StatefulWidget {
  const _MonthPage({super.key, required this.repo, required this.month, required this.firstWeekday});

  final EventRepository repo;
  final DateTime month;
  final int firstWeekday;

  @override
  State<_MonthPage> createState() => _MonthPageState();
}

class _MonthPageState extends State<_MonthPage> {
  late final DateTime gridStart = startOfWeek(widget.month, widget.firstWeekday);
  late final int weeks = (daysBetween(gridStart, DateTime(widget.month.year, widget.month.month + 1, 0)) ~/ 7) + 1;
  late final Stream<List<EventInstance>> stream = widget.repo.watchRange(gridStart, addDays(gridStart, weeks * 7));

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<EventInstance>>(
      stream: stream,
      builder: (context, snap) {
        final all = snap.data ?? const <EventInstance>[];
        return LayoutBuilder(
          builder: (context, c) {
            final rowH = c.maxHeight / weeks;
            return Column(
              children: [
                for (var w = 0; w < weeks; w++)
                  SizedBox(
                    height: rowH,
                    child: _WeekRow(
                      repo: widget.repo,
                      weekStart: addDays(gridStart, w * 7),
                      month: widget.month,
                      instances: all,
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _WeekRow extends StatelessWidget {
  const _WeekRow({required this.repo, required this.weekStart, required this.month, required this.instances});

  final EventRepository repo;
  final DateTime weekStart;
  final DateTime month;
  final List<EventInstance> instances;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bars = layoutWeek(instances, weekStart);
    return LayoutBuilder(
      builder: (context, c) {
        final colW = c.maxWidth / 7;
        final maxLanes = ((c.maxHeight - _dayHeaderHeight) / _laneHeight).floor().clamp(0, 99);
        final hidden = List<int>.filled(7, 0);
        for (final b in bars) {
          if (b.lane >= maxLanes) {
            for (var col = b.startCol; col <= b.endCol; col++) {
              hidden[col]++;
            }
          }
        }
        return Stack(
          children: [
            Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: _DayCell(
                      day: addDays(weekStart, col),
                      inMonth: addDays(weekStart, col).month == month.month,
                      hiddenCount: hidden[col],
                      onTap: () => _openDay(context, addDays(weekStart, col)),
                    ),
                  ),
              ],
            ),
            for (final b in bars)
              if (b.lane < maxLanes)
                Positioned(
                  left: b.startCol * colW + 1,
                  width: (b.endCol - b.startCol + 1) * colW - 2,
                  top: _dayHeaderHeight + b.lane * _laneHeight,
                  height: _laneHeight - 1,
                  child: _Bar(bar: b, onTap: () => openEvent(context, repo, b.instance)),
                ),
            IgnorePointer(
              child: CustomPaint(
                size: Size(c.maxWidth, c.maxHeight),
                painter: _GridPainter(scheme.outlineVariant),
              ),
            ),
          ],
        );
      },
    );
  }

  void _openDay(BuildContext context, DateTime day) {
    final list = instances.where((i) => i.touches(day)).toList();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DayEventsSheet(repo: repo, day: day, instances: list),
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 0.5;
    canvas.drawLine(Offset.zero, Offset(size.width, 0), p);
    for (var i = 1; i < 7; i++) {
      final x = size.width / 7 * i;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.color != color;
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.inMonth, required this.hiddenCount, required this.onTap});

  final DateTime day;
  final bool inMonth;
  final int hiddenCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = isSameDay(day, DateTime.now());
    return InkWell(
      onTap: onTap,
      child: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: _dayHeaderHeight,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: today ? scheme.primary : null),
                child: Text(
                  '${day.day}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: today ? FontWeight.bold : FontWeight.normal,
                    color: today
                        ? scheme.onPrimary
                        : inMonth
                            ? scheme.onSurface
                            : scheme.onSurface.withValues(alpha: 0.4),
                  ),
                ),
              ),
              if (hiddenCount > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: Text('+$hiddenCount',
                      style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.bar, required this.onTap});

  final WeekBar bar;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final i = bar.instance;
    final color = colorFromValue(i.event.colorValue);
    final filled = i.allDay || i.isMultiDay;
    final scheme = Theme.of(context).colorScheme;
    final radius = Radius.circular(4);
    final text = Text(
      i.displayTitle,
      maxLines: 1,
      overflow: TextOverflow.clip,
      softWrap: false,
      style: TextStyle(fontSize: 11, color: filled ? onEventColor(color) : scheme.onSurface),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        alignment: Alignment.centerLeft,
        decoration: filled
            ? BoxDecoration(
                color: color,
                borderRadius: BorderRadius.horizontal(
                  left: bar.continuesLeft ? Radius.zero : radius,
                  right: bar.continuesRight ? Radius.zero : radius,
                ),
              )
            : null,
        child: filled
            ? text
            : Row(
                children: [
                  Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                  const SizedBox(width: 3),
                  Expanded(child: text),
                ],
              ),
      ),
    );
  }
}
