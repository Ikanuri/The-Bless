import 'package:material_ui/material_ui.dart';

import '../../core/app_settings.dart';
import '../../core/format.dart';
import '../../data/database.dart';
import '../../data/event_repository.dart';
import 'calendar_controller.dart';
import 'event_actions.dart';
import 'month_view.dart';
import 'schedule_view.dart';
import 'time_grid_view.dart';

/// Halaman Kalender: bilah atas (judul, hari ini, mode), tampilan aktif, dan tombol tambah.
class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, required this.database, this.controller});

  final AppDatabase database;
  final CalendarController? controller;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late final EventRepository _repo = EventRepository(widget.database);
  late final CalendarController _c = widget.controller ?? CalendarController();

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _c.focused,
      firstDate: DateTime(2000),
      lastDate: DateTime(2199),
    );
    if (picked != null) _c.setFocused(picked);
  }

  Widget _body() {
    final firstWeekday = SettingsScope.of(context).firstWeekday;
    switch (_c.mode) {
      case CalendarViewMode.month:
        return MonthView(
          repo: _repo,
          focused: _c.focused,
          firstWeekday: firstWeekday,
          onFocusChanged: _c.setFocused,
        );
      case CalendarViewMode.week:
        return TimeGridView(
          key: const ValueKey('grid-week'),
          repo: _repo,
          focused: _c.focused,
          firstWeekday: firstWeekday,
          dayCount: 7,
          onFocusChanged: _c.setFocused,
          onOpenDay: _c.openDay,
        );
      case CalendarViewMode.day:
        return TimeGridView(
          key: const ValueKey('grid-day'),
          repo: _repo,
          focused: _c.focused,
          firstWeekday: firstWeekday,
          dayCount: 1,
          onFocusChanged: _c.setFocused,
          onOpenDay: _c.openDay,
        );
      case CalendarViewMode.schedule:
        return ScheduleView(repo: _repo, focused: _c.focused);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: Text(fmtMonthYear(_c.focused), overflow: TextOverflow.ellipsis)),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
          actions: [
            IconButton(icon: const Icon(Icons.today), tooltip: 'Hari ini', onPressed: _c.goToday),
            PopupMenuButton<CalendarViewMode>(
              icon: const Icon(Icons.view_agenda_outlined),
              tooltip: 'Tampilan',
              initialValue: _c.mode,
              onSelected: _c.setMode,
              itemBuilder: (_) => [
                for (final m in CalendarViewMode.values)
                  PopupMenuItem(value: m, child: Text(m.label)),
              ],
            ),
          ],
        ),
        body: _body(),
        floatingActionButton: FloatingActionButton(
          tooltip: 'Tambah acara',
          onPressed: () => createEvent(context, _repo, day: _c.focused),
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}
