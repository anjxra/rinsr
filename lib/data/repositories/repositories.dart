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

/// Small storage interfaces. Widgets never call Firebase directly.
abstract class OrderRepository {
  /// Live list of all orders (staff and owner only).
  Stream<List<Order>> watchAll();

  /// Saves a new order with the next order number and returns it.
  /// [customerStamps] is copied to the customer's lookup document.
  Future<Order> create(Order template, {required int customerStamps});

  Future<void> update(Order order);

  Future<void> delete(Order order);

  /// Customer lookup: needs the order number AND the mobile number.
  Future<OrderLookup?> lookup(String orderNo, String mobile);

  /// Keeps the stamp count shown to customers in step with the customer.
  Future<void> syncStamps(String mobile, int stamps);
}

abstract class CustomerRepository {
  Stream<List<Customer>> watchAll();
  Future<bool> exists(String mobile);
  Future<int> ensure(Customer customer);
  Future<void> save(Customer customer);
  Future<void> updateProfile(String previousMobile, Customer updated);
  Future<void> setArchived(String mobile, {required bool archived});

  /// Adds one stamp and returns the new total.
  Future<int> addStamp(String mobile);
}

class DomainException implements Exception {
  const DomainException(this.message);
  final String message;

  @override
  String toString() => message;
}

class SlotFullException implements Exception {
  const SlotFullException();
}

class BookingAlreadyOrderedException implements Exception {
  const BookingAlreadyOrderedException(this.orderNo);
  final String orderNo;
}

abstract class BookingRepository {
  /// Number of bookings per slot, keyed by `yyyy-MM-dd_slotIndex`.
  Stream<Map<String, int>> watchSlotCounts();

  /// All bookings ordered by date and creation time (staff and owner only).
  Stream<List<Booking>> watchAll();

  /// Bookings of one day (staff and owner only).
  Stream<List<Booking>> watchForDate(DateTime date);

  Future<Booking?> byId(String bookingId);

  /// Uses a transaction. Throws [SlotFullException] when the slot is full.
  Future<Booking> book({
    required BookingType type,
    required DateTime date,
    required String slot,
    required String name,
    required String mobile,
    required String address,
  });

  Future<void> updateStatus(Booking booking, BookingStatus status);

  /// Attaches an order to a booking in a transaction.
  /// Throws [BookingAlreadyOrderedException] if an order is already linked.
  Future<void> attachOrder(String bookingId, String orderNo);

  Future<void> delete(Booking booking);
}

abstract class FeedbackRepository {
  /// Owner only (full feedback with real customer name & order number).
  Stream<List<FeedbackEntry>> watchAll();

  /// Public customer-safe reviews (masked names) shown on the Login screen.
  Stream<List<FeedbackEntry>> watchPublicReviews() => watchAll();

  /// Customers send feedback without an account. One per order.
  Future<void> submit(FeedbackEntry entry, String mobile);

  Future<void> delete(String id);
}

abstract class ShopRepository {
  Future<ShopProfile?> findByCode(String shopCode);
  Future<void> updateShopName({
    required String shopId,
    required String shopCode,
    required String shopName,
  });
}

abstract class SettingsRepository {
  Stream<ShopSettings> watch();
  Future<void> save(ShopSettings settings);
}

abstract class SmsLogRepository {
  Stream<List<SmsLog>> watchAll();
  Future<SmsLog> add(SmsLog log);
  Future<void> update(SmsLog log);
  Future<bool> hasUnclaimedLog(String orderNo);
}

abstract class WeatherRepository {
  Future<WeatherInfo> fetch(String shopLocation, {int turnaroundDays = 1});
}
