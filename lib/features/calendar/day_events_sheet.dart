import 'package:material_ui/material_ui.dart';

import '../../core/event_colors.dart';
import '../../core/format.dart';
import '../../data/event_instance.dart';
import '../../data/event_repository.dart';
import 'event_actions.dart';

/// Daftar acara pada satu hari, dibuka dengan mengetuk tanggal di tampilan Bulan.
class DayEventsSheet extends StatelessWidget {
  const DayEventsSheet({super.key, required this.repo, required this.day, required this.instances});

  final EventRepository repo;
  final DateTime day;
  final List<EventInstance> instances;

  @override
  Widget build(BuildContext context) {
    final sorted = [...instances]..sort((a, b) {
        if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
        return a.start.compareTo(b.start);
      });
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(fmtDayLong(day), style: Theme.of(context).textTheme.titleMedium),
              trailing: IconButton(
                icon: const Icon(Icons.add),
                tooltip: 'Tambah acara',
                onPressed: () {
                  final parent = Navigator.of(context);
                  final ctx = parent.context;
                  parent.pop();
                  createEvent(ctx, repo, day: day);
                },
              ),
            ),
            if (sorted.isEmpty)
              const Padding(padding: EdgeInsets.all(24), child: Text('Tidak ada acara'))
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [for (final i in sorted) EventTile(instance: i, repo: repo, day: day)],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Baris acara: titik warna, judul, dan jam.
class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.instance, required this.repo, this.day});

  final EventInstance instance;
  final EventRepository repo;
  final DateTime? day;

  @override
  Widget build(BuildContext context) {
    final i = instance;
    final String time;
    if (i.allDay) {
      time = 'Seharian';
    } else if (i.start == i.end) {
      time = fmtTime(i.start);
    } else {
      time = '${fmtTime(i.start)} – ${fmtTime(i.end)}';
    }
    return ListTile(
      leading: CircleAvatar(radius: 8, backgroundColor: colorFromValue(i.event.colorValue)),
      title: Text(i.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(i.event.location.isEmpty ? time : '$time · ${i.event.location}'),
      onTap: () {
        final navigator = Navigator.of(context);
        final inSheet = navigator.canPop() && ModalRoute.of(context) is! PageRoute;
        if (inSheet) navigator.pop();
        openEvent(navigator.context, repo, i);
      },
    );
  }
}
