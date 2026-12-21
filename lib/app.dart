import 'package:material_ui/material_ui.dart';

import 'core/app_settings.dart';
import 'core/theme.dart';
import 'data/database.dart';
import 'features/shell/home_shell.dart';
import 'io/file_gateway.dart';
import 'reminders/reminder_service.dart';

/// Akar aplikasi The Bless. Seluruh antarmuka berbahasa Indonesia.
class BlessApp extends StatelessWidget {
  const BlessApp({super.key, required this.database, this.reminders, this.reminderError, this.settings, this.files = const SystemFileGateway()});

  final AppDatabase database;

  /// Layanan pengingat; null di tes yang tidak menyalakannya.
  final ReminderService? reminders;

  /// Bila pengingat gagal dimulai: alasannya, agar terlihat di Setelan.
  final String? reminderError;

  /// Pengaturan tampilan; bila null dipakai bawaan (tes).
  final AppSettings? settings;

  /// Pemilih berkas; tes memakai tiruan.
  final FileGateway files;

  static const Locale locale = Locale('id', 'ID');

  @override
  Widget build(BuildContext context) {
    final s = settings ?? AppSettings();
    return SettingsScope(settings: s, child: ListenableBuilder(listenable: s, builder: (context, _) => _app(s)));
  }

  Widget _app(AppSettings s) {
    return MaterialApp(
      title: 'The Bless',
      debugShowCheckedModeBanner: false,
      theme: BlessTheme.light(),
      darkTheme: BlessTheme.dark(),
      themeMode: s.themeMode,
      locale: locale,
      supportedLocales: const [locale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => ReminderScope(service: reminders, error: reminderError, child: child!),
      home: HomeShell(database: database, files: files),
    );
  }
}
