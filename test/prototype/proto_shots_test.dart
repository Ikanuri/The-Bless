@Tags(['prototype'])
library;

// Harness potret prototipe: widget STATIS (tanpa provider/DB) dgn tema & font ASLI, lebar 360 dp.
// Jalankan: PROTO_OUT=<dir> flutter test test/prototype/proto_shots_test.dart [--plain-name nama]
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/services.dart' show FontLoader;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:the_bless/core/theme.dart';
import 'package:the_bless/data/database.dart';
import 'package:the_bless/features/settings/settings_page.dart';
import 'package:intl/date_symbol_data_local.dart';

final _out = Platform.environment['PROTO_OUT'] ?? 'build/proto_shots';
final _key = GlobalKey();
Future<ByteData> _f(String p) async => ByteData.view(Uint8List.fromList(await File(p).readAsBytes()).buffer);

Future<void> _loadFonts() async {
  final mat = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  await (FontLoader('MaterialIcons')..addFont(_f('$mat/MaterialIcons-Regular.otf'))).load();
  final roboto = FontLoader('Roboto');          // cadangan: tanpa ini teks tampil KOTAK
  for (final w in ['Regular', 'Medium', 'Bold']) { roboto.addFont(_f('$mat/Roboto-$w.ttf')); }
  await roboto.load();
  // TODO: muat font proyek (FontLoader('NamaKeluarga')..addFont(_f('assets/fonts/X.ttf'))).load()
}

Future<void> shot(WidgetTester t, String name, Widget child,
    {bool dark = false, double textScale = 1.0, Size size = const Size(360, 780)}) async {
  t.view.devicePixelRatio = 1.0;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(
    key: _key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: BlessTheme.light(),
      darkTheme: BlessTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: child,
    ),
  ));
  for (var i = 0; i < 6; i++) { await t.pump(const Duration(milliseconds: 300)); }
  expect(t.takeException(), isNull, reason: '$name: overflow/galat render');   // overflow = GAGAL
  final rb = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  await t.runAsync(() async {                                                    // runAsync: jam palsu test tak menggantung
    final img = await rb.toImage(pixelRatio: 2);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png').writeAsBytesSync(bd!.buffer.asUint8List());
  });
}

void main() {
  late AppDatabase db;
  setUpAll(() async {
    Directory(_out).createSync(recursive: true);
    await _loadFonts();
    await initializeDateFormatting('id_ID');
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDownAll(() => db.close());
  // Contoh prototipe (layar Setelan): tiga keadaan minimal.
  testWidgets('setelan_biasa', (t) => shot(t, 'setelan_biasa', SettingsPage(database: db)));
  testWidgets('setelan_ekstrem', (t) => shot(t, 'setelan_ekstrem', SettingsPage(database: db), textScale: 1.6));
  testWidgets('setelan_gelap', (t) => shot(t, 'setelan_gelap', SettingsPage(database: db), dark: true));
  // testWidgets('layar_biasa',   (t) => shot(t, 'layar_biasa',   const LayarProto()));
  // testWidgets('layar_ekstrem', (t) => shot(t, 'layar_ekstrem', const LayarProto(), textScale: 1.6));
  // testWidgets('layar_gelap',   (t) => shot(t, 'layar_gelap',   const LayarProto(), dark: true));
}
