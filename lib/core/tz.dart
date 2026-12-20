import 'package:flutter_timezone/flutter_timezone.dart';

/// Nama zona IANA perangkat, dicatat di setiap event baru. Dipakai tahap 3
/// untuk menjabarkan event berulang dengan benar lintas DST.
String localTzid = 'Asia/Jakarta';

Future<void> initLocalTzid() async {
  try {
    final info = await FlutterTimezone.getLocalTimezone();
    if (info.identifier.isNotEmpty) localTzid = info.identifier;
  } catch (_) {
    // Tetap memakai nilai bawaan bila platform tidak mendukung.
  }
}
