import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../../core/utils/formatters.dart';

DateTime toDate(Object? value) =>
    value is Timestamp ? value.toDate() : DateTime.now();

DateTime? toDateOrNull(Object? value) =>
    value is Timestamp ? value.toDate() : null;

Timestamp fromDate(DateTime d) => Timestamp.fromDate(d);

double toDouble(Object? value, [double fallback = 0]) =>
    value is num ? value.toDouble() : fallback;

int toInt(Object? value, [int fallback = 0]) =>
    value is num ? value.toInt() : fallback;

T enumByName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

/// Counter document id of a booking slot: `2026-12-01_1`.
String slotKey(DateTime date, int slotIndex) =>
    '${DateFormat('yyyy-MM-dd').format(dateOnly(date))}_$slotIndex';
