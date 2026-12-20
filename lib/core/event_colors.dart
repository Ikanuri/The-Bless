import 'package:material_ui/material_ui.dart';

/// Warna event, mengikuti palet Google Calendar (nama dalam bahasa Indonesia).
class EventColor {
  const EventColor(this.name, this.color);
  final String name;
  final Color color;
}

const EventColor kDefaultEventColor = EventColor('Pavo', Color(0xFF039BE5));

const List<EventColor> kEventColors = [
  EventColor('Tomat', Color(0xFFD50000)),
  EventColor('Flamingo', Color(0xFFE67C73)),
  EventColor('Jeruk', Color(0xFFF4511E)),
  EventColor('Pisang', Color(0xFFF6BF26)),
  EventColor('Sage', Color(0xFF33B679)),
  EventColor('Basil', Color(0xFF0B8043)),
  kDefaultEventColor,
  EventColor('Blueberry', Color(0xFF3F51B5)),
  EventColor('Lavender', Color(0xFF7986CB)),
  EventColor('Anggur', Color(0xFF8E24AA)),
  EventColor('Grafit', Color(0xFF616161)),
];

Color colorFromValue(int? value) =>
    value == null ? kDefaultEventColor.color : Color(value);

/// Warna teks yang terbaca di atas [background].
Color onEventColor(Color background) =>
    background.computeLuminance() > 0.6 ? const Color(0xFF202124) : const Color(0xFFFFFFFF);
