import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../io/file_gateway.dart';
import '../calendar/calendar_page.dart';
import '../notes/notes_page.dart';
import '../settings/settings_page.dart';
import '../tasks/tasks_page.dart';

/// Kerangka navigasi empat tab: Kalender, Tugas, Catatan, Setelan.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.database, this.files = const SystemFileGateway()});

  final AppDatabase database;
  final FileGateway files;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      CalendarPage(database: widget.database),
      TasksPage(database: widget.database),
      NotesPage(database: widget.database),
      SettingsPage(database: widget.database, files: widget.files),
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Kalender',
          ),
          NavigationDestination(
            icon: Icon(Icons.task_alt_outlined),
            selectedIcon: Icon(Icons.task_alt),
            label: 'Tugas',
          ),
          NavigationDestination(
            icon: Icon(Icons.sticky_note_2_outlined),
            selectedIcon: Icon(Icons.sticky_note_2),
            label: 'Catatan',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Setelan',
          ),
        ],
      ),
    );
  }
}
