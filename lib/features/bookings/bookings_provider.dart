import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/formatters.dart';
import '../../data/firebase/firestore_helpers.dart';
import '../../data/repositories/repositories.dart';
import '../../models/booking.dart';
import '../../models/enums.dart';
import '../../models/order.dart';
import '../orders/orders_provider.dart';

class BookingsProvider extends ChangeNotifier {
  BookingsProvider(this._repo);

  final BookingRepository _repo;
  Booking? lastBooking;

  StreamSubscription<List<Booking>>? _sub;
  List<Booking> _bookings = [];
  bool _hasData = false;
  Set<String> _knownIds = {};
  Booking? _newlyArrived;

  List<Booking> get bookings => List.unmodifiable(_bookings);
  bool get hasData => _hasData;
  Booking? get newlyArrivedBooking => _newlyArrived;

  List<Booking> get activeBookings {
    final today = dateOnly(DateTime.now());
    return _bookings
        .where((b) =>
            !dateOnly(b.date).isBefore(today) &&
            (!b.status.isCompleted || !b.hasOrder))
        .toList();
  }

  /// Upcoming bookings that do NOT have an order created yet.
  List<Booking> pendingBookingsWithoutOrder(List<Order> orders) {
    final matched = OrdersProvider.matchOrdersToBookings(_bookings, orders);
    final today = dateOnly(DateTime.now());
    return _bookings.where((b) {
      if (dateOnly(b.date).isBefore(today)) return false;
      final linkedOrder = matched[b.docId ?? b.id];
      return !b.hasOrder && linkedOrder == null;
    }).toList();
  }

  List<Booking> pendingBookingsWithOrders(List<Order> orders) {
    final matched = OrdersProvider.matchOrdersToBookings(_bookings, orders);
    final today = dateOnly(DateTime.now());
    return _bookings.where((b) {
      if (dateOnly(b.date).isBefore(today)) return false;
      final linkedOrder = matched[b.docId ?? b.id];
      if (b.hasOrder || linkedOrder != null) {
        return linkedOrder != null && linkedOrder.status != OrderStatus.pickedUp;
      }
      return true;
    }).toList();
  }

  Booking? findPendingBookingForMobile(String mobile) {
    final clean = mobile.replaceAll(RegExp(r'\s'), '');
    if (clean.isEmpty) return null;
    final today = dateOnly(DateTime.now());
    final candidates = _bookings
        .where((b) =>
            !b.hasOrder &&
            !dateOnly(b.date).isBefore(today) &&
            b.mobile.replaceAll(RegExp(r'\s'), '') == clean)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return candidates.isEmpty ? null : candidates.first;
  }

  List<Booking> get scheduledTodayAndUpcoming {
    final today = dateOnly(DateTime.now());
    return _bookings
        .where((b) =>
            !dateOnly(b.date).isBefore(today) &&
            b.status == BookingStatus.scheduled &&
            !b.hasOrder)
        .toList();
  }

  void startWatching() {
    if (_sub != null) return;
    _sub = _repo.watchAll().listen(
      (list) {
        final ids = list.map((b) => b.docId ?? b.id).toSet();
        if (_hasData) {
          for (final b in list) {
            final key = b.docId ?? b.id;
            if (!_knownIds.contains(key)) {
              _newlyArrived = b;
              break;
            }
          }
        }
        _knownIds = ids;
        _bookings = list;
        _hasData = true;
        notifyListeners();
      },
      onError: (_) {},
    );
  }

  void stopWatching() {
    _sub?.cancel();
    _sub = null;
    _bookings = [];
    _hasData = false;
    _knownIds = {};
    _newlyArrived = null;
    notifyListeners();
  }

  void restartWatching() {
    stopWatching();
    startWatching();
  }

  Booking? takeNewlyArrived() {
    final item = _newlyArrived;
    _newlyArrived = null;
    return item;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Stream<Map<String, int>> watchSlotCounts() => _repo.watchSlotCounts();

  Stream<List<Booking>> watchAll() => _repo.watchAll();

  Stream<List<Booking>> watchForDate(DateTime date) => _repo.watchForDate(date);

  Future<Booking?> byId(String bookingId) => _repo.byId(bookingId);

  static bool isSlotFull(
    Map<String, int> counts,
    DateTime date,
    String slot,
    int limit,
  ) {
    final index = kTimeSlots.indexOf(slot);
    if (index < 0) return false;
    final count = counts[slotKey(date, index)] ?? 0;
    return count >= limit;
  }

  /// Returns the start DateTime of [slot] on [date].
  static DateTime slotStartTime(DateTime date, String slot) {
    final day = dateOnly(date);
    final hour = switch (slot) {
      '8–10 AM' => 8,
      '10 AM–12 PM' => 10,
      '1–3 PM' => 13,
      '3–5 PM' => 15,
      '5–7 PM' => 17,
      _ => 23,
    };
    return DateTime(day.year, day.month, day.day, hour);
  }

  /// Past days or today's slots whose start time has already passed are disabled.
  static bool isSlotPast(DateTime date, String slot, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final day = dateOnly(date);
    final today = dateOnly(current);
    if (day.isBefore(today)) return true;
    if (!sameDay(day, today)) return false;
    return !slotStartTime(day, slot).isAfter(current);
  }

  /// Uses a repository transaction so a slot cannot go over its limit.
  /// Throws [SlotFullException] if the slot became full.
  Future<Booking> book({
    required BookingType type,
    required DateTime date,
    required String slot,
    required String name,
    required String mobile,
    required String address,
  }) async {
    final booking = await _repo.book(
      type: type,
      date: date,
      slot: slot,
      name: name,
      mobile: mobile,
      address: address,
    );
    lastBooking = booking;
    return booking;
  }

  Future<void> markFulfilled(Booking booking) =>
      _repo.updateStatus(booking, booking.fulfilledStatus);

  Future<void> updateStatus(Booking booking, BookingStatus status) =>
      _repo.updateStatus(booking, status);

  Future<void> attachOrder(String bookingId, String orderNo) =>
      _repo.attachOrder(bookingId, orderNo);

  Future<void> delete(Booking booking) => _repo.delete(booking);
}
