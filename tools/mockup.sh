#!/usr/bin/env bash
# mockup.sh — "mockup ril": render UI SUNGGUHAN (bukan gambar tiruan) lalu potret.
#   ./mockup.sh init-flutter            # buat harness potret Flutter (sekali per proyek)
#   ./mockup.sh flutter [nama-tes]      # potret semua / satu prototipe Flutter -> OUT
#   ./mockup.sh web <berkas.html>       # potret halaman web (terang+gelap, sebelum/sesudah klik) -> OUT
# Env umum : OUT=build/mockup  SCALE=2
# Env web  : SIZE=390x820  CLICK='#micBtn'  WAIT=800  MOCK_SPEECH=1  GL=1  CLIP=x,y,w,h
# Env flutter (init): THEME_IMPORT  THEME_LIGHT  THEME_DARK  (bawaan: BlessTheme dari proyek The Bless)
# Penyesuaian The Bless: harness memakai material_ui (bukan flutter/material.dart), tema BlessTheme,
# parameter textScale untuk keadaan ekstrem, dan diberi tag 'prototype' (dikecualikan dari CI).
# Aturan: lebar 360 dp (Flutter) / 390 px (web); minimal 3 keadaan (biasa, ekstrem, gelap);
# galat render/overflow/konsol = GAGAL (exit 1). Hasil = gambar diam: gerak/IME/printer dinilai di perangkat.
set -euo pipefail
THEME_IMPORT="${THEME_IMPORT:-package:the_bless/core/theme.dart}"
THEME_LIGHT="${THEME_LIGHT:-BlessTheme.light()}"
THEME_DARK="${THEME_DARK:-BlessTheme.dark()}"
OUT="${OUT:-build/mockup}"; SCALE="${SCALE:-2}"
cmd="${1:-help}"; shift || true

case "$cmd" in
init-flutter)
  mkdir -p test/prototype
  f=test/prototype/proto_shots_test.dart
  [ -e "$f" ] && { echo "sudah ada: $f"; exit 0; }
  cat > "$f" <<DART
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
${THEME_IMPORT:+import '$THEME_IMPORT';}

final _out = Platform.environment['PROTO_OUT'] ?? 'build/proto_shots';
final _key = GlobalKey();
Future<ByteData> _f(String p) async => ByteData.view(Uint8List.fromList(await File(p).readAsBytes()).buffer);

Future<void> _loadFonts() async {
  final mat = '\${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  await (FontLoader('MaterialIcons')..addFont(_f('\$mat/MaterialIcons-Regular.otf'))).load();
  final roboto = FontLoader('Roboto');          // cadangan: tanpa ini teks tampil KOTAK
  for (final w in ['Regular', 'Medium', 'Bold']) { roboto.addFont(_f('\$mat/Roboto-\$w.ttf')); }
  await roboto.load();
  // TODO: muat font proyek (FontLoader('NamaKeluarga')..addFont(_f('assets/fonts/X.ttf'))).load()
}

Future<void> shot(WidgetTester t, String name, Widget child,
    {bool dark = false, double textScale = 1.0, Size size = const Size(360, 780), bool realAsync = false}) async {
  t.view.devicePixelRatio = 1.0;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(
    key: _key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ${THEME_LIGHT:-ThemeData(useMaterial3: true)},
      darkTheme: ${THEME_DARK:-ThemeData(useMaterial3: true, brightness: Brightness.dark)},
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: child,
    ),
  ));
  if (realAsync) {                                  // layar bergantung stream Drift: beri I/O sungguhan
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
  }
  for (var i = 0; i < 6; i++) { await t.pump(const Duration(milliseconds: 300)); }
  expect(t.takeException(), isNull, reason: '\$name: overflow/galat render');   // overflow = GAGAL
  final rb = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  await t.runAsync(() async {                                                    // runAsync: jam palsu test tak menggantung
    final img = await rb.toImage(pixelRatio: $SCALE);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    File('\$_out/\$name.png').writeAsBytesSync(bd!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async { Directory(_out).createSync(recursive: true); await _loadFonts(); });
  // Daftarkan prototipe: tiga keadaan minimal.
  // testWidgets('layar_biasa',   (t) => shot(t, 'layar_biasa',   const LayarProto()));
  // testWidgets('layar_ekstrem', (t) => shot(t, 'layar_ekstrem', const LayarProto(), textScale: 1.6));
  // testWidgets('layar_gelap',   (t) => shot(t, 'layar_gelap',   const LayarProto(), dark: true));
}
DART
  echo "dibuat: $f  (isi TODO font & daftarkan prototipe di test/prototype/<layar>_proto.dart)";;

flutter)
  command -v flutter >/dev/null || { echo "flutter tidak ada di PATH"; exit 2; }
  mkdir -p "$OUT"
  args=(test test/prototype/proto_shots_test.dart)
  [ $# -gt 0 ] && args+=(--plain-name "$1")
  PROTO_OUT="$OUT" flutter "${args[@]}"
  echo "--- hasil ($OUT) ---"; ls -1 "$OUT"/*.png 2>/dev/null || { echo "tak ada PNG"; exit 1; };;

web)
  html="${1:?pakai: ./mockup.sh web berkas.html}"
  [ -f "$html" ] || { echo "tak ada: $html"; exit 2; }
  mkdir -p "$OUT"
  export NODE_PATH="${NODE_PATH:-}:$(npm root -g 2>/dev/null || true)"
  tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
  cat > "$tmp/shot.js" <<'JS'
const { chromium } = require('playwright');
const path = require('path');
const [,, htmlPath, out] = process.argv;
const E = process.env;
const [W, H] = (E.SIZE || '390x820').split('x').map(Number);
const clip = E.CLIP ? (([x,y,w,h]) => ({x,y,width:w,height:h}))(E.CLIP.split(',').map(Number)) : undefined;
(async () => {
  const args = E.GL ? ['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist'] : [];
  const browser = await chromium.launch({ args });
  let bad = 0;
  for (const dark of [false, true]) {
    const ctx = await browser.newContext({ viewport: {width: W, height: H}, deviceScaleFactor: Number(E.SCALE || 2), colorScheme: dark ? 'dark' : 'light' });
    const page = await ctx.newPage();
    const errs = [];
    page.on('pageerror', e => errs.push('pageerror: ' + e.message));
    page.on('console', m => { if (m.type() === 'error') errs.push('console: ' + m.text()); });
    if (E.MOCK_SPEECH) await page.addInitScript(() => {          // API browser palsu (mis. mikrofon)
      window.SpeechRecognition = window.webkitSpeechRecognition = function(){ const s=this; window.__rec=s;
        this.start=function(){}; this.stop=function(){ s.onend && s.onend(); }; this.abort=function(){}; };
    });
    await page.goto('file://' + path.resolve(htmlPath));
    await page.waitForTimeout(Number(E.WAIT || 800));
    if (dark) await page.evaluate(() => document.documentElement.setAttribute('data-theme', 'dark'));
    const tag = dark ? 'gelap' : 'terang';
    await page.screenshot({ path: `${out}/${tag}_biasa.png`, clip });
    if (E.CLICK) {
      await page.click(E.CLICK);
      await page.waitForTimeout(120);  await page.screenshot({ path: `${out}/${tag}_transisi.png`, clip });
      await page.waitForTimeout(900);  await page.screenshot({ path: `${out}/${tag}_setelah_klik.png`, clip });
    }
    if (errs.length) { bad++; console.error(`[${tag}] galat:`, errs); }
    await ctx.close();
  }
  await browser.close();
  process.exit(bad ? 1 : 0);
})().catch(e => { console.error(e); process.exit(2); });
JS
  node "$tmp/shot.js" "$html" "$OUT"
  echo "--- hasil ($OUT) ---"; ls -1 "$OUT"/*.png;;

*)
  sed -n '2,12p' "$0";;
esac
