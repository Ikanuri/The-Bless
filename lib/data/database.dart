import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// Event kalender.
///
/// Waktu disimpan sebagai UTC (epoch milidetik) bersama nama zona IANA
/// ([tzid]). Event seharian ([allDay]) memakai tanggal murni: [startUtc] dan
/// [endUtc] diisi tengah malam UTC dari tanggal kalender, tanpa zona, supaya
/// tidak bergeser antar zona waktu. [endUtc] bersifat eksklusif.
///
/// [rrule] menyimpan aturan ulang RFC 5545 (tanpa awalan "RRULE:"); null bila
/// event tidak berulang. Penjabaran kemunculan dilakukan saat dibutuhkan.
class Events extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get uid => text().unique()(); // UID iCalendar, untuk impor/ekspor .ics
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get location => text().withDefault(const Constant(''))();
  DateTimeColumn get startUtc => dateTime()();
  DateTimeColumn get endUtc => dateTime()();
  BoolColumn get allDay => boolean().withDefault(const Constant(false))();
  TextColumn get tzid => text().withDefault(const Constant('Asia/Jakarta'))();
  IntColumn get colorValue => integer().nullable()();
  TextColumn get rrule => text().nullable()();

  /// Bila baris ini adalah kemunculan tunggal yang diubah dari sebuah seri
  /// (setara VEVENT dengan RECURRENCE-ID), id event induk seri. Terhapus
  /// bersama induknya.
  IntColumn get masterId =>
      integer().nullable().references(Events, #id, onDelete: KeyAction.cascade)();

  /// Kunci kemunculan asli yang digantikan baris ini: waktu dinding naif
  /// (DateTime.utc sebagai wadah) pada zona [tzid] induk. Hanya untuk baris
  /// dengan [masterId].
  DateTimeColumn get recurrenceId => dateTime().nullable()();

  /// Kemunculan seri yang dihapus (EXDATE): kunci naif, detik epoch,
  /// dipisah koma. Hanya untuk induk seri.
  TextColumn get exdates => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

/// Pengingat milik event: [minutesBefore] menit sebelum waktu mulai.
class Reminders extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get eventId =>
      integer().references(Events, #id, onDelete: KeyAction.cascade)();
  IntColumn get minutesBefore => integer()();
}

/// Catatan teks polos.
class Notes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get body => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  /// Tanggal catatan (wajib sejak skema 4; baris lama dapat kosong dan dibaca sebagai tanggal pembuatan), disimpan sebagai tengah malam UTC.
  DateTimeColumn get noteDate => dateTime().nullable()();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
}

/// Tugas ala Google Tasks: item yang bisa dicentang, dengan tenggat tanggal
/// dan jam opsional. Bukan bagian dari .ics.
class Tasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// Tenggat sebagai tanggal murni (tengah malam UTC).
  DateTimeColumn get dueDate => dateTime()();

  /// Menit sejak tengah malam waktu dinding; null bila tugas tanpa jam.
  IntColumn get dueMinute => integer().nullable()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

@DriftDatabase(tables: [Events, Reminders, Notes, Tasks])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'the_bless'));

  /// Untuk tes: stream ditutup serentak sehingga tidak ada Timer tersisa.
  AppDatabase.forTesting(QueryExecutor executor)
      : super(DatabaseConnection(executor, closeStreamsSynchronously: true));

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(events, events.masterId);
            await m.addColumn(events, events.recurrenceId);
            await m.addColumn(events, events.exdates);
          }
          if (from < 3) {
            await m.addColumn(notes, notes.noteDate);
            await m.addColumn(notes, notes.pinned);
          }
          if (from < 5) {
            await m.createTable(tasks);
          }
          if (from < 4) {
            // Tanggal catatan kini wajib: isi yang kosong dengan tanggal pembuatan (lokal).
            final empty = await (select(notes)..where((n) => n.noteDate.isNull())).get();
            for (final n in empty) {
              final c = n.createdAt.toLocal();
              await (update(notes)..where((t) => t.id.equals(n.id)))
                  .write(NotesCompanion(noteDate: Value(DateTime.utc(c.year, c.month, c.day))));
            }
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
