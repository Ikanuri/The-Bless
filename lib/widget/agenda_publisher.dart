import 'package:android_intent_plus/android_intent.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/event_repository.dart';
import 'agenda_snapshot.dart';

/// Menulis agenda terdekat untuk widget layar utama dan memberi tahu widget
/// agar menggambar ulang. Aman dipanggil dari isolat latar belakang.
class AgendaPublisher {
  AgendaPublisher(this.repo, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final EventRepository repo;
  final DateTime Function() _clock;

  static const String refreshAction = 'com.thebless.app.REFRESH_WIDGET';

  Future<String> publish() async {
    final now = _clock();
    final instances = await repo.watchRange(now.subtract(const Duration(days: 1)), now.add(const Duration(days: 30))).first;
    final json = buildAgendaJson(instances, now);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kAgendaPrefsKey, json);
    try {
      await const AndroidIntent(action: refreshAction, package: 'com.thebless.app').sendBroadcast();
    } catch (_) {
      // Tanpa widget terpasang atau di luar Android: tidak masalah.
    }
    return json;
  }
}
