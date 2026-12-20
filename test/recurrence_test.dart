import 'package:flutter_test/flutter_test.dart';
import 'package:the_bless/core/recurrence.dart';
import 'package:the_bless/core/tz.dart';

DateTime d(int y, int m, int day, [int h = 9, int mi = 0]) => DateTime.utc(y, m, day, h, mi);

RecurrenceRule r(String s) => RecurrenceRule.tryParse(s)!;

List<DateTime> take(String rule, DateTime start, int n, {DateTime? notBefore}) =>
    r(rule).occurrences(start, notBefore: notBefore).take(n).toList();

void main() {
  group('ekspansi', () {
    test('harian dengan INTERVAL dan COUNT', () {
      expect(take('FREQ=DAILY;INTERVAL=2;COUNT=4', d(2026, 12, 30), 99),
          [d(2026, 12, 30), d(2027, 1, 1), d(2027, 1, 3), d(2027, 1, 5)]);
    });

    test('mingguan Senin/Rabu/Jumat', () {
      expect(take('FREQ=WEEKLY;BYDAY=MO,WE,FR;COUNT=5', d(2026, 12, 21), 99),
          [d(2026, 12, 21), d(2026, 12, 23), d(2026, 12, 25), d(2026, 12, 28), d(2026, 12, 30)]);
    });

    test('contoh RFC 5545: tiap 2 minggu, WKST=MO vs WKST=SU', () {
      final start = d(1997, 8, 5);
      expect(take('FREQ=WEEKLY;INTERVAL=2;COUNT=4;BYDAY=TU,SU;WKST=MO', start, 99),
          [d(1997, 8, 5), d(1997, 8, 10), d(1997, 8, 19), d(1997, 8, 24)]);
      expect(take('FREQ=WEEKLY;INTERVAL=2;COUNT=4;BYDAY=TU,SU;WKST=SU', start, 99),
          [d(1997, 8, 5), d(1997, 8, 17), d(1997, 8, 19), d(1997, 8, 31)]);
    });

    test('tiap 2 minggu Senin & Kamis melewati pergantian tahun', () {
      expect(take('FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH', d(2026, 12, 21), 6),
          [d(2026, 12, 21), d(2026, 12, 24), d(2027, 1, 4), d(2027, 1, 7), d(2027, 1, 18), d(2027, 1, 21)]);
    });

    test('bulanan tanggal 31 melewati bulan yang lebih pendek', () {
      expect(take('FREQ=MONTHLY;BYMONTHDAY=31', d(2027, 1, 31), 4),
          [d(2027, 1, 31), d(2027, 3, 31), d(2027, 5, 31), d(2027, 7, 31)]);
    });

    test('bulanan hari terakhir (BYMONTHDAY=-1)', () {
      expect(take('FREQ=MONTHLY;BYMONTHDAY=-1', d(2027, 1, 31), 4),
          [d(2027, 1, 31), d(2027, 2, 28), d(2027, 3, 31), d(2027, 4, 30)]);
    });

    test('bulanan Senin kedua dan Jumat terakhir', () {
      expect(take('FREQ=MONTHLY;BYDAY=2MO', d(2027, 1, 11), 3), [d(2027, 1, 11), d(2027, 2, 8), d(2027, 3, 8)]);
      expect(take('FREQ=MONTHLY;BYDAY=-1FR', d(2027, 1, 29), 3), [d(2027, 1, 29), d(2027, 2, 26), d(2027, 3, 26)]);
    });

    test('hari kerja terakhir tiap bulan (BYSETPOS=-1)', () {
      expect(take('FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1', d(2027, 1, 29), 3),
          [d(2027, 1, 29), d(2027, 2, 26), d(2027, 3, 31)]);
    });

    test('tahunan 29 Februari hanya di tahun kabisat', () {
      expect(take('FREQ=YEARLY', d(2028, 2, 29), 3), [d(2028, 2, 29), d(2032, 2, 29), d(2036, 2, 29)]);
    });

    test('tahunan dengan BYMONTH dan BYMONTHDAY', () {
      expect(take('FREQ=YEARLY;BYMONTH=12;BYMONTHDAY=25', d(2026, 12, 25), 3),
          [d(2026, 12, 25), d(2027, 12, 25), d(2028, 12, 25)]);
    });

    test('DTSTART yang tidak cocok dengan aturan tetap kemunculan pertama', () {
      // 22 Des 2026 = Selasa, aturan Senin.
      expect(take('FREQ=WEEKLY;BYDAY=MO;COUNT=3', d(2026, 12, 22), 99),
          [d(2026, 12, 22), d(2026, 12, 28), d(2027, 1, 4)]);
    });

    test('COUNT tetap dihitung dari awal walau notBefore jauh di depan', () {
      final all = take('FREQ=DAILY;COUNT=10', d(2026, 12, 20), 99);
      expect(all, hasLength(10));
      final late = take('FREQ=DAILY;COUNT=10', d(2026, 12, 20), 99, notBefore: d(2026, 12, 27));
      expect(late, [d(2026, 12, 27), d(2026, 12, 28), d(2026, 12, 29)]);
    });

    test('lompat-maju (notBefore) sama persis dengan penyaringan penuh', () {
      final start = d(2000, 1, 3);
      for (final rule in [
        'FREQ=DAILY;INTERVAL=3',
        'FREQ=WEEKLY;INTERVAL=3;BYDAY=MO,TH',
        'FREQ=MONTHLY;BYMONTHDAY=31',
        'FREQ=MONTHLY;BYDAY=2MO;INTERVAL=2',
        'FREQ=YEARLY;INTERVAL=4;BYMONTH=2;BYMONTHDAY=29',
      ]) {
        final from = d(2090, 1, 1, 0);
        final to = d(2092, 6, 1, 0);
        final full = r(rule)
            .occurrences(start)
            .takeWhile((o) => o.isBefore(to))
            .where((o) => !o.isBefore(from))
            .toList();
        final jumped = r(rule).occurrences(start, notBefore: from).takeWhile((o) => o.isBefore(to)).toList();
        expect(jumped, full, reason: rule);
      }
    });

    test('aturan mustahil berhenti, tidak berputar selamanya', () {
      expect(take('FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=30', d(2027, 2, 28), 5), [d(2027, 2, 28)]);
    });
  });

  group('teks RRULE', () {
    test('baca dan tulis bolak-balik', () {
      for (final s in [
        'FREQ=DAILY',
        'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH',
        'FREQ=MONTHLY;BYDAY=-1FR',
        'FREQ=MONTHLY;BYMONTHDAY=1,15',
        'FREQ=YEARLY;BYMONTH=12;BYMONTHDAY=25',
        'FREQ=WEEKLY;COUNT=10;BYDAY=TU,SU;WKST=SU',
        'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1',
      ]) {
        expect(r(s).toString(), s);
      }
    });

    test('UNTIL: tanggal dan instan UTC', () {
      final a = r('RRULE:FREQ=DAILY;UNTIL=20261231');
      expect(a.untilIsDate, isTrue);
      expect(a.until, DateTime.utc(2026, 12, 31));
      expect(a.toString(), 'FREQ=DAILY;UNTIL=20261231');
      final b = r('FREQ=DAILY;UNTIL=20261231T165959Z');
      expect(b.untilIsDate, isFalse);
      expect(b.until, DateTime.utc(2026, 12, 31, 16, 59, 59));
      expect(b.toString(), 'FREQ=DAILY;UNTIL=20261231T165959Z');
    });

    test('bagian yang tidak didukung ditolak, bukan salah ditafsirkan', () {
      expect(RecurrenceRule.tryParse('FREQ=HOURLY'), isNull);
      expect(RecurrenceRule.tryParse('FREQ=YEARLY;BYWEEKNO=20'), isNull);
      expect(RecurrenceRule.tryParse('FREQ=DAILY;INTERVAL=0'), isNull);
      expect(RecurrenceRule.tryParse('bukan rrule'), isNull);
    });
  });

  group('deskripsi dan pilihan', () {
    final senin = DateTime(2026, 12, 21);

    test('kalimat Indonesia', () {
      expect(describeRule(r('FREQ=DAILY'), senin), 'Setiap hari');
      expect(describeRule(r('FREQ=WEEKLY;BYDAY=MO'), senin), 'Setiap minggu pada Senin');
      expect(describeRule(r('FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE'), senin), 'Setiap 2 minggu pada Senin, Rabu');
      expect(describeRule(r('FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR'), senin), 'Setiap hari kerja');
      expect(describeRule(r('FREQ=MONTHLY;BYMONTHDAY=21'), senin), 'Setiap bulan pada tanggal 21');
      expect(describeRule(r('FREQ=MONTHLY;BYDAY=3MO'), senin), 'Setiap bulan pada hari Senin ketiga');
      expect(describeRule(r('FREQ=MONTHLY;BYDAY=-1FR'), senin), 'Setiap bulan pada hari Jumat terakhir');
      expect(describeRule(r('FREQ=YEARLY;BYMONTH=12;BYMONTHDAY=21'), senin), 'Setiap tahun pada 21 Desember');
      expect(describeRule(r('FREQ=DAILY;COUNT=5'), senin), 'Setiap hari, 5 kali');
      expect(describeRule(r('FREQ=DAILY;UNTIL=20271231'), senin), 'Setiap hari, sampai 31 Des 2027');
    });

    test('pilihan siap pakai untuk Senin 21 Desember 2026', () {
      final labels = presetRules(senin).map((p) => p == null ? 'Tidak berulang' : describeRule(p, senin)).toList();
      expect(labels, [
        'Tidak berulang',
        'Setiap hari',
        'Setiap minggu pada Senin',
        'Setiap bulan pada tanggal 21',
        'Setiap bulan pada hari Senin ketiga',
        'Setiap tahun pada 21 Desember',
        'Setiap hari kerja',
      ]);
    });

    test('hari terakhir dalam bulan menawarkan "terakhir"', () {
      // 28 Des 2026 = Senin terakhir sekaligus keempat.
      final labels = presetRules(DateTime(2026, 12, 28)).whereType<RecurrenceRule>().map((p) => describeRule(p, DateTime(2026, 12, 28)));
      expect(labels, contains('Setiap bulan pada hari Senin keempat'));
      expect(labels, contains('Setiap bulan pada hari Senin terakhir'));
    });

    test('rebaseRule memindahkan jangkar mengikuti tanggal baru', () {
      final sen = DateTime(2026, 12, 21);
      final sel = DateTime(2026, 12, 22);
      expect(rebaseRule(r('FREQ=WEEKLY;BYDAY=MO'), sen, sel).toString(), 'FREQ=WEEKLY;BYDAY=TU');
      expect(rebaseRule(r('FREQ=MONTHLY;BYMONTHDAY=21'), sen, sel).toString(), 'FREQ=MONTHLY;BYMONTHDAY=22');
      expect(rebaseRule(r('FREQ=MONTHLY;BYDAY=3MO'), sen, sel).toString(), 'FREQ=MONTHLY;BYDAY=4TU');
      expect(rebaseRule(r('FREQ=YEARLY;BYMONTH=12;BYMONTHDAY=21'), sen, DateTime(2027, 1, 5)).toString(),
          'FREQ=YEARLY;BYMONTH=1;BYMONTHDAY=5');
      // Aturan yang bukan jangkar tanggal lama dibiarkan.
      expect(rebaseRule(r('FREQ=WEEKLY;BYDAY=MO,WE'), sen, sel).toString(), 'FREQ=WEEKLY;BYDAY=MO,WE');
    });
  });

  group('zona waktu', () {
    test('09:00 WIB = 02:00 UTC; 09:00 New York bergeser saat DST', () {
      final jkt = locationOf('Asia/Jakarta');
      expect(instantOf(jkt, d(2026, 12, 21, 9)), d(2026, 12, 21, 2));
      expect(wallOf(jkt, d(2026, 12, 21, 2)), d(2026, 12, 21, 9));

      final ny = locationOf('America/New_York');
      expect(instantOf(ny, d(2027, 3, 13, 9)), d(2027, 3, 13, 14)); // EST (UTC-5)
      expect(instantOf(ny, d(2027, 3, 15, 9)), d(2027, 3, 15, 13)); // EDT (UTC-4)
    });

    test('jam yang tidak ada saat lompatan DST digeser maju', () {
      final ny = locationOf('America/New_York');
      // 14 Mar 2027 02:30 tidak ada di New York (02:00 -> 03:00).
      expect(wallOf(ny, instantOf(ny, d(2027, 3, 14, 2, 30))).hour, 3);
    });

    test('zona tak dikenal jatuh ke UTC', () {
      expect(locationOf('Mars/Olympus').timeZone(0).offset, Duration.zero);
      expect(locationOf('Mars/Olympus').name, isNot('Asia/Jakarta'));
    });
  });
}
