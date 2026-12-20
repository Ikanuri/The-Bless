import 'package:material_ui/material_ui.dart';

import '../../core/date_utils.dart';
import '../../core/event_colors.dart';
import '../../core/format.dart';
import '../../core/recurrence.dart';
import '../../core/tz.dart';
import '../../data/event_instance.dart';
import '../../data/event_repository.dart';
import '../../reminders/reminder_service.dart';
import 'event_actions.dart' show askScope, deleteWithConfirm;
import 'recurrence_page.dart';

const List<int> _presetReminders = [0, 5, 10, 15, 30, 60, 120, 1440, 2880, 10080];
final List<int> _presetAllDayReminders = [for (final d in [0, 1, 2, 7]) allDayMinutes(d)];

/// Formulir membuat/mengubah event.
class EventEditorPage extends StatefulWidget {
  const EventEditorPage({super.key, required this.repo, required this.draft, this.instance});

  final EventRepository repo;
  final EventDraft draft;

  /// Kemunculan yang sedang disunting (untuk menghapus); null untuk acara baru.
  final EventInstance? instance;

  @override
  State<EventEditorPage> createState() => _EventEditorPageState();
}

class _EventEditorPageState extends State<EventEditorPage> {
  late final EventDraft d = widget.draft;
  late final TextEditingController _title = TextEditingController(text: d.title);
  late final TextEditingController _location = TextEditingController(text: d.location);
  late final TextEditingController _description = TextEditingController(text: d.description);
  bool _saving = false;

  bool get _isEdit => d.id != null;

  /// Hari terakhir yang tampil di formulir (untuk seharian, end eksklusif).
  DateTime get _shownEnd => d.allDay ? addDays(d.end, -1) : d.end;

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _description.dispose();
    super.dispose();
  }

  void _setAllDay(bool value) {
    setState(() {
      if (value) {
        final lastDay = dateOnly(d.end.isAfter(d.start) && dateOnly(d.end) == d.end ? addDays(d.end, -1) : d.end);
        d.start = dateOnly(d.start);
        d.end = addDays(lastDay.isBefore(d.start) ? d.start : lastDay, 1);
      } else {
        final day = dateOnly(d.start);
        final lastDay = addDays(d.end, -1);
        d.start = combine(day, 9, 0);
        d.end = combine(lastDay.isBefore(day) ? day : lastDay, 10, 0);
      }
      // Pengingat berjam dan seharian memakai patokan berbeda: ganti ke
      // bawaan yang masuk akal, bukan menggeser angkanya diam-diam.
      if (d.allDay != value && d.reminders.isNotEmpty) {
        d.reminders = value ? [kAllDayNineAm] : [30];
      }
      d.allDay = value;
      final r = d.rule;
      if (r != null && r.until != null) d.rule = _convertUntil(r, toDate: value);
    });
  }

  /// Mengganti bentuk UNTIL (tanggal murni untuk seharian, instan UTC untuk
  /// acara berjam) tanpa mengubah hari terakhirnya.
  RecurrenceRule _convertUntil(RecurrenceRule r, {required bool toDate}) {
    final u = r.until!;
    if (toDate == r.untilIsDate) return r;
    final loc = locationOf(localTzid);
    if (toDate) {
      final w = wallOf(loc, u);
      return r.withEnd(count: r.count, until: DateTime.utc(w.year, w.month, w.day), untilIsDate: true);
    }
    return r.withEnd(
      count: r.count,
      until: instantOf(loc, DateTime.utc(u.year, u.month, u.day, 23, 59, 59)),
    );
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: d.start,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      final old = d.start;
      final shift = daysBetween(d.start, picked);
      if (d.rule != null) d.rule = rebaseRule(d.rule!, old, picked);
      final newStart = DateTime(d.start.year, d.start.month, d.start.day + shift, d.start.hour, d.start.minute);
      d.end = DateTime(d.end.year, d.end.month, d.end.day + shift, d.end.hour, d.end.minute);
      d.start = newStart;
    });
  }

  Future<void> _pickStartTime() async {
    final t = await _pickTime(d.start);
    if (t == null) return;
    setState(() {
      final minutes = d.end.difference(d.start).inMinutes;
      d.start = combine(d.start, t.hour, t.minute);
      d.end = DateTime(d.start.year, d.start.month, d.start.day, d.start.hour, d.start.minute + minutes);
    });
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _shownEnd,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    final candidate = d.allDay
        ? addDays(dateOnly(picked), 1)
        : combine(picked, d.end.hour, d.end.minute);
    _applyEnd(candidate);
  }

  Future<void> _pickEndTime() async {
    final t = await _pickTime(d.end);
    if (t == null) return;
    _applyEnd(combine(d.end, t.hour, t.minute));
  }

  void _applyEnd(DateTime candidate) {
    if (candidate.isBefore(d.start) || (d.allDay && !candidate.isAfter(d.start))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Waktu selesai harus setelah waktu mulai')),
      );
      return;
    }
    setState(() => d.end = candidate);
  }

  Future<TimeOfDay?> _pickTime(DateTime initial) {
    return showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
  }

  Future<void> _pickColor() async {
    final picked = await showDialog<EventColor>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Warna acara'),
        children: [
          for (final c in kEventColors)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(c),
              child: Row(
                children: [
                  CircleAvatar(radius: 10, backgroundColor: c.color),
                  const SizedBox(width: 16),
                  Expanded(child: Text(c.name)),
                  if (colorFromValue(d.colorValue).toARGB32() == c.color.toARGB32()) const Icon(Icons.check),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked != null) {
      setState(() => d.colorValue = picked == kDefaultEventColor ? null : picked.color.toARGB32());
    }
  }

  Future<void> _addReminder() async {
    final options = (d.allDay ? _presetAllDayReminders : _presetReminders).where((m) => !d.reminders.contains(m)).toList();
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Tambah pengingat'),
        children: [
          for (final m in options)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(m),
              child: Text(reminderLabel(m, allDay: d.allDay)),
            ),
        ],
      ),
    );
    if (picked != null) setState(() => d.reminders = ([...d.reminders, picked]..sort()));
  }

  Future<void> _pickRule() async {
    final presets = presetRules(d.start);
    final current = d.rule;
    final picked = await showDialog<Object>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Ulangi'),
        children: [
          for (final p in presets)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(p ?? _none),
              child: Row(
                children: [
                  Expanded(child: Text(p == null ? 'Tidak berulang' : describeRule(p, d.start))),
                  if (p == current) const Icon(Icons.check),
                ],
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(_custom),
            child: const Text('Kustom…'),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    if (picked == _custom) {
      final rule = await Navigator.of(context).push<RecurrenceRule>(MaterialPageRoute(
        builder: (_) => RecurrencePage(
          start: d.start,
          allDay: d.allDay,
          initial: d.rule ?? const RecurrenceRule(freq: Freq.weekly),
        ),
      ));
      if (rule != null) setState(() => d.rule = rule);
    } else {
      setState(() => d.rule = picked == _none ? null : picked as RecurrenceRule);
    }
  }

  static const Object _none = 'none';
  static const Object _custom = 'custom';

  Future<void> _save() async {
    if (_saving) return;
    d
      ..title = _title.text
      ..location = _location.text
      ..description = _description.text;
    var scope = RecurrenceScope.all;
    if (d.isSeriesInstance) {
      final chosen = await askScope(context, title: 'Ubah acara berulang', action: 'OK');
      if (chosen == null || !mounted) return;
      scope = chosen;
    }
    setState(() => _saving = true);
    if (d.isSeriesInstance) {
      await widget.repo.saveInstance(d, scope);
    } else {
      await widget.repo.save(d);
    }
    if (!mounted) return;
    // Izin notifikasi & alarm tepat waktu diminta di saat pengguna butuh,
    // bukan saat aplikasi pertama dibuka.
    if (d.reminders.isNotEmpty) await ReminderScope.maybeOf(context)?.ensurePermissions();
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final instance = widget.instance;
    if (instance == null) return;
    final deleted = await deleteWithConfirm(context, widget.repo, instance);
    if (deleted && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Tutup',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        actions: [
          if (_isEdit && widget.instance != null)
            IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Hapus', onPressed: _delete),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(onPressed: _saving ? null : _save, child: const Text('Simpan')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _title,
              autofocus: !_isEdit,
              textCapitalization: TextCapitalization.sentences,
              style: Theme.of(context).textTheme.headlineSmall,
              decoration: const InputDecoration(hintText: 'Tambahkan judul', border: InputBorder.none),
            ),
          ),
          const Divider(height: 1),
          SwitchListTile(
            secondary: const Icon(Icons.schedule),
            title: const Text('Seharian'),
            value: d.allDay,
            onChanged: _setAllDay,
          ),
          _DateTimeRow(
            label: 'Mulai',
            date: d.start,
            showTime: !d.allDay,
            onDate: _pickStartDate,
            onTime: _pickStartTime,
          ),
          _DateTimeRow(
            label: 'Selesai',
            date: _shownEnd,
            showTime: !d.allDay,
            onDate: _pickEndDate,
            onTime: _pickEndTime,
          ),
          ListTile(
            leading: const Icon(Icons.repeat),
            title: Text(d.rule == null ? 'Tidak berulang' : describeRule(d.rule!, d.start)),
            onTap: _pickRule,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.place_outlined),
            title: TextField(
              controller: _location,
              decoration: const InputDecoration(hintText: 'Tambahkan lokasi', border: InputBorder.none),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.notes),
            title: TextField(
              controller: _description,
              minLines: 1,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Tambahkan deskripsi', border: InputBorder.none),
            ),
          ),
          ListTile(
            leading: CircleAvatar(radius: 10, backgroundColor: colorFromValue(d.colorValue)),
            title: Text(kEventColors
                .firstWhere(
                  (c) => c.color.toARGB32() == colorFromValue(d.colorValue).toARGB32(),
                  orElse: () => kDefaultEventColor,
                )
                .name),
            onTap: _pickColor,
          ),
          const Divider(height: 1),
          for (final m in d.reminders)
            ListTile(
              leading: const Icon(Icons.notifications_outlined),
              title: Text(reminderLabel(m, allDay: d.allDay)),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Hapus pengingat',
                onPressed: () => setState(() => d.reminders = d.reminders.where((x) => x != m).toList()),
              ),
            ),
          ListTile(
            leading: Icon(
              d.reminders.isEmpty ? Icons.notifications_outlined : Icons.add,
              color: scheme.onSurfaceVariant,
            ),
            title: const Text('Tambahkan pengingat'),
            onTap: _addReminder,
          ),
        ],
      ),
    );
  }
}

class _DateTimeRow extends StatelessWidget {
  const _DateTimeRow({
    required this.label,
    required this.date,
    required this.showTime,
    required this.onDate,
    required this.onTime,
  });

  final String label;
  final DateTime date;
  final bool showTime;
  final VoidCallback onDate;
  final VoidCallback onTime;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 72, right: 16),
      child: Row(
        children: [
          SizedBox(width: 56, child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
          Expanded(
            child: TextButton(
              onPressed: onDate,
              style: TextButton.styleFrom(alignment: Alignment.centerLeft),
              child: Text(fmtDayShort(date)),
            ),
          ),
          if (showTime) TextButton(onPressed: onTime, child: Text(fmtTime(date))),
        ],
      ),
    );
  }
}
