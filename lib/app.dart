import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'data/database.dart';
import 'features/shell/home_shell.dart';
import 'reminders/reminder_service.dart';

/// Akar aplikasi The Bless. Seluruh antarmuka berbahasa Indonesia.
class BlessApp extends StatelessWidget {
  const BlessApp({super.key, required this.database, this.reminders});

  final AppDatabase database;

  /// Layanan pengingat; null di tes yang tidak menyalakannya.
  final ReminderService? reminders;

  static const Locale locale = Locale('id', 'ID');

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'The Bless',
      debugShowCheckedModeBanner: false,
      theme: BlessTheme.light(),
      darkTheme: BlessTheme.dark(),
      themeMode: ThemeMode.system,
      locale: locale,
      supportedLocales: const [locale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => ReminderScope(service: reminders, child: child!),
      home: HomeShell(database: database),
    );
  }
}
