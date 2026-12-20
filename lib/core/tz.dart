import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Nama zona IANA perangkat, dicatat di setiap event baru.
String localTzid = 'Asia/Jakarta';

bool _tzReady = false;

/// Memuat basis data zona waktu (sekali saja).
void ensureTzInitialized() {
  if (_tzReady) return;
  tzdata.initializeTimeZones();
  _tzReady = true;
}

Future<void> initLocalTzid() async {
  ensureTzInitialized();
  try {
    final info = await FlutterTimezone.getLocalTimezone();
    if (info.identifier.isNotEmpty) localTzid = info.identifier;
  } catch (_) {
    // Tetap memakai nilai bawaan bila platform tidak mendukung.
  }
}

/// Lokasi zona untuk [id]; bila tidak dikenal, jatuh ke UTC.
tz.Location locationOf(String id) {
  ensureTzInitialized();
  try {
    return tz.getLocation(id);
  } catch (_) {
    return tz.UTC;
  }
}

/// Waktu dinding "naif" (disimpan sebagai DateTime UTC supaya bebas DST
/// perangkat) dari sebuah instan pada zona [loc].
DateTime wallOf(tz.Location loc, DateTime instant) {
  final t = tz.TZDateTime.from(instant.toUtc(), loc);
  return DateTime.utc(t.year, t.month, t.day, t.hour, t.minute, t.second);
}

/// Instan UTC dari waktu dinding naif [wall] pada zona [loc]. Jam yang tidak
/// ada (lompatan DST) digeser maju, seperti Google Calendar.
DateTime instantOf(tz.Location loc, DateTime wall) {
  final t = tz.TZDateTime(loc, wall.year, wall.month, wall.day, wall.hour, wall.minute, wall.second);
  // Kembalikan DateTime biasa, bukan TZDateTime: toLocal() pada TZDateTime
  // memakai zona lokal paket timezone (bawaannya UTC), bukan zona perangkat.
  return DateTime.fromMicrosecondsSinceEpoch(t.microsecondsSinceEpoch, isUtc: true);
}
