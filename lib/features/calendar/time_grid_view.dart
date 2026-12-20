import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/date_utils.dart';
import '../../core/event_colors.dart';
import '../../core/format.dart';
import '../../data/event_instance.dart';
import '../../data/event_repository.dart';
import 'event_actions.dart';
import 'layout.dart';
import 'paged_calendar.dart';

const double kHourHeight = 56;
const double _gutterWidth = 48;

/// Tampilan Minggu (7 kolom) atau Hari (1 kolom) dengan grid jam.
class TimeGridView extends StatefulWidget {
  const TimeGridView({
    super.key,
    required this.repo,
    required this.focused,
    required this.firstWeekday,
    required this.dayCount,
    required this.onFocusChanged,
    required this.onOpenDay,
  }) : assert(dayCount == 1 || dayCount == 7);

  final EventRepository repo;
  final DateTime focused;
  final int firstWeekday;
  final int dayCount;
  final ValueChanged<DateTime> onFocusChanged;
  final ValueChanged<DateTime> onOpenDay;

  @override
  State<TimeGridView> createState() => _TimeGridViewState();
}

class _TimeGridViewState extends State<TimeGridView> {
  // Posisi gulir vertikal dipakai bersama agar tetap sama saat menggeser halaman.
  late final ValueNotifier<double> _scroll = ValueNotifier<double>(_initialScroll());

  bool get _week => widget.dayCount == 7;

  double _initialScroll() {
    final now = DateTime.now();
    final hour = isSameDay(widget.focused, now) ? (now.hour - 1).clamp(0, 16) : 7;
    return hour * kHourHeight;
  }

  DateTime get _weekBase => startOfWeek(DateTime(2000, 1, 1), widget.firstWeekday);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_week) {
      final base = _weekBase;
      return PagedCalendar(
        focused: widget.focused,
        itemCount: 52 * 200 + 8,
        indexOf: (d) => daysBetween(base, startOfWeek(d, widget.firstWeekday)) ~/ 7,
        dateAt: (i, current) {
          final offset = daysBetween(startOfWeek(current, widget.firstWeekday), current);
          return addDays(base, i * 7 + offset);
        },
        onFocusChanged: widget.onFocusChanged,
        pageBuilder: (context, i) => _GridPage(
          key: ValueKey('week-$i-${widget.firstWeekday}'),
          repo: widget.repo,
          days: [for (var k = 0; k < 7; k++) addDays(base, i * 7 + k)],
          scroll: _scroll,
          onOpenDay: widget.onOpenDay,
        ),
      );
    }
    final base = DateTime(2000);
    return PagedCalendar(
      focused: widget.focused,
      itemCount: 365 * 200,
      indexOf: (d) => daysBetween(base, d),
      dateAt: (i, _) => addDays(base, i),
      onFocusChanged: widget.onFocusChanged,
      pageBuilder: (context, i) => _GridPage(
        key: ValueKey('day-$i'),
        repo: widget.repo,
        days: [addDays(base, i)],
        scroll: _scroll,
        onOpenDay: widget.onOpenDay,
      ),
    );
  }
}

class _GridPage extends StatefulWidget {
  const _GridPage({
    super.key,
    required this.repo,
    required this.days,
    required this.scroll,
    required this.onOpenDay,
  });

  final EventRepository repo;
  final List<DateTime> days;
  final ValueNotifier<double> scroll;
  final ValueChanged<DateTime> onOpenDay;

  @override
  State<_GridPage> createState() => _GridPageState();
}

class _GridPageState extends State<_GridPage> {
  late final Stream<List<EventInstance>> _stream =
      widget.repo.watchRange(widget.days.first, addDays(widget.days.last, 1));
  late final ScrollController _controller = ScrollController(initialScrollOffset: widget.scroll.value)
    ..addListener(() {
      if (_controller.hasClients) widget.scroll.value = _controller.offset;
    });
  Timer? _clock;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    if (widget.days.any((d) => isSameDay(d, _now))) {
      _clock = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<EventInstance>>(
      stream: _stream,
      builder: (context, snap) {
        final all = snap.data ?? const <EventInstance>[];
        final allDay = all.where((i) => i.allDay).toList();
        final bars = layoutWeek(allDay, widget.days.first, days: widget.days.length);
        final lanes = bars.isEmpty ? 0 : bars.map((b) => b.lane).reduce((a, b) => a > b ? a : b) + 1;
        return Column(
          children: [
            _HeaderRow(days: widget.days, onOpenDay: widget.onOpenDay),
            if (lanes > 0) _AllDayRow(bars: bars, lanes: lanes, dayCount: widget.days.length, repo: widget.repo),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                controller: _controller,
                child: SizedBox(
                  height: 24 * kHourHeight,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _HourGutter(),
                      for (final day in widget.days)
                        Expanded(
                          child: _DayColumn(
                            day: day,
                            repo: widget.repo,
                            positioned: layoutDay(all.where((i) => !i.allDay).toList(), day),
                            now: _now,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.days, required this.onOpenDay});

  final List<DateTime> days;
  final ValueChanged<DateTime> onOpenDay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: _gutterWidth),
      child: Row(
        children: [
          for (final d in days)
            Expanded(
              child: InkWell(
                onTap: days.length > 1 ? () => onOpenDay(d) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      Text(fmtWeekdayShort(d),
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 2),
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSameDay(d, DateTime.now()) ? scheme.primary : null,
                        ),
                        child: Text(
                          '${d.day}',
                          style: TextStyle(
                            fontSize: 15,
                            color: isSameDay(d, DateTime.now()) ? scheme.onPrimary : scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AllDayRow extends StatelessWidget {
  const _AllDayRow({required this.bars, required this.lanes, required this.dayCount, required this.repo});

  final List<WeekBar> bars;
  final int lanes;
  final int dayCount;
  final EventRepository repo;

  @override
  Widget build(BuildContext context) {
    const laneH = 20.0;
    return Padding(
      padding: const EdgeInsets.only(left: _gutterWidth, bottom: 4),
      child: LayoutBuilder(
        builder: (context, c) {
          final colW = c.maxWidth / dayCount;
          return SizedBox(
            height: lanes * laneH,
            child: Stack(
              children: [
                for (final b in bars)
                  Positioned(
                    left: b.startCol * colW + 1,
                    width: (b.endCol - b.startCol + 1) * colW - 2,
                    top: b.lane * laneH,
                    height: laneH - 2,
                    child: GestureDetector(
                      onTap: () => openEvent(context, repo, b.instance),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          color: colorFromValue(b.instance.event.colorValue),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          b.instance.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: onEventColor(colorFromValue(b.instance.event.colorValue)),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _HourGutter extends StatelessWidget {
  const _HourGutter();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context)
        .textTheme
        .labelSmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SizedBox(
      width: _gutterWidth,
      child: Stack(
        children: [
          for (var h = 1; h < 24; h++)
            Positioned(
              top: h * kHourHeight - 7,
              left: 0,
              right: 6,
              child: Text('${h.toString().padLeft(2, '0')}:00', textAlign: TextAlign.right, style: style),
            ),
        ],
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({required this.day, required this.repo, required this.positioned, required this.now});

  final DateTime day;
  final EventRepository repo;
  final List<PositionedEvent> positioned;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final minutes = (d.localPosition.dy / kHourHeight * 60 ~/ 30) * 30;
                  createEvent(context, repo, start: DateTime(day.year, day.month, day.day, 0, minutes));
                },
                child: CustomPaint(painter: _HourLinesPainter(scheme.outlineVariant)),
              ),
            ),
            for (final p in positioned)
              Positioned(
                top: p.startMinute / 60 * kHourHeight,
                height: ((p.endMinute - p.startMinute) / 60 * kHourHeight - 1).clamp(8, 24 * kHourHeight),
                left: w * p.column / p.columns + 1,
                width: w / p.columns - 2,
                child: _Block(positioned: p, repo: repo),
              ),
            if (isSameDay(day, now))
              Positioned(
                top: (now.hour * 60 + now.minute) / 60 * kHourHeight - 4,
                left: -4,
                right: 0,
                child: IgnorePointer(
                  child: Row(
                    children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: scheme.error, shape: BoxShape.circle)),
                      Expanded(child: Container(height: 2, color: scheme.error)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _HourLinesPainter extends CustomPainter {
  _HourLinesPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 0.5;
    for (var h = 0; h <= 24; h++) {
      canvas.drawLine(Offset(0, h * kHourHeight), Offset(size.width, h * kHourHeight), p);
    }
    canvas.drawLine(Offset.zero, Offset(0, size.height), p);
  }

  @override
  bool shouldRepaint(_HourLinesPainter old) => old.color != color;
}

class _Block extends StatelessWidget {
  const _Block({required this.positioned, required this.repo});

  final PositionedEvent positioned;
  final EventRepository repo;

  @override
  Widget build(BuildContext context) {
    final i = positioned.instance;
    final color = colorFromValue(i.event.colorValue);
    final fg = onEventColor(color);
    final tall = positioned.endMinute - positioned.startMinute >= 40;
    return GestureDetector(
      onTap: () => openEvent(context, repo, i),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
        clipBehavior: Clip.hardEdge,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(i.displayTitle,
                maxLines: tall ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg)),
            if (tall)
              Text(fmtTime(i.start),
                  maxLines: 1, style: TextStyle(fontSize: 10, color: fg.withValues(alpha: 0.85))),
          ],
        ),
      ),
    );
  }
}
