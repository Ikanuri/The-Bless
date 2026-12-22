import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/date_utils.dart';
import '../../core/event_colors.dart';
import '../../core/format.dart';
import '../../data/event_instance.dart';
import '../../data/database.dart' show Task;
import '../../data/event_repository.dart';
import '../../data/task_repository.dart';
import '../tasks/task_widgets.dart';
import 'event_actions.dart';
import 'layout.dart';
import 'paged_calendar.dart';

const double kHourHeight = 56;
const double _gutterWidth = 48;
const double _taskBlockHeight = 24;
const int _taskMinutes = 30; // lebar waktu yang dipesan sebuah tugas saat menata kolom

/// Tampilan berjam dengan [dayCount] kolom: Hari (1), 2 sampai 6 hari (3 hari, Kustom),
/// atau Minggu (7, selaras hari pertama minggu).
class TimeGridView extends StatefulWidget {
  const TimeGridView({
    super.key,
    required this.repo,
    this.tasks,
    required this.focused,
    required this.firstWeekday,
    required this.dayCount,
    required this.onFocusChanged,
    required this.onOpenDay,
    this.showWeekNumber = true,
    this.rounded = true,
  }) : assert(dayCount >= 1 && dayCount <= 7);

  final EventRepository repo;
  final DateTime focused;
  final int firstWeekday;
  final int dayCount;
  final ValueChanged<DateTime> onFocusChanged;
  final ValueChanged<DateTime> onOpenDay;

  /// Repositori tugas; null = tugas disembunyikan.
  final TaskRepository? tasks;

  /// Lencana nomor minggu di pojok kiri atas.
  final bool showWeekNumber;

  /// Petak membulat per jam (bukan garis) dan blok acara lebih bulat.
  final bool rounded;

  @override
  State<TimeGridView> createState() => _TimeGridViewState();
}

class _TimeGridViewState extends State<TimeGridView> {
  // Posisi gulir vertikal dipakai bersama agar tetap sama saat menggeser halaman.
  late final ValueNotifier<double> _scroll = ValueNotifier<double>(_initialScroll());

  bool get _week => widget.dayCount == 7;

  // Mode 2 sampai 6 hari: halaman bergeser sebanyak jumlah hari, dan halaman
  // awalnya dimulai pada hari yang difokuskan (seperti Google Calendar), bukan
  // pada kelompok tetap. [_anchor] adalah awal halaman tengah ([_mid]).
  static const int _mid = 100000;
  DateTime? _anchor;
  int _epoch = 0;

  int _pageOf(DateTime d) {
    final diff = daysBetween(_anchor!, d);
    return _mid + (diff / widget.dayCount).floor();
  }

  DateTime _pageStart(int i) => addDays(_anchor!, (i - _mid) * widget.dayCount);

  /// Bila fokus tidak jatuh di awal sebuah halaman (mis. tombol "Hari ini"),
  /// mulai ulang halaman dari hari itu.
  void _reanchor({bool force = false}) {
    if (widget.dayCount == 1 || _week) return;
    if (force || _anchor == null || !isSameDay(_pageStart(_pageOf(widget.focused)), widget.focused)) {
      _anchor = dateOnly(widget.focused);
      _epoch++;
    }
  }

  @override
  void initState() {
    super.initState();
    _reanchor();
  }

  @override
  void didUpdateWidget(TimeGridView old) {
    super.didUpdateWidget(old);
    _reanchor(force: old.dayCount != widget.dayCount);
  }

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
          key: ValueKey('week-$i-${widget.firstWeekday}-${widget.tasks != null}'),
          repo: widget.repo,
          tasks: widget.tasks,
          days: [for (var k = 0; k < 7; k++) addDays(base, i * 7 + k)],
          scroll: _scroll,
          onOpenDay: widget.onOpenDay,
          showWeekNumber: widget.showWeekNumber,
          rounded: widget.rounded,
        ),
      );
    }
    if (widget.dayCount > 1) {
      final n = widget.dayCount;
      return PagedCalendar(
        key: ValueKey('multi-$n-$_epoch'),
        focused: widget.focused,
        itemCount: _mid * 2,
        indexOf: _pageOf,
        dateAt: (i, _) => _pageStart(i),
        onFocusChanged: widget.onFocusChanged,
        pageBuilder: (context, i) => _GridPage(
          key: ValueKey('multi-$n-$i-$_epoch-${widget.tasks != null}'),
          repo: widget.repo,
          tasks: widget.tasks,
          days: [for (var k = 0; k < n; k++) addDays(_pageStart(i), k)],
          scroll: _scroll,
          onOpenDay: widget.onOpenDay,
          showWeekNumber: widget.showWeekNumber,
          rounded: widget.rounded,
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
        key: ValueKey('day-$i-${widget.tasks != null}'),
        repo: widget.repo,
        tasks: widget.tasks,
        days: [addDays(base, i)],
        scroll: _scroll,
        onOpenDay: widget.onOpenDay,
        showWeekNumber: widget.showWeekNumber,
        rounded: widget.rounded,
      ),
    );
  }
}

class _GridPage extends StatefulWidget {
  const _GridPage({
    super.key,
    required this.repo,
    required this.tasks,
    required this.days,
    required this.scroll,
    required this.onOpenDay,
    required this.showWeekNumber,
    required this.rounded,
  });

  final EventRepository repo;
  final TaskRepository? tasks;
  final List<DateTime> days;
  final ValueNotifier<double> scroll;
  final ValueChanged<DateTime> onOpenDay;
  final bool showWeekNumber;
  final bool rounded;

  @override
  State<_GridPage> createState() => _GridPageState();
}

class _GridPageState extends State<_GridPage> {
  late final Stream<List<EventInstance>> _stream =
      widget.repo.watchRange(widget.days.first, addDays(widget.days.last, 1));
  late final Stream<List<Task>>? _taskStream =
      widget.tasks?.watchRange(widget.days.first, addDays(widget.days.last, 1));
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
    if (_taskStream == null) return _content(const <Task>[]);
    return StreamBuilder<List<Task>>(
      stream: _taskStream,
      builder: (context, snap) => _content(snap.data ?? const <Task>[]),
    );
  }

  Widget _content(List<Task> loaded) {
    final tasks = widget.tasks == null ? const <Task>[] : loaded;
    List<Task> forDay(DateTime d, {required bool timed}) => [
          for (final t in tasks)
            if (isSameDay(TaskRepository.dateOf(t), d) && (t.dueMinute != null) == timed) t,
        ];
    return StreamBuilder<List<EventInstance>>(
      stream: _stream,
      builder: (context, snap) {
        final all = snap.data ?? const <EventInstance>[];
        final allDay = all.where((i) => i.allDay).toList();
        final bars = layoutWeek(allDay, widget.days.first, days: widget.days.length);
        final lanes = bars.isEmpty ? 0 : bars.map((b) => b.lane).reduce((a, b) => a > b ? a : b) + 1;
        final untimed = [for (final d in widget.days) forDay(d, timed: false)];
        return Column(
          children: [
            _HeaderRow(days: widget.days, onOpenDay: widget.onOpenDay, showWeekNumber: widget.showWeekNumber),
            if (lanes > 0)
              _AllDayRow(bars: bars, lanes: lanes, dayCount: widget.days.length, repo: widget.repo, rounded: widget.rounded),
            if (untimed.any((l) => l.isNotEmpty))
              Padding(
                padding: const EdgeInsets.only(left: _gutterWidth, bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var k = 0; k < widget.days.length; k++)
                      Expanded(
                        child: untimed[k].isEmpty
                            ? const SizedBox.shrink()
                            : TaskDayChip(
                                tasks: untimed[k],
                                day: widget.days[k],
                                repo: widget.tasks!,
                                rounded: widget.rounded,
                              ),
                      ),
                  ],
                ),
              ),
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
                            taskRepo: widget.tasks,
                            tasks: forDay(day, timed: true),
                            positioned: layoutDay(all.where((i) => !i.allDay).toList(), day),
                            now: _now,
                            rounded: widget.rounded,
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
  const _HeaderRow({required this.days, required this.onOpenDay, required this.showWeekNumber});

  final List<DateTime> days;
  final ValueChanged<DateTime> onOpenDay;
  final bool showWeekNumber;

  /// Hari acuan nomor minggu: hari pertama, atau hari ke-4 untuk tampilan 7 hari
  /// supaya tetap benar walau minggu dimulai Minggu atau Sabtu.
  DateTime get _weekRef => days.length == 7 ? days[3] : days.first;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: _gutterWidth,
          height: 56,
          child: showWeekNumber
              ? Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Container(
                      key: const ValueKey('week-number'),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${isoWeekNumber(_weekRef)}',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ),
                )
              : null,
        ),
        for (final d in days)
          Expanded(
            child: InkWell(
              onTap: days.length > 1 ? () => onOpenDay(d) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    Text(fmtWeekdayShort(d),
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 2),
                    Container(
                      width: MediaQuery.textScalerOf(context).scale(30),
                      height: MediaQuery.textScalerOf(context).scale(30),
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
    );
  }
}

class _AllDayRow extends StatelessWidget {
  const _AllDayRow({
    required this.bars,
    required this.lanes,
    required this.dayCount,
    required this.repo,
    required this.rounded,
  });

  final List<WeekBar> bars;
  final int lanes;
  final int dayCount;
  final EventRepository repo;
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    final laneH = MediaQuery.textScalerOf(context).scale(12) + 8; // ikut skala teks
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
                          borderRadius: BorderRadius.circular(rounded ? 8 : 4),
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
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text('${h.toString().padLeft(2, '0')}:00', maxLines: 1, style: style),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.repo,
    required this.taskRepo,
    required this.tasks,
    required this.positioned,
    required this.now,
    required this.rounded,
  });

  final DateTime day;
  final EventRepository repo;
  final TaskRepository? taskRepo;
  final List<Task> tasks;
  final List<PositionedEvent> positioned;
  final DateTime now;
  final bool rounded;

  /// Ketuk petak kosong: bila tugas aktif, tanyakan acara atau tugas.
  Future<void> _createAt(BuildContext context, int minutes) async {
    final start = DateTime(day.year, day.month, day.day, 0, minutes);
    final tr = taskRepo;
    if (tr == null) return createEvent(context, repo, start: start);
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('${fmtDayLong(day)}, ${fmtMinute(minutes)}', style: Theme.of(ctx).textTheme.titleMedium),
              ),
            ),
            ListTile(
              key: const ValueKey('buat-acara'),
              leading: const Icon(Icons.event),
              title: const Text('Acara'),
              onTap: () => Navigator.of(ctx).pop('acara'),
            ),
            ListTile(
              key: const ValueKey('buat-tugas'),
              leading: const Icon(Icons.task_alt),
              title: const Text('Tugas'),
              onTap: () => Navigator.of(ctx).pop('tugas'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 'acara') {
      await createEvent(context, repo, start: start);
    } else {
      await openTaskEditor(context, tr, TaskDraft(date: day, minute: minutes));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tile = Theme.of(context).brightness == Brightness.dark ? scheme.surfaceContainerLowest : scheme.surfaceContainerLow;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        // Acara dan tugas berjam ditata bersama supaya tidak saling menutup.
        final entries = [
          for (final p in positioned) (s: p.startMinute, e: p.endMinute),
          for (final t in tasks) (s: t.dueMinute!, e: (t.dueMinute! + _taskMinutes).clamp(0, 24 * 60)),
        ];
        final cols = assignColumns(entries);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final minutes = (d.localPosition.dy / kHourHeight * 60 ~/ 30) * 30;
                  _createAt(context, minutes);
                },
                child: CustomPaint(
                  painter: rounded ? _TilePainter(tile) : _HourLinesPainter(scheme.outlineVariant),
                ),
              ),
            ),
            for (var k = 0; k < positioned.length; k++)
              Positioned(
                top: positioned[k].startMinute / 60 * kHourHeight,
                height: ((positioned[k].endMinute - positioned[k].startMinute) / 60 * kHourHeight - 1)
                    .clamp(8, 24 * kHourHeight),
                left: w * cols[k].column / cols[k].columns + 1,
                width: w / cols[k].columns - 2,
                child: _Block(positioned: positioned[k], repo: repo, rounded: rounded),
              ),
            if (taskRepo != null)
              for (var k = 0; k < tasks.length; k++)
                Positioned(
                  top: (tasks[k].dueMinute! / 60 * kHourHeight).clamp(0, 24 * kHourHeight - _taskBlockHeight),
                  height: _taskBlockHeight,
                  left: w * cols[positioned.length + k].column / cols[positioned.length + k].columns + 1,
                  width: w / cols[positioned.length + k].columns - 2,
                  child: TaskBlock(task: tasks[k], repo: taskRepo!, rounded: rounded),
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

/// Petak membulat per jam dengan celah kecil, seperti Google Calendar.
class _TilePainter extends CustomPainter {
  _TilePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    const gap = 1.5;
    for (var h = 0; h < 24; h++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(gap, h * kHourHeight + gap, size.width - 2 * gap, kHourHeight - 2 * gap),
          const Radius.circular(8),
        ),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_TilePainter old) => old.color != color;
}

class _Block extends StatelessWidget {
  const _Block({required this.positioned, required this.repo, required this.rounded});

  final PositionedEvent positioned;
  final EventRepository repo;
  final bool rounded;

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
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(rounded ? 8 : 4)),
        clipBehavior: Clip.hardEdge,
        // Satu Text (bukan Column) agar teks besar terpotong, bukan overflow.
        child: Text.rich(
          TextSpan(
            text: i.displayTitle,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg),
            children: [
              if (tall)
                TextSpan(
                  text: '\n${fmtTime(i.start)}',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w400, color: fg.withValues(alpha: 0.85)),
                ),
            ],
          ),
          maxLines: tall ? 3 : 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
