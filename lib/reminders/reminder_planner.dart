import '../core/format.dart';
import '../data/event_instance.dart';
import 'reminder_platform.dart';

/// ID notifikasi di bawah ini dicadangkan untuk notifikasi uji.
const int kReservedIdLimit = 100;
const int kTestNowId = 1;
const int kTestAlarmId = 2;

int _fnv(Iterable<int> values) {
  var h = 0x811c9dc5;
  for (final v in values) {
    var x = v & 0x7fffffffffffffff;
    for (var i = 0; i < 8; i++) {
      h = ((h ^ (x & 0xff)) * 0x01000193) & 0xffffffff;
      x >>= 8;
    }
  }
  return h;
}

/// ID stabil untuk satu pengingat: sama untuk (baris event, waktu mulai,
/// menit sebelum) yang sama, sehingga sinkronisasi ulang tidak menggandakan.
int reminderIdFor(int eventRowId, DateTime start, int minutes) =>
    (_fnv([eventRowId, start.toUtc().millisecondsSinceEpoch, minutes]) & 0x7fffffff)
        .clamp(kReservedIdLimit, 0x7fffffff);

/// Instan pengingat berbunyi. Event berjam: mulai dikurangi [minutes] (waktu
/// absolut). Event seharian: tengah malam lokal hari itu dikurangi [minutes]
/// pada jam dinding, sehingga "-540" berarti pukul 09.00 pada hari acara.
DateTime fireTimeOf(EventInstance i, int minutes) {
  if (i.allDay) {
    final s = i.start;
    return DateTime(s.year, s.month, s.day, 0, -minutes).toUtc();
  }
  return i.start.subtract(Duration(minutes: minutes)).toUtc();
}

String bodyOf(EventInstance i, int minutes) {
  final parts = <String>[];
  if (i.allDay) {
    // Pengingat seharian bisa berbunyi hari-hari sebelumnya: sebut tanggalnya.
    parts.add('Seharian · ${fmtDayShort(i.firstDay)}');
  } else {
    final time = i.start == i.end ? fmtTime(i.start) : '${fmtTime(i.start)} – ${fmtTime(i.end)}';
    parts.add(minutes >= 24 * 60 ? '${fmtDayShort(i.start)} $time' : time);
  }
  if (i.event.location.isNotEmpty) parts.add(i.event.location);
  return parts.join(' · ');
}

int _hashText(String s) => _fnv(s.codeUnits);

/// Menyusun daftar pengingat yang akan datang, terurut menurut waktu bunyi dan
/// dibatasi [cap] (batas jumlah alarm yang aman di Android).
List<ReminderRequest> planReminders({
  required List<EventInstance> instances,
  required Map<int, List<int>> remindersByEvent,
  required DateTime now,
  required DateTime horizonEnd,
  required int cap,
}) {
  final raw = <({DateTime fire, EventInstance i, int minutes})>[];
  for (final i in instances) {
    final list = remindersByEvent[i.event.id];
    if (list == null) continue;
    for (final m in list.toSet()) {
      final fire = fireTimeOf(i, m);
      if (fire.isAfter(now) && !fire.isAfter(horizonEnd)) raw.add((fire: fire, i: i, minutes: m));
    }
  }
  raw.sort((a, b) {
    final c = a.fire.compareTo(b.fire);
    return c != 0 ? c : a.i.event.id.compareTo(b.i.event.id);
  });

  final used = <int>{};
  final out = <ReminderRequest>[];
  for (final r in raw.take(cap)) {
    var id = reminderIdFor(r.i.event.id, r.i.start, r.minutes);
    while (!used.add(id)) {
      id = id >= 0x7fffffff ? kReservedIdLimit : id + 1;
    }
    final title = r.i.displayTitle;
    final body = bodyOf(r.i, r.minutes);
    out.add(ReminderRequest(
      id: id,
      fireAt: r.fire,
      title: title,
      body: body,
      payload: 'v1|${r.fire.millisecondsSinceEpoch}|${_hashText('$title\n$body')}',
    ));
  }
  return out;
}
