import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:the_bless/core/format.dart';
import 'package:the_bless/data/database.dart';
import 'package:the_bless/data/note_repository.dart';
import 'package:the_bless/features/notes/notes_page.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  late AppDatabase db;
  late NoteRepository repo;
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = NoteRepository(db);
  });
  tearDown(() => db.close());

  Future<List<String>> titles({String q = ''}) async =>
      (await repo.watchAll(query: q).first).map((n) => n.title).toList();

  test('simpan, ubah, hapus', () async {
    final id = (await repo.save(NoteDraft(title: ' Belanja ', body: 'telur\nroti')))!;
    var d = await repo.draftOf(id);
    final today = DateTime.now();
    expect((d.title, d.body, d.date, d.pinned),
        ('Belanja', 'telur\nroti', DateTime(today.year, today.month, today.day), false));

    d.body = 'telur';
    await repo.save(d);
    expect((await repo.draftOf(id)).body, 'telur');

    await repo.delete(id);
    expect(await titles(), isEmpty);
  });

  test('catatan kosong tidak disimpan; mengosongkan catatan lama menghapusnya', () async {
    expect(await repo.save(NoteDraft(title: '  ', body: '\n')), isNull);
    expect(await titles(), isEmpty);

    final id = (await repo.save(NoteDraft(title: 'A')))!;
    final d = await repo.draftOf(id)..title = '';
    expect(await repo.save(d), isNull);
    expect(await titles(), isEmpty);
  });

  test('urutan: tersemat dulu, lalu terbaru diubah', () async {
    final t = DateTime(2026, 12, 1);
    await repo.save(NoteDraft(title: 'lama'), now: t);
    await repo.save(NoteDraft(title: 'baru'), now: t.add(const Duration(days: 1)));
    await repo.save(NoteDraft(title: 'semat', pinned: true), now: t.subtract(const Duration(days: 5)));
    expect(await titles(), ['semat', 'baru', 'lama']);
  });

  test('pencarian: judul dan isi, tanpa beda huruf, karakter khusus aman', () async {
    await repo.save(NoteDraft(title: 'Resep Nasi', body: 'beras 2 gelas'));
    await repo.save(NoteDraft(title: 'Diskon', body: 'potongan 50% hari ini'));
    await repo.save(NoteDraft(title: 'Kode', body: 'nama_file dan namaXfile'));
    expect(await titles(q: 'NASI'), ['Resep Nasi']);
    expect(await titles(q: 'gelas'), ['Resep Nasi']);
    expect(await titles(q: '50%'), ['Diskon']);
    expect(await titles(q: '%'), ['Diskon']); // % bukan wildcard
    expect(await titles(q: 'nama_file'), ['Kode']); // _ bukan wildcard
    expect(await titles(q: "o'brien"), isEmpty); // kutip tidak merusak kueri
    expect(await titles(q: 'tidak ada'), isEmpty);
    expect(await titles(q: '   '), hasLength(3));
  });

  test('tanggal kaitan tersimpan sebagai tanggal murni dan bisa dicari per hari', () async {
    await repo.save(NoteDraft(title: 'Hari itu', date: DateTime(2026, 12, 25, 23, 59)));
    await repo.save(NoteDraft(title: 'Lain', date: DateTime(2026, 12, 26)));
    await repo.save(NoteDraft(title: 'Tanpa'));
    final d = await repo.draftOf((await db.select(db.notes).get()).firstWhere((n) => n.title == 'Hari itu').id);
    expect(d.date, DateTime(2026, 12, 25));
    expect((await repo.forDay(DateTime(2026, 12, 25, 8))).map((n) => n.title), ['Hari itu']);
    expect(await repo.forDay(DateTime(2026, 12, 27)), isEmpty);
  });

  test('migrasi v2 -> v3 mempertahankan catatan lama', () async {
    final old = AppDatabase.forTesting(NativeDatabase.memory(setup: (raw) {
      raw.execute('PRAGMA user_version = 2');
      raw.execute('''CREATE TABLE notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL DEFAULT '',
        body TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL)''');
      raw.execute("INSERT INTO notes (title, body, created_at, updated_at) VALUES ('Lama', 'isi', 1, 1)");
    }));
    addTearDown(old.close);
    final r = NoteRepository(old);
    final n = (await old.select(old.notes).get()).single;
    // Migrasi v4 mengisi tanggal kosong dengan tanggal pembuatan (waktu lokal).
    final c = DateTime.fromMillisecondsSinceEpoch(1000);
    expect((n.title, NoteRepository.fromStored(n.noteDate), n.pinned), ('Lama', DateTime(c.year, c.month, c.day), false));
    await r.save(NoteDraft(title: 'Baru', date: DateTime(2026, 1, 2), pinned: true));
    expect((await r.watchAll().first).first.title, 'Baru');
  });

  test('urutan: tersemat dulu, lalu menurut pilihan', () async {
    final t = DateTime(2026, 12, 1);
    await repo.save(NoteDraft(title: 'b', date: DateTime(2026, 3, 1)), now: t);
    await repo.save(NoteDraft(title: 'a', date: DateTime(2026, 5, 1)), now: t.add(const Duration(days: 1)));
    await repo.save(NoteDraft(title: 'c', date: DateTime(2026, 1, 1), pinned: true), now: t.subtract(const Duration(days: 9)));
    Future<List<String>> by(NoteSort s) async => (await repo.watchAll(sort: s).first).map((n) => n.title).toList();
    expect(await by(NoteSort.updated), ['c', 'a', 'b']);
    expect(await by(NoteSort.dateNew), ['c', 'a', 'b']);
    expect(await by(NoteSort.dateOld), ['c', 'b', 'a']);
    expect(await by(NoteSort.title), ['c', 'a', 'b']);
    expect(NoteSort.byName('ngawur'), NoteSort.updated);
  });

  group('halaman catatan', () {
    Future<void> pump(WidgetTester t) async {
      await t.pumpWidget(MaterialApp(
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: NotesPage(database: db),
      ));
      await t.pump();
    }

    testWidgets('kosong, buat catatan, tersimpan otomatis saat kembali, bisa dicari', (t) async {
      await pump(t);
      expect(find.text('Belum ada catatan'), findsOneWidget);

      await t.tap(find.byIcon(Icons.add));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, 'Judul'), 'Ide proyek');
      await t.enterText(find.widgetWithText(TextField, 'Tulis catatan…'), 'baris satu\nbaris dua');
      await t.tap(find.byType(BackButton));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pumpAndSettle();

      expect(find.text('Ide proyek'), findsOneWidget);
      expect(find.textContaining('baris satu'), findsOneWidget);
      expect(find.textContaining(fmtDayLong(DateTime.now()).split(',').first), findsWidgets); // hari tampil

      await t.enterText(find.widgetWithText(TextField, 'Cari catatan'), 'zzz');
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);

      await t.enterText(find.widgetWithText(TextField, 'Cari catatan'), 'DUA');
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('Ide proyek'), findsOneWidget);
    });

    testWidgets('catatan baru yang dibiarkan kosong tidak tersimpan', (t) async {
      await pump(t);
      await t.tap(find.byIcon(Icons.add));
      await t.pumpAndSettle();
      await t.tap(find.byType(BackButton));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pumpAndSettle();
      expect(find.text('Belum ada catatan'), findsOneWidget);
    });
  });
}
