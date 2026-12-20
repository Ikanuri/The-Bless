/// Utilitas tanggal berbasis "waktu dinding" lokal. Semua fungsi aman terhadap
/// perpindahan DST karena memakai konstruktor DateTime(y, m, d + n), bukan
/// penambahan Duration 24 jam.
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Selisih hari kalender antara dua tanggal (b - a), tidak terpengaruh DST.
int daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

/// Awal minggu yang memuat [d]; [firstWeekday] memakai DateTime.monday..sunday.
DateTime startOfWeek(DateTime d, int firstWeekday) {
  final diff = (d.weekday - firstWeekday + 7) % 7;
  return addDays(dateOnly(d), -diff);
}

DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month);

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// Menggabungkan tanggal dari [date] dengan jam dan menit dari [time].
DateTime combine(DateTime date, int hour, int minute) =>
    DateTime(date.year, date.month, date.day, hour, minute);
