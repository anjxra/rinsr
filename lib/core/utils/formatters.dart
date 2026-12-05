import 'package:intl/intl.dart';

final NumberFormat _moneyFormat = NumberFormat('#,##0.##');
final NumberFormat _kgFormat = NumberFormat('0.##');

String peso(double value) => '₱${_moneyFormat.format(value)}';

String kgText(double value) => _kgFormat.format(value);

/// "Thu, Oct 22"
String longDate(DateTime d) => DateFormat('EEE, MMM d').format(d);

/// "Oct 22"
String shortDate(DateTime d) => DateFormat('MMM d').format(d);

/// "10/22/2026"
String inputDate(DateTime d) => DateFormat('MM/dd/yyyy').format(d);

String weekdayShort(DateTime d) => DateFormat('EEE').format(d);

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

/// Masks a customer's name with asterisks for public display (e.g. `Maria Santos` -> `M**** S*****`).
String maskCustomerName(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'C*******';
  return parts.map((word) {
    final cleaned = word.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    if (cleaned.isEmpty) return '***';
    final first = cleaned[0];
    final stars = cleaned.length > 1 ? cleaned.length - 1 : 2;
    return '$first${'*' * stars}';
  }).join(' ');
}

