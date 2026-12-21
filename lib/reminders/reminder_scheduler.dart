import 'dart:async';

import 'package:drift/drift.dart';

import '../data/event_repository.dart';
import 'reminder_planner.dart';
import 'reminder_platform.dart';

/// Hasil satu kali sinkronisasi.
class SyncResult {
  const SyncResult({
    required this.scheduled,
    required this.cancelled,
    required this.kept,
    required this.nextFire,
    required this.degraded,
  });

  /// Baru dijadwalkan atau diperbarui.
  final int scheduled;
  final int cancelled;

  /// Sudah benar, dibiarkan.
  final int kept;

  /// Pengingat terdekat yang akan berbunyi; null bila tidak ada.
  final DateTime? nextFire;

  /// Ada pengingat yang terpaksa dijadwalkan tidak tepat waktu (izin alarm
  /// tepat waktu belum diberikan).
  final bool degraded;

  int get total => scheduled + kept;
}

/// Menjaga jadwal notifikasi sistem sama dengan isi database.
///
/// Hanya [cap] pengingat terdekat dalam [horizon] yang dijadwalkan ("jendela
/// bergulir"), karena Android membatasi jumlah alarm. Sinkronisasi dipanggil
/// saat data berubah, saat aplikasi dibuka, dan berkala di latar belakang.
class ReminderScheduler {
  ReminderScheduler({
    required this.repo,
    required this.platform,
    DateTime Function()? clock,
    this.cap = 150,
    this.horizon = const Duration(days: 60),
    this.afterSync,
  }) : _clock = clock ?? DateTime.now;

  final EventRepository repo;
  final ReminderPlatform platform;
  final DateTime Function() _clock;
  final int cap;
  final Duration horizon;

  /// Dipanggil setelah tiap sinkronisasi berhasil (mis. memperbarui widget);
  /// kegagalannya tidak memengaruhi pengingat.
  final Future<void> Function()? afterSync;

  StreamSubscription<Set<TableUpdate>>? _watch;
  Timer? _debounce;
  Future<void> _queue = Future<void>.value();

  /// Sinkronisasi diserialkan: panggilan yang menumpuk berjalan satu per satu.
  Future<SyncResult> sync() {
    final completer = Completer<SyncResult>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await _syncOnce());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<SyncResult> _syncOnce() async {
    final now = _clock();
    final horizonEnd = now.add(horizon);
    // Pengingat bisa sampai seminggu lebih sebelum acara: lebarkan jendela.
    final instances = await repo.watchRange(now, horizonEnd.add(const Duration(days: 8))).first;
    final ids = {for (final i in instances) i.event.id};
    final reminders = await repo.remindersForEvents(ids);
    final plan = planReminders(
      instances: instances,
      remindersByEvent: reminders,
      now: now,
      horizonEnd: horizonEnd,
      cap: cap,
    );

    final pending = {for (final p in await platform.pending()) p.id: p.payload};
    final wanted = {for (final r in plan) r.id};

    var cancelled = 0;
    for (final id in pending.keys) {
      if (id >= kReservedIdLimit && !wanted.contains(id)) {
        await platform.cancel(id);
        cancelled++;
      }
    }

    var scheduled = 0;
    var kept = 0;
    var degraded = false;
    for (final r in plan) {
      if (pending[r.id] == r.payload) {
        kept++;
        continue;
      }
      if (!await platform.schedule(r)) degraded = true;
      scheduled++;
    }
    try {
      await afterSync?.call();
    } catch (_) {}
    return SyncResult(
      scheduled: scheduled,
      cancelled: cancelled,
      kept: kept,
      nextFire: plan.isEmpty ? null : plan.first.fireAt,
      degraded: degraded,
    );
  }

  /// Sinkronisasi awal lalu otomatis setiap kali event/pengingat berubah.
  void start() {
    unawaited(sync().then((_) {}, onError: (_) {}));
    _watch = repo.db
        .tableUpdates(TableUpdateQuery.onAllTables([repo.db.events, repo.db.reminders]))
        .listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 400), () {
        unawaited(sync().then((_) {}, onError: (_) {}));
      });
    });
  }

  Future<void> stop() async {
    _debounce?.cancel();
    await _watch?.cancel();
    _watch = null;
  }
}
