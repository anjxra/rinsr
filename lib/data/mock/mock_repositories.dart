import 'dart:async';

import '../../core/constants/app_constants.dart';
import '../../core/utils/formatters.dart';
import '../../models/app_user.dart';
import '../../models/booking.dart';
import '../../models/customer.dart';
import '../../models/enums.dart';
import '../../models/feedback_entry.dart';
import '../../models/order.dart';
import '../../models/order_lookup.dart';
import '../../models/shop_profile.dart';
import '../../models/shop_settings.dart';
import '../../models/sms_log.dart';
import '../../models/weather_info.dart';
import '../firebase/firestore_helpers.dart';
import '../repositories/auth_repository.dart';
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
    final cleanNo = OrderLookup.normalizeOrderNo(orderNo);
    final cleanMobile = mobile.replaceAll(RegExp(r'\s'), '');
    for (final o in _items) {
      if (OrderLookup.normalizeOrderNo(o.orderNo) == cleanNo &&
          o.mobile == cleanMobile) {
        return OrderLookup(
          orderNo: o.orderNo,
          customerName: o.customerName,
          mobile: o.mobile,
          service: o.service,
          weightKg: o.weightKg,
          status: o.status,
          estimatedReadyDate: o.estimatedReadyDate,
          stamps: _stampsByMobile[cleanMobile] ?? 0,
          deliveryOption: o.deliveryOption,
          deliveryFee: o.effectiveDeliveryFee,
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
  MockCustomerRepository({
    List<Customer>? initial,
    this.ordersRepo,
    this.bookingsRepo,
    this.feedbackRepo,
  }) : _items = initial ?? seedCustomers();

  final List<Customer> _items;
  final MockOrderRepository? ordersRepo;
  final MockBookingRepository? bookingsRepo;
  final MockFeedbackRepository? feedbackRepo;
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
  Future<void> updateProfile(String previousMobile, Customer updated) async {
    final oldClean = previousMobile.replaceAll(RegExp(r'\s'), '');
    final newClean = updated.mobile.replaceAll(RegExp(r'\s'), '');
    final i = _items.indexWhere((c) => c.mobile == oldClean);
    if (i < 0) throw const DomainException('That customer no longer exists.');
    if (oldClean != newClean && _items.any((c) => c.mobile == newClean)) {
      throw const DomainException(
        'Another customer already uses this mobile number.',
      );
    }
    final normalized = updated.copyWith(
      name: updated.name.trim(),
      mobile: newClean,
      email: updated.email.trim(),
    );
    _items[i] = normalized;
    _emit();

    if (ordersRepo != null) {
      for (var k = 0; k < ordersRepo!._items.length; k++) {
        final o = ordersRepo!._items[k];
        if (o.mobile == oldClean) {
          ordersRepo!._items[k] = o.copyWith(
            customerName: normalized.name,
            mobile: normalized.mobile,
            email: normalized.email,
          );
        }
      }
      ordersRepo!._emit();
    }
    if (bookingsRepo != null) {
      for (var k = 0; k < bookingsRepo!._items.length; k++) {
        final b = bookingsRepo!._items[k];
        if (b.mobile == oldClean) {
          bookingsRepo!._items[k] = b.copyWith(
            name: normalized.name,
            mobile: normalized.mobile,
          );
        }
      }
      bookingsRepo!._emit();
    }
    if (feedbackRepo != null) {
      for (var k = 0; k < feedbackRepo!._items.length; k++) {
        final f = feedbackRepo!._items[k];
        if (f.id.endsWith('_$oldClean')) {
          feedbackRepo!._items[k] = f.copyWith(
            id: OrderLookup.key(f.orderNo, normalized.mobile),
            customerName: normalized.name,
          );
        }
      }
      feedbackRepo!._emit();
    }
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
  Stream<List<FeedbackEntry>> watchPublicReviews() => watchAll();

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

class MockShopRepository implements ShopRepository {
  MockShopRepository({List<ShopProfile>? initial})
      : _shops = {
          for (final s in initial ??
              const [
                ShopProfile(
                  shopId: 'shop_owner_1',
                  shopCode: 'RN1001',
                  shopName: 'Rinsr Laundry',
                  ownerUid: 'owner_1',
                ),
              ])
            s.shopCode.toUpperCase(): s,
        };

  final Map<String, ShopProfile> _shops;

  @override
  Future<ShopProfile?> findByCode(String shopCode) async =>
      _shops[shopCode.trim().toUpperCase()];

  @override
  Future<void> updateShopName({
    required String shopId,
    required String shopCode,
    required String shopName,
  }) async {
    final key = shopCode.trim().toUpperCase();
    final existing = _shops[key];
    if (existing != null) {
      _shops[key] = existing.copyWith(shopName: shopName);
    }
  }
}

class MockAuthRepository implements AuthRepository, UserRepository {
  MockAuthRepository({List<AppUser>? initialUsers, AppUser? signedInUser})
      : _users = initialUsers ??
            [
              const AppUser(
                uid: 'owner_1',
                email: 'owner@rinsr.com',
                name: 'Shop Owner',
                role: UserRole.owner,
                allowGoogle: true,
                active: true,
              ),
              const AppUser(
                uid: 'staff_1',
                email: 'staff@rinsr.com',
                name: 'Front Desk Staff',
                role: UserRole.staff,
                allowGoogle: true,
                active: true,
              ),
            ],
        _current = signedInUser;

  final List<AppUser> _users;
  final Map<String, String> _passwords = {
    'owner@rinsr.com': 'owner123',
    'staff@rinsr.com': 'staff123',
  };
  final _controller = StreamController<List<AppUser>>.broadcast();
  AppUser? _current;

  void _emit() => _controller.add(List.unmodifiable(_users));

  @override
  bool get supportsDirectPasswordChange => true;

  @override
  bool get supportsEmailEdit => true;

  @override
  Future<AppUser?> restore() async => _current;

  @override
  Future<bool> hasAnyUser() async => _users.isNotEmpty;

  @override
  Future<AppUser> createInitialOwner({
    required String name,
    required String email,
    required String password,
    bool allowGoogle = true,
    String shopName = '',
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final created = AppUser(
      uid: 'usr_${_users.length + 1}',
      email: cleanEmail,
      name: name.trim(),
      role: UserRole.owner,
      allowGoogle: allowGoogle,
      active: true,
    );
    _users.add(created);
    _passwords[cleanEmail] = password;
    _current = created;
    _emit();
    return created;
  }

  @override
  Future<AppUser> signIn(String email, String password) async {
    final cleanEmail = email.trim().toLowerCase();
    final found = _users.where((u) => u.email.toLowerCase() == cleanEmail);
    if (found.isEmpty || _passwords[cleanEmail] != password) {
      throw const AuthFailure('Wrong email or password. Please try again.');
    }
    final user = found.first;
    if (!user.active) {
      throw const AuthFailure('This account has been disabled.');
    }
    _current = user;
    return user;
  }

  @override
  Future<AppUser?> signInWithGoogle() async {
    final found = _users.where((u) => u.allowGoogle && u.active);
    if (found.isEmpty) {
      throw const AuthFailure('No Google account enabled.');
    }
    _current = found.first;
    return _current;
  }

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> signOut() async {
    _current = null;
  }

  @override
  Stream<List<AppUser>> watchAll() async* {
    yield List.unmodifiable(_users);
    yield* _controller.stream;
  }

  @override
  Future<List<AppUser>> listAll() async => List.unmodifiable(_users);

  @override
  Future<AppUser?> findByUid(String uid) async {
    for (final u in _users) {
      if (u.uid == uid) return u;
    }
    return null;
  }

  @override
  Future<AppUser> createUser({
    required String name,
    required String email,
    required UserRole role,
    String password = '',
    bool allowGoogle = false,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (_users.any((u) => u.email.toLowerCase() == cleanEmail)) {
      throw const AuthFailure('An account with this email already exists.');
    }
    final created = AppUser(
      uid: 'usr_${_users.length + 1}',
      email: cleanEmail,
      name: name.trim(),
      role: role,
      allowGoogle: allowGoogle,
      active: true,
      hasPassword: password.isNotEmpty,
      createdAt: DateTime.now(),
    );
    _users.add(created);
    if (password.isNotEmpty) _passwords[cleanEmail] = password;
    _emit();
    return created;
  }

  @override
  Future<AppUser> updateUser({
    required AppUser user,
    String? newPassword,
    String? actingUid,
  }) async {
    final idx = _users.indexWhere((u) => u.uid == user.uid);
    if (idx < 0) throw const AuthFailure('That user account no longer exists.');
    if (!(user.role == UserRole.owner && user.active)) {
      final otherOwners = _users
          .where((u) => u.uid != user.uid && u.role == UserRole.owner && u.active)
          .length;
      if (otherOwners == 0) {
        throw const AuthFailure(
          'At least one active owner account is required.',
        );
      }
    }
    _users[idx] = user;
    if (newPassword != null && newPassword.isNotEmpty) {
      _passwords[user.email.toLowerCase()] = newPassword;
    }
    _emit();
    return user;
  }

  @override
  Future<void> deleteUser({required String uid, required String actingUid}) async {
    if (uid == actingUid) {
      throw const AuthFailure(
        'You cannot delete the account currently signed in.',
      );
    }
    final target = await findByUid(uid);
    if (target != null && target.role == UserRole.owner && target.active) {
      final otherOwners = _users
          .where((u) => u.uid != uid && u.role == UserRole.owner && u.active)
          .length;
      if (otherOwners == 0) {
        throw const AuthFailure(
          'At least one active owner account is required.',
        );
      }
    }
    _users.removeWhere((u) => u.uid == uid);
    _emit();
  }
}
