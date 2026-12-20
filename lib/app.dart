import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'data/database.dart';
import 'features/shell/home_shell.dart';

/// Akar aplikasi The Bless. Seluruh antarmuka berbahasa Indonesia.
class BlessApp extends StatelessWidget {
  const BlessApp({super.key, required this.database});

  final AppDatabase database;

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
      home: HomeShell(database: database),
    );
  }
}
