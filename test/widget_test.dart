import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:the_bless/app.dart';
import 'package:the_bless/data/database.dart';

void main() {
  late AppDatabase db;

  setUpAll(() async => initializeDateFormatting('id_ID'));
  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  testWidgets('tiga tab tampil dan bisa berpindah', (tester) async {
    await tester.pumpWidget(BlessApp(database: db));
    await tester.pumpAndSettle();

    expect(find.text('Kalender'), findsOneWidget);
    expect(find.text('Catatan'), findsWidgets);
    expect(find.text('Setelan'), findsWidgets);

    await tester.tap(find.text('Setelan').last);
    await tester.pumpAndSettle();
    expect(find.text('Ekspor ke Excel (.xlsx)'), findsOneWidget);
    expect(find.text('Buat cadangan'), findsOneWidget);
  });

  test('database: catatan dan event tersimpan, pengingat ikut terhapus', () async {
    final now = DateTime.utc(2026, 12, 20, 3);
    final noteId = await db.into(db.notes).insert(NotesCompanion.insert(
        title: const Value('Belanja'),
        body: const Value('Beras'),
        createdAt: now,
        updatedAt: now));
    expect((await db.select(db.notes).getSingle()).id, noteId);

    final eventId = await db.into(db.events).insert(EventsCompanion.insert(
        uid: 'abc@thebless',
        startUtc: now,
        endUtc: now.add(const Duration(hours: 1)),
        createdAt: now,
        updatedAt: now));
    await db.into(db.reminders).insert(
        RemindersCompanion.insert(eventId: eventId, minutesBefore: 10));
    expect(await db.select(db.reminders).get(), hasLength(1));

    await (db.delete(db.events)..where((e) => e.id.equals(eventId))).go();
    expect(await db.select(db.reminders).get(), isEmpty);
  });
}
