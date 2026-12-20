import '../core/date_utils.dart';
import 'database.dart';

/// Satu kemunculan event pada kalender, dalam waktu dinding lokal.
///
/// Untuk event seharian, [start] dan [end] adalah tanggal murni (tengah
/// malam) dan [end] bersifat eksklusif, sama seperti penyimpanan di database.
/// Pada tahap 3 satu [Event] berulang menghasilkan banyak [EventInstance].
class EventInstance {
  const EventInstance({
    required this.event,
    required this.start,
    required this.end,
  });

  final Event event;
  final DateTime start;
  final DateTime end;

  bool get allDay => event.allDay;

  /// Tanggal pertama yang disentuh event.
  DateTime get firstDay => dateOnly(start);

  /// Tanggal terakhir yang disentuh event. Event yang berakhir tepat tengah
  /// malam tidak dihitung menyentuh hari berikutnya.
  DateTime get lastDay {
    if (!end.isAfter(start)) return firstDay;
    final endDay = dateOnly(end);
    return endDay == end ? addDays(endDay, -1) : endDay;
  }

  bool get isMultiDay => lastDay.isAfter(firstDay);

  bool touches(DateTime day) {
    final d = dateOnly(day);
    return !d.isBefore(firstDay) && !d.isAfter(lastDay);
  }

  String get displayTitle => event.title.trim().isEmpty ? '(Tanpa judul)' : event.title;
}
