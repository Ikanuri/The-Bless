// ignore_for_file: prefer_initializing_formals
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _kTheme = 'settings.themeMode';
const String _kWeek = 'settings.firstWeekday';
const String _kCustomDays = 'settings.customDays';
const String _kWeekNumbers = 'settings.showWeekNumbers';
const String _kRounded = 'settings.roundedGrid';
const String _kShowTasks = 'settings.showTasks';
const String _kNotesSort = 'settings.notesSort';

const int kMinCustomDays = 2;
const int kMaxCustomDays = 7;

/// Pengaturan tampilan yang disimpan di perangkat.
class AppSettings extends ChangeNotifier {
  AppSettings({
    ThemeMode themeMode = ThemeMode.system,
    int firstWeekday = DateTime.monday,
    int customDays = 5,
    bool showWeekNumbers = true,
    bool roundedGrid = true,
    String notesSort = 'updated',
    bool showTasks = true,
    SharedPreferences? prefs,
  })  : _themeMode = themeMode,
        _firstWeekday = firstWeekday,
        _customDays = customDays.clamp(kMinCustomDays, kMaxCustomDays),
        _showWeekNumbers = showWeekNumbers,
        _roundedGrid = roundedGrid,
        _notesSort = notesSort,
        _showTasks = showTasks,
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
      customDays: prefs.getInt(_kCustomDays) ?? 5,
      showWeekNumbers: prefs.getBool(_kWeekNumbers) ?? true,
      roundedGrid: prefs.getBool(_kRounded) ?? true,
      notesSort: prefs.getString(_kNotesSort) ?? 'updated',
      showTasks: prefs.getBool(_kShowTasks) ?? true,
      prefs: prefs,
    );
  }

  final SharedPreferences? _prefs;
  ThemeMode _themeMode;
  int _firstWeekday;
  int _customDays;
  bool _showWeekNumbers;
  bool _roundedGrid;
  String _notesSort;
  bool _showTasks;

  /// Tugas tampil di tampilan berjam pada kalender.
  bool get showTasks => _showTasks;

  Future<void> setShowTasks(bool v) async {
    if (v == _showTasks) return;
    _showTasks = v;
    notifyListeners();
    await _prefs?.setBool(_kShowTasks, v);
  }

  /// Nama urutan daftar catatan (lihat `NoteSort`); nama tak dikenal jatuh ke bawaan.
  String get notesSort => _notesSort;

  Future<void> setNotesSort(String v) async {
    if (v == _notesSort) return;
    _notesSort = v;
    notifyListeners();
    await _prefs?.setString(_kNotesSort, v);
  }

  ThemeMode get themeMode => _themeMode;

  /// Hari pertama minggu: Senin, Minggu, atau Sabtu.
  int get firstWeekday => _firstWeekday;

  /// Jumlah hari pada tampilan Kustom (2 sampai 7).
  int get customDays => _customDays;

  /// Lencana nomor minggu di pojok kiri atas tampilan berjam.
  bool get showWeekNumbers => _showWeekNumbers;

  /// Grid berjam berupa petak membulat (bukan garis).
  bool get roundedGrid => _roundedGrid;

  Future<void> setCustomDays(int n) async {
    final v = n.clamp(kMinCustomDays, kMaxCustomDays);
    if (v == _customDays) return;
    _customDays = v;
    notifyListeners();
    await _prefs?.setInt(_kCustomDays, v);
  }

  Future<void> setShowWeekNumbers(bool v) async {
    if (v == _showWeekNumbers) return;
    _showWeekNumbers = v;
    notifyListeners();
    await _prefs?.setBool(_kWeekNumbers, v);
  }

  Future<void> setRoundedGrid(bool v) async {
    if (v == _roundedGrid) return;
    _roundedGrid = v;
    notifyListeners();
    await _prefs?.setBool(_kRounded, v);
  }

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
