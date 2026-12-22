import 'package:material_ui/material_ui.dart';

import '../../core/app_settings.dart';
import '../../core/format.dart';
import '../../data/database.dart';
import '../../data/event_repository.dart';
import '../../data/task_repository.dart';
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
  late final TaskRepository _tasks = TaskRepository(widget.database);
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
    final settings = SettingsScope.of(context);
    final firstWeekday = settings.firstWeekday;

    Widget grid(String key, int days) => TimeGridView(
          key: ValueKey('$key-$days'),
          repo: _repo,
          tasks: settings.showTasks ? _tasks : null,
          focused: _c.focused,
          firstWeekday: firstWeekday,
          dayCount: days,
          onFocusChanged: _c.setFocused,
          onOpenDay: _c.openDay,
          showWeekNumber: settings.showWeekNumbers,
          rounded: settings.roundedGrid,
        );

    switch (_c.mode) {
      case CalendarViewMode.month:
        return MonthView(
          repo: _repo,
          focused: _c.focused,
          firstWeekday: firstWeekday,
          onFocusChanged: _c.setFocused,
        );
      case CalendarViewMode.week:
        return grid('grid-week', 7);
      case CalendarViewMode.day:
        return grid('grid-day', 1);
      case CalendarViewMode.threeDays:
        return grid('grid-days', 3);
      case CalendarViewMode.custom:
        return grid('grid-days', settings.customDays);
      case CalendarViewMode.schedule:
        return ScheduleView(repo: _repo, focused: _c.focused);
    }
  }

  /// Dialog jumlah hari untuk tampilan Kustom; mengaktifkan tampilannya.
  Future<void> _chooseCustomDays() async {
    final settings = SettingsScope.of(context);
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Jumlah hari tampilan kustom'),
        children: [
          for (var n = kMinCustomDays; n <= kMaxCustomDays; n++)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(n),
              child: Row(
                children: [
                  Expanded(child: Text('$n hari')),
                  if (n == settings.customDays) const Icon(Icons.check),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked == null) return;
    await settings.setCustomDays(picked);
    _c.setMode(CalendarViewMode.custom);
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
            IconButton(
              icon: Icon(SettingsScope.of(context).showTasks ? Icons.task_alt : Icons.task_alt_outlined),
              tooltip: SettingsScope.of(context).showTasks ? 'Sembunyikan tugas' : 'Tampilkan tugas',
              onPressed: () {
                final st = SettingsScope.of(context);
                st.setShowTasks(!st.showTasks);
              },
            ),
            IconButton(icon: const Icon(Icons.today), tooltip: 'Hari ini', onPressed: _c.goToday),
            PopupMenuButton<CalendarViewMode>(
              icon: const Icon(Icons.view_agenda_outlined),
              tooltip: 'Tampilan',
              initialValue: _c.mode,
              onSelected: _c.setMode,
              itemBuilder: (_) => [
                for (final m in CalendarViewMode.values)
                  PopupMenuItem<CalendarViewMode>(
                    value: m,
                    child: Text(m == CalendarViewMode.custom
                        ? 'Kustom (${SettingsScope.of(context).customDays} hari)'
                        : m.label),
                  ),
                const PopupMenuDivider(),
                PopupMenuItem<CalendarViewMode>(onTap: _chooseCustomDays, child: const Text('Atur jumlah hari kustom…')),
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
