// ignore_for_file: prefer_initializing_formals
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _kTheme = 'settings.themeMode';
const String _kWeek = 'settings.firstWeekday';

/// Pengaturan tampilan yang disimpan di perangkat.
class AppSettings extends ChangeNotifier {
  AppSettings({ThemeMode themeMode = ThemeMode.system, int firstWeekday = DateTime.monday, SharedPreferences? prefs})
      : _themeMode = themeMode,
        _firstWeekday = firstWeekday,
        _prefs = prefs;

  static Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final theme = switch (prefs.getString(_kTheme)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final week = prefs.getInt(_kWeek);
    return AppSettings(
      themeMode: theme,
      firstWeekday: const {DateTime.monday, DateTime.sunday, DateTime.saturday}.contains(week) ? week! : DateTime.monday,
      prefs: prefs,
    );
  }

  final SharedPreferences? _prefs;
  ThemeMode _themeMode;
  int _firstWeekday;

  ThemeMode get themeMode => _themeMode;

  /// Hari pertama minggu: Senin, Minggu, atau Sabtu.
  int get firstWeekday => _firstWeekday;

  Future<void> setThemeMode(ThemeMode m) async {
    if (m == _themeMode) return;
    _themeMode = m;
    notifyListeners();
    await _prefs?.setString(_kTheme, m.name);
  }

  Future<void> setFirstWeekday(int day) async {
    if (day == _firstWeekday) return;
    _firstWeekday = day;
    notifyListeners();
    await _prefs?.setInt(_kWeek, day);
  }
}

/// Menyediakan [AppSettings] ke seluruh aplikasi dan membangun ulang pemakainya
/// saat berubah.
class SettingsScope extends InheritedNotifier<AppSettings> {
  const SettingsScope({super.key, required AppSettings settings, required super.child}) : super(notifier: settings);

  static AppSettings of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SettingsScope>();
    return scope?.notifier ?? _fallback;
  }

  static final AppSettings _fallback = AppSettings();
}
