import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size;
import 'package:intl/date_symbol_data_local.dart';
import 'package:the_bless/app.dart';
import 'package:the_bless/data/database.dart';
import 'package:the_bless/reminders/android_reminder_platform.dart';
import 'package:the_bless/startup_error.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  // Regresi layar hitam: ikon notifikasi dirujuk lewat NAMA dari Dart, sehingga
  // pemangkas resource build rilis membuangnya, plugin melempar invalid_icon
  // sebelum runApp(), dan aplikasi tidak pernah menggambar apa pun. Tes Dart
  // tidak membangun resource Android, jadi yang dijaga di sini adalah kedua
  // syaratnya: berkas drawable ada, dan dilindungi di res/raw/keep.xml.
  group('resource yang dirujuk lewat nama', () {
    test('ikon notifikasi ada sebagai drawable', () {
      expect(File('android/app/src/main/res/drawable/$kNotificationIcon.xml').existsSync(), isTrue);
    });

    test('ikon notifikasi dilindungi dari pemangkasan di keep.xml', () {
      final keep = File('android/app/src/main/res/raw/keep.xml').readAsStringSync();
      expect(keep, contains('@drawable/$kNotificationIcon'));
    });

    test('nama ikon di Dart cocok dengan yang dipakai plugin', () {
      final src = File('lib/reminders/android_reminder_platform.dart').readAsStringSync();
      expect(src, contains('AndroidInitializationSettings(kNotificationIcon)'));
      expect(src, isNot(contains("AndroidInitializationSettings('")));
    });
  });

  testWidgets('layar galat startup menampilkan pesan dan tidak kosong', (t) async {
    await t.pumpWidget(StartupErrorApp(error: StateError('contoh galat'), stack: StackTrace.current));
    expect(find.text('The Bless gagal dimulai'), findsOneWidget);
    expect(find.textContaining('contoh galat'), findsOneWidget);
  });

  testWidgets('pengingat gagal dimulai: aplikasi tetap terbuka dan alasannya terlihat di Setelan', (t) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(BlessApp(database: db, reminderError: 'PlatformException(invalid_icon)'));
    await t.pumpAndSettle();
    expect(find.text('Kalender'), findsOneWidget); // aplikasi terbuka normal

    await t.tap(find.text('Setelan').last);
    await t.pumpAndSettle();
    expect(find.text('Pengingat tidak aktif'), findsOneWidget);
    expect(find.textContaining('invalid_icon'), findsOneWidget);
  });
}
