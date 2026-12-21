import 'package:flutter/foundation.dart';

import '../../core/date_utils.dart';

enum CalendarViewMode {
  schedule('Jadwal'),
  day('Hari'),
  threeDays('3 hari'),
  week('Minggu'),
  custom('Kustom'),
  month('Bulan');

  const CalendarViewMode(this.label);
  final String label;
}

/// Status tampilan kalender: mode aktif dan tanggal yang sedang difokuskan.
class CalendarController extends ChangeNotifier {
  CalendarController({DateTime? today, this.firstWeekday = DateTime.monday})
      : _focused = dateOnly(today ?? DateTime.now());

  CalendarViewMode _mode = CalendarViewMode.month;
  DateTime _focused;

  /// Hari pertama dalam minggu (DateTime.monday..sunday).
  final int firstWeekday;

  CalendarViewMode get mode => _mode;
  DateTime get focused => _focused;

  void setMode(CalendarViewMode mode) {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
  }

  void setFocused(DateTime day) {
    final d = dateOnly(day);
    if (d == _focused) return;
    _focused = d;
    notifyListeners();
  }

  void goToday() => setFocused(DateTime.now());

  /// Membuka tampilan Hari pada [day].
  void openDay(DateTime day) {
    _focused = dateOnly(day);
    _mode = CalendarViewMode.day;
    notifyListeners();
  }
}
