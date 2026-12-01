import 'dart:async';

import '../../core/constants/app_constants.dart';
import '../../core/utils/formatters.dart';
import '../../models/booking.dart';
import '../../models/customer.dart';
import '../../models/enums.dart';
import '../../models/feedback_entry.dart';
import '../../models/order.dart';
import '../../models/order_lookup.dart';
import '../../models/shop_settings.dart';
import '../../models/sms_log.dart';
import '../../models/weather_info.dart';
import '../firebase/firestore_helpers.dart';
import '../repositories/repositories.dart';
import 'mock_seed.dart';

/// In-memory mock implementations of the repository interfaces (used in tests).
class MockOrderRepository implements OrderRepository {
  MockOrderRepository({List<Order>? initial}) : _items = initial ?? seedOrders();

  final List<Order> _items;
  final _controller = StreamController<List<Order>>.broadcast();
  final Map<String, int> _stampsByMobile = {};

  void _emit() => _controller.add(List.unmodifiable(_items));

  @override
  Stream<List<Order>> watchAll() async* {
    yield List.unmodifiable(_items);
    yield* _controller.stream;
  }

  @override
  Future<Order> create(Order template, {required int customerStamps}) async {
    var maxNo = 1000;
    for (final o in _items) {
      final parsed = int.tryParse(o.orderNo) ?? 0;
      if (parsed > maxNo) maxNo = parsed;
    }
    final order = template.copyWith(
      orderNo: (maxNo + 1).toString().padLeft(4, '0'),
    );
    _items.add(order);
    _stampsByMobile[order.mobile] = customerStamps;
    _emit();
    return order;
  }

  @override
  Future<void> update(Order order) async {
    final i = _items.indexWhere((o) => o.orderNo == order.orderNo);
    if (i >= 0) {
      _items[i] = order;
      _emit();
    }
  }

  @override
  Future<void> delete(Order order) async {
    _items.removeWhere((o) => o.orderNo == order.orderNo);
    _emit();
  }

  @override
  Future<OrderLookup?> lookup(String orderNo, String mobile) async {
    final cleanNo = orderNo.trim().replaceAll('#', '');
    final cleanMobile = mobile.replaceAll(RegExp(r'\s'), '');
    for (final o in _items) {
      if (o.orderNo == cleanNo && o.mobile == cleanMobile) {
        return OrderLookup(
          orderNo: o.orderNo,
          customerName: o.customerName,
          mobile: o.mobile,
          service: o.service,
          weightKg: o.weightKg,
          status: o.status,
          estimatedReadyDate: o.estimatedReadyDate,
          stamps: _stampsByMobile[cleanMobile] ?? 0,
        );
      }
    }
    return null;
  }

  @override
  Future<void> syncStamps(String mobile, int stamps) async {
    _stampsByMobile[mobile] = stamps;
  }
}

class MockCustomerRepository implements CustomerRepository {
  MockCustomerRepository({List<Customer>? initial})
      : _items = initial ?? seedCustomers();

  final List<Customer> _items;
  final _controller = StreamController<List<Customer>>.broadcast();

  void _emit() => _controller.add(List.unmodifiable(_items));

  @override
  Stream<List<Customer>> watchAll() async* {
    yield List.unmodifiable(_items);
    yield* _controller.stream;
  }

  @override
  Future<bool> exists(String mobile) async =>
      _items.any((c) => c.mobile == mobile);

  @override
  Future<int> ensure(Customer customer) async {
    final i = _items.indexWhere((c) => c.mobile == customer.mobile);
    if (i >= 0) {
      if (_items[i].archived) {
        _items[i] = _items[i].copyWith(archived: false, clearArchivedAt: true);
        _emit();
      }
      return _items[i].stamps;
    }
    await save(customer);
    return customer.stamps;
  }

  @override
  Future<void> save(Customer customer) async {
    final i = _items.indexWhere((c) => c.mobile == customer.mobile);
    if (i >= 0) {
      _items[i] = customer;
    } else {
      _items.add(customer);
    }
    _emit();
  }

  @override
  Future<void> setArchived(String mobile, {required bool archived}) async {
    final i = _items.indexWhere((c) => c.mobile == mobile);
    if (i < 0) return;
    _items[i] = _items[i].copyWith(
      archived: archived,
      archivedAt: archived ? DateTime.now() : null,
      clearArchivedAt: !archived,
    );
    _emit();
  }

  @override
  Future<int> addStamp(String mobile) async {
    final i = _items.indexWhere((c) => c.mobile == mobile);
    if (i < 0) return 0;
    final next = _items[i].stamps + 1;
    _items[i] = _items[i].copyWith(stamps: next);
    _emit();
    return next;
  }
}

class MockBookingRepository implements BookingRepository {
  MockBookingRepository({
    List<Booking>? initial,
    this.limit = 3,
  }) : _items = initial ?? seedBookings();

  final List<Booking> _items;
  final int limit;
  final _countsController = StreamController<Map<String, int>>.broadcast();
  final _bookingsController = StreamController<void>.broadcast();

  Map<String, int> _computeCounts() {
    final map = <String, int>{};
    for (final b in _items) {
      final index = kTimeSlots.indexOf(b.slot);
      if (index < 0) continue;
      final key = slotKey(b.date, index);
      map[key] = (map[key] ?? 0) + 1;
    }
    return map;
  }

  void _emit() {
    _countsController.add(_computeCounts());
    _bookingsController.add(null);
  }

  @override
  Stream<Map<String, int>> watchSlotCounts() async* {
    yield _computeCounts();
    yield* _countsController.stream;
  }

  @override
  Stream<List<Booking>> watchAll() async* {
    yield List.of(_items);
    yield* _bookingsController.stream.map((_) => List.of(_items));
  }

  @override
  Stream<List<Booking>> watchForDate(DateTime date) async* {
    List<Booking> forDate() =>
        _items.where((b) => sameDay(b.date, date)).toList();
    yield forDate();
    yield* _bookingsController.stream.map((_) => forDate());
  }

  @override
  Future<Booking?> byId(String bookingId) async {
    for (final b in _items) {
      if (b.docId == bookingId || b.id == bookingId) return b;
    }
    return null;
  }

  @override
  Future<Booking> book({
    required BookingType type,
    required DateTime date,
    required String slot,
    required String name,
    required String mobile,
    required String address,
  }) async {
    final day = dateOnly(date);
    final count = _items
        .where((b) => sameDay(b.date, day) && b.slot == slot)
        .length;
    if (count >= limit) throw const SlotFullException();

    final booking = Booking(
      id: 'BK-${1000 + _items.length + 1}',
      docId: 'bk_${_items.length + 1}',
      type: type,
      date: day,
      slot: slot,
      name: name.trim(),
      mobile: mobile.replaceAll(RegExp(r'\s'), ''),
      address: type == BookingType.pickup ? address.trim() : '',
      status: BookingStatus.scheduled,
      orderNo: '',
      createdAt: DateTime.now(),
    );
    _items.add(booking);
    _emit();
    return booking;
  }

  @override
  Future<void> updateStatus(Booking booking, BookingStatus status) async {
    final i = _items.indexWhere(
      (b) => b.id == booking.id || (booking.docId != null && b.docId == booking.docId),
    );
    if (i < 0) return;
    _items[i] = _items[i].copyWith(status: status);
    _emit();
  }

  @override
  Future<void> attachOrder(String bookingId, String orderNo) async {
    final i = _items.indexWhere(
      (b) => b.docId == bookingId || b.id == bookingId,
    );
    if (i < 0) return;
    final b = _items[i];
    if (b.orderNo.isNotEmpty) {
      throw BookingAlreadyOrderedException(b.orderNo);
    }
    _items[i] = b.copyWith(
      orderNo: orderNo,
      status: b.status == BookingStatus.scheduled ? b.fulfilledStatus : b.status,
    );
    _emit();
  }

  @override
  Future<void> delete(Booking booking) async {
    _items.removeWhere((b) => b.id == booking.id);
    _emit();
  }
}

class MockFeedbackRepository implements FeedbackRepository {
  MockFeedbackRepository({List<FeedbackEntry>? initial})
      : _items = initial ?? seedFeedback();

  final List<FeedbackEntry> _items;
  final _controller = StreamController<List<FeedbackEntry>>.broadcast();

  void _emit() => _controller.add(List.unmodifiable(_items));

  @override
  Stream<List<FeedbackEntry>> watchAll() async* {
    yield List.unmodifiable(_items);
    yield* _controller.stream;
  }

  @override
  Future<void> submit(FeedbackEntry entry, String mobile) async {
    final id = OrderLookup.key(entry.orderNo, mobile);
    final stored = FeedbackEntry(
      id: id,
      orderNo: entry.orderNo,
      customerName: entry.customerName,
      rating: entry.rating,
      comment: entry.comment,
      createdAt: entry.createdAt,
    );
    _items.removeWhere((e) => e.id == id);
    _items.insert(0, stored);
    _emit();
  }

  @override
  Future<void> delete(String id) async {
    _items.removeWhere((e) => e.id == id);
    _emit();
  }
}

class MockSettingsRepository implements SettingsRepository {
  ShopSettings _settings = mockSettings;
  final _controller = StreamController<ShopSettings>.broadcast();

  @override
  Stream<ShopSettings> watch() async* {
    yield _settings;
    yield* _controller.stream;
  }

  @override
  Future<void> save(ShopSettings settings) async {
    _settings = settings;
    _controller.add(_settings);
  }
}

class MockSmsLogRepository implements SmsLogRepository {
  MockSmsLogRepository({List<SmsLog>? initial}) : _items = initial ?? [];

  final List<SmsLog> _items;
  final _controller = StreamController<List<SmsLog>>.broadcast();

  void _emit() {
    final sorted = List.of(_items)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _controller.add(sorted);
  }

  @override
  Stream<List<SmsLog>> watchAll() async* {
    final sorted = List.of(_items)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    yield sorted;
    yield* _controller.stream;
  }

  @override
  Future<SmsLog> add(SmsLog log) async {
    final stored = log.id.isEmpty
        ? log.copyWith(id: 'sms-${_items.length + 1}')
        : log;
    _items.insert(0, stored);
    _emit();
    return stored;
  }

  @override
  Future<void> update(SmsLog log) async {
    final i = _items.indexWhere((l) => l.id == log.id);
    if (i >= 0) {
      _items[i] = log;
      _emit();
    } else {
      await add(log);
    }
  }

  @override
  Future<bool> hasUnclaimedLog(String orderNo) async => _items.any(
        (l) =>
            l.orderNo == orderNo && l.type == NotificationType.unclaimedSms,
      );
}

class MockWeatherRepository implements WeatherRepository {
  @override
  Future<WeatherInfo> fetch(
    String shopLocation, {
    int turnaroundDays = 1,
  }) async =>
      const WeatherInfo(
        available: true,
        condition: 'Sunny',
        tempC: 31,
        rainExpected: true,
      );
}
