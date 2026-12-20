import 'package:material_ui/material_ui.dart';

/// Halaman yang bisa digeser mendatar, terhubung ke tanggal fokus.
///
/// Menggeser halaman memanggil [onFocusChanged]; mengubah [focused] dari luar
/// (mis. tombol "Hari ini") memindahkan halaman. [dateAt] menentukan tanggal
/// fokus baru saat berpindah ke halaman [index].
class PagedCalendar extends StatefulWidget {
  const PagedCalendar({
    super.key,
    required this.focused,
    required this.itemCount,
    required this.indexOf,
    required this.dateAt,
    required this.pageBuilder,
    required this.onFocusChanged,
  });

  final DateTime focused;
  final int itemCount;
  final int Function(DateTime date) indexOf;
  final DateTime Function(int index, DateTime currentFocused) dateAt;
  final Widget Function(BuildContext context, int index) pageBuilder;
  final ValueChanged<DateTime> onFocusChanged;

  @override
  State<PagedCalendar> createState() => _PagedCalendarState();
}

class _PagedCalendarState extends State<PagedCalendar> {
  late final PageController _pc = PageController(initialPage: widget.indexOf(widget.focused));
  bool _programmatic = false;

  @override
  void didUpdateWidget(PagedCalendar old) {
    super.didUpdateWidget(old);
    final target = widget.indexOf(widget.focused);
    if (!_pc.hasClients) return;
    final current = _pc.page?.round() ?? target;
    if (target == current) return;
    _programmatic = true;
    if ((target - current).abs() == 1) {
      _pc
          .animateToPage(target, duration: const Duration(milliseconds: 250), curve: Curves.easeOut)
          .whenComplete(() => _programmatic = false);
    } else {
      _pc.jumpToPage(target);
      _programmatic = false;
    }
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      controller: _pc,
      itemCount: widget.itemCount,
      onPageChanged: (i) {
        if (_programmatic) return;
        widget.onFocusChanged(widget.dateAt(i, widget.focused));
      },
      itemBuilder: widget.pageBuilder,
    );
  }
}
