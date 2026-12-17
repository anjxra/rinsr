import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/utils/formatters.dart';
import '../../data/repositories/repositories.dart';
import '../../models/booking.dart';
import '../../models/enums.dart';
import '../../models/order.dart';
import '../../models/order_lookup.dart';

class OrdersProvider extends ChangeNotifier {
  OrdersProvider(this._repo);

  final OrderRepository _repo;
  final _controller = StreamController<List<Order>>.broadcast();
  StreamSubscription<List<Order>>? _sub;

  List<Order> _orders = [];
  bool _hasData = false;
  Object? _lastError;

  List<Order> get orders => List.unmodifiable(_orders);
  bool get hasData => _hasData;
  Object? get lastError => _lastError;

  /// Live stream for [StreamBuilder]. Call [startWatching] when signed in.
  Stream<List<Order>> get stream {
    if (_sub == null) startWatching();
    return _controller.stream;
  }

  void startWatching() {
    if (_sub != null) return;
    _lastError = null;
    _sub = _repo.watchAll().listen(
      (list) {
        _orders = list;
        _hasData = true;
        _lastError = null;
        if (!_controller.isClosed) _controller.add(list);
        notifyListeners();
      },
      onError: (Object error, StackTrace stack) {
        _lastError = error;
        if (!_controller.isClosed) _controller.addError(error, stack);
      },
    );
  }

  void stopWatching() {
    _sub?.cancel();
    _sub = null;
    _orders = [];
    _hasData = false;
    _lastError = null;
    notifyListeners();
  }

  void restartWatching() {
    stopWatching();
    startWatching();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _controller.close();
    super.dispose();
  }

  Future<Order> create({
    required String customerName,
    required String mobile,
    required String email,
    required ServiceType service,
    required double weightKg,
    required double pricePerKg,
    required bool rush,
    required double rushFee,
    required PaymentStatus paymentStatus,
    required DateTime pickupDate,
    required DateTime estimatedReadyDate,
    required int customerStamps,
    String deliveryAddress = '',
  }) {
    final template = Order(
      orderNo: '',
      customerName: customerName.trim(),
      mobile: mobile.replaceAll(RegExp(r'\s'), ''),
      email: email.trim(),
      service: service,
      weightKg: weightKg,
      pricePerKg: pricePerKg,
      rush: rush,
      rushFee: rushFee,
      paymentStatus: paymentStatus,
      status: OrderStatus.received,
      createdAt: DateTime.now(),
      pickupDate: pickupDate,
      estimatedReadyDate: estimatedReadyDate,
      deliveryAddress: deliveryAddress.trim(),
    );
    return _repo.create(template, customerStamps: customerStamps);
  }

  /// Moves an order one step forward and returns the updated order.
  Future<Order?> advance(Order order) async {
    final next = order.status.next;
    if (next == null) return null;
    final updated = order.copyWith(
      status: next,
      readyAt: next == OrderStatus.ready ? DateTime.now() : null,
    );
    await _repo.update(updated);
    return updated;
  }

  Future<void> markPaid(
    Order order, [
    PaymentStatus method = PaymentStatus.paidCash,
  ]) async {
    final resolved = method.isPaid ? method : PaymentStatus.paidCash;
    await _repo.update(order.copyWith(paymentStatus: resolved));
  }

  Future<Order> setDeliveryOption(
    Order order, {
    required DeliveryOption option,
    String? address,
  }) async {
    final updated = order.copyWith(
      deliveryOption: option,
      deliveryFee:
          option.isDelivery ? deliveryFeeForWeight(order.weightKg) : 0.0,
      deliveryAddress: address ?? order.deliveryAddress,
    );
    await _repo.update(updated);
    return updated;
  }

  Future<Order> issueReceipt(
    Order order, {
    PaymentStatus? paymentMethod,
    DeliveryOption? deliveryOption,
    String? deliveryAddress,
  }) async {
    final resolvedPayment = (paymentMethod != null && paymentMethod.isPaid)
        ? paymentMethod
        : order.paymentStatus;
    final resolvedDelivery = deliveryOption ?? order.deliveryOption;
    final updated = order.copyWith(
      paymentStatus: resolvedPayment,
      deliveryOption: resolvedDelivery,
      deliveryFee: resolvedDelivery.isDelivery
          ? deliveryFeeForWeight(order.weightKg)
          : 0.0,
      deliveryAddress: deliveryAddress ?? order.deliveryAddress,
      receiptIssued: true,
      receiptIssuedAt: order.receiptIssuedAt ?? DateTime.now(),
    );
    await _repo.update(updated);
    return updated;
  }

  Future<void> updateDetails(Order order) => _repo.update(order);

  Future<void> delete(Order order) => _repo.delete(order);

  /// Customer lookup: needs the order number AND the mobile number together.
  Future<OrderLookup?> lookup(String orderNo, String mobile) =>
      _repo.lookup(orderNo, mobile);

  Future<void> syncStamps(String mobile, int stamps) =>
      _repo.syncStamps(mobile, stamps);

  // ---- Pure helpers over a live snapshot list ----

  static Order? byNo(List<Order> list, String orderNo) {
    final target = orderNo.trim().replaceAll('#', '').toUpperCase();
    for (final o in list) {
      if (o.orderNo.trim().replaceAll('#', '').toUpperCase() == target) {
        return o;
      }
    }
    return null;
  }

  /// Links each booking (keyed by docId ?? id) to its explicit [Booking.orderNo]
  /// or, for unlinked bookings, ONLY to an unused order for the same customer
  /// mobile created strictly AFTER the booking was created. Earlier orders
  /// (including previously completed orders from the same customer on the same
  /// day) are never attached to a newer booking.
  static Map<String, Order> matchOrdersToBookings(
    List<Booking> bookings,
    List<Order> orders,
  ) {
    final result = <String, Order>{};
    final usedOrderNos = <String>{};

    for (final b in bookings) {
      if (!b.hasOrder) continue;
      final found = byNo(orders, b.orderNo);
      if (found != null) {
        result[b.docId ?? b.id] = found;
        usedOrderNos.add(found.orderNo);
      }
    }

    final unlinked = bookings.where((b) => !b.hasOrder).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final unusedOrders = orders
        .where((o) => !usedOrderNos.contains(o.orderNo))
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    for (final b in unlinked) {
      final cleanMobile = b.mobile.replaceAll(RegExp(r'\s'), '');
      if (cleanMobile.isEmpty) continue;
      for (final o in unusedOrders) {
        if (usedOrderNos.contains(o.orderNo)) continue;
        final orderMobile = o.mobile.replaceAll(RegExp(r'\s'), '');
        if (orderMobile != cleanMobile) continue;
        if (o.createdAt.isAfter(b.createdAt)) {
          result[b.docId ?? b.id] = o;
          usedOrderNos.add(o.orderNo);
          break;
        }
      }
    }
    return result;
  }

  /// Sorted by promised (pickup) date, with search and status filter.
  static List<Order> filtered(
    List<Order> list, {
    String query = '',
    OrderStatus? status,
  }) {
    final q = query.trim().toLowerCase().replaceAll('#', '');
    final result = list.where((o) {
      if (status != null && o.status != status) return false;
      if (q.isEmpty) return true;
      return o.customerName.toLowerCase().contains(q) ||
          o.orderNo.toLowerCase().contains(q);
    }).toList()
      ..sort((a, b) => a.pickupDate.compareTo(b.pickupDate));
    return result;
  }

  static List<Order> forCustomer(List<Order> list, String mobile) {
    final clean = mobile.replaceAll(RegExp(r'\s'), '');
    final result = list
        .where((o) => o.mobile.replaceAll(RegExp(r'\s'), '') == clean)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  static List<Order> recent(List<Order> list) {
    final copy = List.of(list)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return copy.take(2).toList();
  }

  static int countWithStatus(List<Order> list, OrderStatus status) =>
      list.where((o) => o.status == status).length;

  static int ordersToday(List<Order> list) =>
      list.where((o) => sameDay(o.createdAt, DateTime.now())).length;

  static double incomeOn(List<Order> list, DateTime day) => list
      .where((o) => o.paymentStatus.isPaid && sameDay(o.createdAt, day))
      .fold(0.0, (sum, o) => sum + o.total);

  /// Income for the last [days] days including today.
  static double incomeForLastDays(List<Order> list, int days) {
    final today = dateOnly(DateTime.now());
    final start = today.subtract(Duration(days: days - 1));
    return list
        .where((o) =>
            o.paymentStatus.isPaid && !dateOnly(o.createdAt).isBefore(start))
        .fold(0.0, (sum, o) => sum + o.total);
  }

  static int countForLastDays(
      List<Order> list, OrderStatus status, int days) {
    final today = dateOnly(DateTime.now());
    final start = today.subtract(Duration(days: days - 1));
    return list
        .where((o) =>
            o.status == status && !dateOnly(o.createdAt).isBefore(start))
        .length;
  }

  /// Oldest first, ending today.
  static List<MapEntry<DateTime, double>> dailyIncome(
      List<Order> list, int days) {
    final today = dateOnly(DateTime.now());
    return [
      for (var i = days - 1; i >= 0; i--)
        MapEntry(
          today.subtract(Duration(days: i)),
          incomeOn(list, today.subtract(Duration(days: i))),
        ),
    ];
  }
}
