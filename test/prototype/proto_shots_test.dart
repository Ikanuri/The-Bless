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
import 'package:the_bless/core/app_settings.dart';
import 'package:the_bless/data/event_repository.dart';
import 'package:the_bless/features/calendar/calendar_controller.dart';
import 'package:the_bless/features/calendar/calendar_page.dart';
import 'package:the_bless/data/note_repository.dart';
import 'package:the_bless/data/task_repository.dart';
import 'package:the_bless/features/notes/notes_page.dart';
import 'package:the_bless/features/tasks/tasks_page.dart';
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
    {bool dark = false, double textScale = 1.0, Size size = const Size(360, 780), bool realAsync = false}) async {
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
  if (realAsync) {                                  // layar bergantung stream Drift: beri I/O sungguhan
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
  }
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

  // Tampilan berjam banyak hari, dengan acara contoh pada 21-23 Des 2026 (tanggal tetap).
  Future<Widget> days(CalendarViewMode mode, {bool rounded = true}) async {
    final d = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(d.close);
    final repo = EventRepository(d);
    final day = DateTime(2026, 12, 21);
    await repo.save(EventDraft(title: 'Rapat tim mingguan yang agak panjang judulnya', start: day.add(const Duration(hours: 9)), end: day.add(const Duration(hours: 11))));
    await repo.save(EventDraft(title: 'Makan siang', start: day.add(const Duration(hours: 12)), end: day.add(const Duration(hours: 13))));
    await repo.save(EventDraft(title: 'Dokter gigi', start: day.add(const Duration(days: 1, hours: 10)), end: day.add(const Duration(days: 1, hours: 11, minutes: 30))));
    await repo.save(EventDraft(title: 'Libur', allDay: true, start: day.add(const Duration(days: 2)), end: day.add(const Duration(days: 3))));
    final c = CalendarController()..setMode(mode)..setFocused(day);
    final s = AppSettings(roundedGrid: rounded);
    return SettingsScope(settings: s, child: CalendarPage(database: d, controller: c));
  }

  testWidgets('tiga_hari_biasa', (t) async {
    final w = await t.runAsync(() => days(CalendarViewMode.threeDays));
    await shot(t, 'tiga_hari_biasa', w!, realAsync: true);
  });
  testWidgets('tiga_hari_ekstrem', (t) async {
    final w = await t.runAsync(() => days(CalendarViewMode.threeDays));
    await shot(t, 'tiga_hari_ekstrem', w!, textScale: 1.6, realAsync: true);
  });
  testWidgets('tiga_hari_gelap', (t) async {
    final w = await t.runAsync(() => days(CalendarViewMode.threeDays));
    await shot(t, 'tiga_hari_gelap', w!, dark: true, realAsync: true);
  });
  testWidgets('kustom_garis_biasa', (t) async {
    final w = await t.runAsync(() => days(CalendarViewMode.week, rounded: false));
    await shot(t, 'minggu_garis_biasa', w!, realAsync: true);
  });

  Future<Widget> notes() async {
    final d = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(d.close);
    final r = NoteRepository(d);
    await r.save(NoteDraft(title: 'Irma Rp 72000', body: 'Irma Rp 40.000+15000', date: DateTime(2026, 12, 22), pinned: true));
    await r.save(NoteDraft(title: 'Sepi', date: DateTime(2026, 12, 21)));
    await r.save(NoteDraft(title: 'Hujan seharian sampai malam dan jalanan di depan rumah tergenang cukup lama', body: 'Catatan dengan judul sangat panjang untuk menguji pemotongan teks', date: DateTime(2026, 12, 20)));
    return SettingsScope(settings: AppSettings(), child: NotesPage(database: d));
  }

  testWidgets('catatan_biasa', (t) async => shot(t, 'catatan_biasa', (await t.runAsync(notes))!, realAsync: true));
  testWidgets('catatan_ekstrem', (t) async => shot(t, 'catatan_ekstrem', (await t.runAsync(notes))!, textScale: 1.6, realAsync: true));
  testWidgets('catatan_gelap', (t) async => shot(t, 'catatan_gelap', (await t.runAsync(notes))!, dark: true, realAsync: true));

  Future<AppDatabase> taskDb() async {
    final d = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(d.close);
    final r = TaskRepository(d);
    final day = DateTime(2026, 12, 21);
    Future<void> add(String t, int dayOff, {int? min, bool done = false}) async {
      final id = (await r.save(TaskDraft(title: t, date: day.add(Duration(days: dayOff)), minute: min)))!;
      if (done) await r.setDone(id, true);
    }
    await add('Djarum', 0, min: 9 * 60 + 30, done: true);
    await add('Mayora', 0, min: 10 * 60 + 30, done: true);
    await add('Antar jaya', 1, min: 10 * 60);
    await add('Tinta 10.3jt untuk percetakan di jalan raya', 1, min: 11 * 60 + 30);
    await add('TF wawan 1.871.500', 1, min: 18 * 60 + 30);
    await add('Beli roti', 2);
    await add('Cek stok', 2);
    return d;
  }

  Future<Widget> daysWithTasks() async {
    final d = await taskDb();
    final er = EventRepository(d);
    final day = DateTime(2026, 12, 21);
    await er.save(EventDraft(title: 'Rapat tim', start: day.add(const Duration(days: 1, hours: 10)), end: day.add(const Duration(days: 1, hours: 11, minutes: 30))));
    await er.save(EventDraft(title: 'Aku', start: day.add(const Duration(days: 1, hours: 18)), end: day.add(const Duration(days: 1, hours: 19))));
    final c = CalendarController()..setMode(CalendarViewMode.threeDays)..setFocused(DateTime(2026, 12, 21));
    return SettingsScope(settings: AppSettings(), child: CalendarPage(database: d, controller: c));
  }

  testWidgets('tugas_kalender_biasa', (t) async => shot(t, 'tugas_kalender_biasa', (await t.runAsync(daysWithTasks))!, realAsync: true));
  testWidgets('tugas_kalender_ekstrem', (t) async => shot(t, 'tugas_kalender_ekstrem', (await t.runAsync(daysWithTasks))!, textScale: 1.6, realAsync: true));
  testWidgets('tugas_kalender_gelap', (t) async => shot(t, 'tugas_kalender_gelap', (await t.runAsync(daysWithTasks))!, dark: true, realAsync: true));

  Future<Widget> tasksPage() async => TasksPage(database: await taskDb());
  testWidgets('tugas_daftar_biasa', (t) async => shot(t, 'tugas_daftar_biasa', (await t.runAsync(tasksPage))!, realAsync: true));
  testWidgets('tugas_daftar_ekstrem', (t) async => shot(t, 'tugas_daftar_ekstrem', (await t.runAsync(tasksPage))!, textScale: 1.6, realAsync: true));
  testWidgets('tugas_daftar_gelap', (t) async => shot(t, 'tugas_daftar_gelap', (await t.runAsync(tasksPage))!, dark: true, realAsync: true));
}
