import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/utils/formatters.dart';
import '../../data/repositories/notification_gateway.dart';
import '../../data/repositories/repositories.dart';
import '../../models/booking.dart';
import '../../models/order.dart';
import '../../models/sms_log.dart';

/// Manages automatic SMS (via Android SIM) and receipt email logs
/// persisted in Firestore's `sms_logs` collection.
class SmsProvider extends ChangeNotifier {
  SmsProvider(
    this._repo,
    this._gateway, {
    this.shopNameResolver,
  });

  final SmsLogRepository _repo;
  final NotificationGateway _gateway;
  final String Function()? shopNameResolver;

  String get _shopName {
    final resolved = shopNameResolver?.call().trim() ?? '';
    return resolved.isEmpty ? 'Our Laundry Shop' : resolved;
  }

  StreamSubscription<List<SmsLog>>? _sub;
  List<SmsLog> _logs = [];
  bool _logsLoaded = false;
  final Map<String, SmsLog> _localFallback = {};
  final Set<String> _checkedUnclaimed = {};
  final Set<String> _dispatchedBookings = {};
  bool _checkingUnclaimed = false;
  bool _sendingBookingSms = false;
  SmsLog? _lastBookingLog;

  List<SmsLog> get logs => List.unmodifiable(_logs);
  bool get sendingBookingSms => _sendingBookingSms;
  SmsLog? get lastBookingLog => _lastBookingLog;

  Future<bool> ensurePermission() => _gateway.ensureSmsPermission();

  static String _asciiSms(String value) => value
      .replaceAll('₱', 'PHP ')
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .replaceAll('·', '-')
      .replaceAll('’', "'")
      .replaceAll('‘', "'");

  void startWatching() {
    if (_sub != null) return;
    _sub = _repo.watchAll().listen(
      (list) {
        _logs = list;
        _logsLoaded = true;
        notifyListeners();
      },
      onError: (_) {},
    );
  }

  void stopWatching() {
    _sub?.cancel();
    _sub = null;
    _logs = [];
    _logsLoaded = false;
    _localFallback.clear();
    _checkedUnclaimed.clear();
    _dispatchedBookings.clear();
    _sendingBookingSms = false;
    _lastBookingLog = null;
    notifyListeners();
  }

  void restartWatching() {
    stopWatching();
    startWatching();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  SmsLog? latestFor(
    String orderNo, {
    NotificationType type = NotificationType.readySms,
  }) {
    for (final log in _logs) {
      if (log.orderNo == orderNo && log.type == type) return log;
    }
    if (type == NotificationType.readySms) {
      return _localFallback[orderNo];
    }
    return null;
  }

  Future<SmsLog> sendOrderCreatedSms(Order order) async {
    final shop = _shopName;
    final message = _asciiSms(
      '$shop: Hi ${order.customerName}, Order #${order.orderNo} (${kgText(order.weightKg)}kg ${order.service.label}, ${peso(order.total)}) received. Est. ready: ${longDate(order.estimatedReadyDate)}.',
    );
    final result = await _gateway.sendSms(
      mobile: order.mobile,
      message: message,
    );
    return _persist(
      SmsLog(
        id: '',
        orderNo: order.orderNo,
        mobile: order.mobile,
        type: NotificationType.orderCreatedSms,
        message: message,
        success: result.success,
        error: result.error,
        provider: result.provider,
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<SmsLog> sendReadySms(Order order, {SmsLog? retryLog}) async {
    final shop = _shopName;
    final readyText = order.deliveryOption.isDelivery
        ? 'is ready for delivery.'
        : 'is ready for pickup or delivery.';
    final message = _asciiSms(
      '$shop: Your laundry (Order #${order.orderNo}) $readyText',
    );
    final result = await _gateway.sendSms(
      mobile: order.mobile,
      message: message,
    );
    final log = SmsLog(
      id: retryLog?.id ?? '',
      orderNo: order.orderNo,
      mobile: order.mobile,
      type: NotificationType.readySms,
      message: message,
      success: result.success,
      error: result.error,
      provider: result.provider,
      createdAt: DateTime.now(),
    );
    return _persist(log, isRetry: retryLog != null);
  }

  Future<SmsLog> sendPickedUpSms(Order order) async {
    final shop = _shopName;
    final doneVerb = order.deliveryOption.isDelivery
        ? 'has been delivered'
        : 'has been picked up';
    final message = _asciiSms(
      '$shop: Order #${order.orderNo} $doneVerb. Thank you for choosing $shop!',
    );
    final result = await _gateway.sendSms(
      mobile: order.mobile,
      message: message,
    );
    return _persist(
      SmsLog(
        id: '',
        orderNo: order.orderNo,
        mobile: order.mobile,
        type: NotificationType.pickedUpSms,
        message: message,
        success: result.success,
        error: result.error,
        provider: result.provider,
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<SmsLog> sendBookingReminder(Booking booking, {SmsLog? retryLog}) async {
    final key = booking.docId ?? booking.id;
    _dispatchedBookings.add(key);
    _dispatchedBookings.add(booking.id);
    _sendingBookingSms = true;
    notifyListeners();

    final shop = _shopName;
    final message = _asciiSms(
      '$shop: Hi ${booking.name}, your ${booking.type.shortLabel.toLowerCase()} booking for ${longDate(booking.date)} (${booking.slot}) is confirmed.',
    );
    final result = await _gateway.sendSms(
      mobile: booking.mobile,
      message: message,
    );
    final saved = await _persist(
      SmsLog(
        id: retryLog?.id ?? '',
        orderNo: '',
        bookingId: booking.id,
        mobile: booking.mobile,
        type: NotificationType.bookingReminder,
        message: message,
        success: result.success,
        error: result.error,
        provider: result.provider,
        createdAt: DateTime.now(),
      ),
      isRetry: retryLog != null,
    );
    _lastBookingLog = saved;
    _sendingBookingSms = false;
    notifyListeners();
    return saved;
  }

  /// Sends unsent booking confirmation SMS messages via the shop phone's SIM
  /// when a customer books from another phone without SMS permission.
  Future<int> dispatchPendingBookingReminders(List<Booking> bookings) async {
    if (!_logsLoaded) return 0;
    final today = dateOnly(DateTime.now());
    var sent = 0;
    for (final b in bookings) {
      if (dateOnly(b.date).isBefore(today)) continue;
      final key = b.docId ?? b.id;
      if (_dispatchedBookings.contains(key) ||
          _dispatchedBookings.contains(b.id)) {
        continue;
      }
      final alreadySent = _logs.any((l) =>
          l.type == NotificationType.bookingReminder &&
          (l.bookingId == b.id || l.bookingId == key) &&
          l.success);
      if (alreadySent) {
        _dispatchedBookings.add(key);
        _dispatchedBookings.add(b.id);
        continue;
      }
      final failedDueToCustomerPermission = _logs.any((l) =>
          l.type == NotificationType.bookingReminder &&
          (l.bookingId == b.id || l.bookingId == key) &&
          !l.success &&
          l.error.toLowerCase().contains('permission'));
      final noLogYet = !_logs.any((l) =>
          l.type == NotificationType.bookingReminder &&
          (l.bookingId == b.id || l.bookingId == key));
      if (!failedDueToCustomerPermission && !noLogYet) {
        _dispatchedBookings.add(key);
        continue;
      }
      _dispatchedBookings.add(key);
      _dispatchedBookings.add(b.id);
      final log = await sendBookingReminder(b);
      if (log.success) sent++;
    }
    return sent;
  }

  /// Daily check for orders Ready for more than 3 days.
  Future<int> checkUnclaimedOrders(List<Order> orders) async {
    if (_checkingUnclaimed) return 0;
    _checkingUnclaimed = true;
    var sent = 0;
    try {
      for (final order in orders) {
        if (!order.isUnclaimed) continue;
        if (_checkedUnclaimed.contains(order.orderNo)) continue;
        _checkedUnclaimed.add(order.orderNo);

        final alreadyLogged = _logs.any((l) =>
                l.orderNo == order.orderNo &&
                l.type == NotificationType.unclaimedSms) ||
            await _repo.hasUnclaimedLog(order.orderNo);
        if (alreadyLogged) continue;

        final shop = _shopName;
        final message = _asciiSms(
          '$shop: Reminder - Order #${order.orderNo} has been ready for pickup for over 3 days.',
        );
        final result = await _gateway.sendSms(
          mobile: order.mobile,
          message: message,
        );
        final saved = await _persist(
          SmsLog(
            id: '',
            orderNo: order.orderNo,
            mobile: order.mobile,
            type: NotificationType.unclaimedSms,
            message: message,
            success: result.success,
            error: result.error,
            provider: result.provider,
            createdAt: DateTime.now(),
          ),
        );
        if (saved.success) sent++;
      }
    } catch (_) {
      // Do not interrupt Dashboard rendering if background log check fails.
    } finally {
      _checkingUnclaimed = false;
    }
    return sent;
  }

  Future<SmsLog> sendEmailReceipt(Order order) async {
    final shop = _shopName;
    final email = order.email.trim();
    final rushAmount = order.rush ? order.rushFee : 0.0;
    final deliveryLine = order.deliveryOption.isDelivery
        ? 'Fulfillment: Delivery (${peso(order.effectiveDeliveryFee)})\n'
            '${order.deliveryAddress.trim().isNotEmpty ? 'Delivery address: ${order.deliveryAddress.trim()}\n' : ''}'
        : 'Fulfillment: Pickup (Free)\n';
    final message = _asciiSms(
      'Hi ${order.customerName},\n'
      'Here is your official digital receipt from $shop for Order #${order.orderNo}.\n\n'
      'Service: ${order.service.label}\n'
      'Weight: ${kgText(order.weightKg)} kg\n'
      'Price per kilo: ${peso(order.pricePerKg)}\n'
      'Rush fee: ${peso(rushAmount)}\n'
      '$deliveryLine'
      'Total: ${peso(order.total)}\n'
      'Payment: ${order.paymentStatus.label}\n'
      'Estimated ready: ${longDate(order.estimatedReadyDate)}\n\n'
      'Thank you for choosing $shop!',
    );
    final result = await _gateway.sendEmail(
      email: email,
      subject: '$shop Receipt - Order #${order.orderNo}',
      body: message,
      senderName: shop,
    );
    return _persist(
      SmsLog(
        id: '',
        orderNo: order.orderNo,
        mobile: order.mobile,
        email: email,
        type: NotificationType.emailReceipt,
        message: message,
        success: result.success,
        error: result.error,
        provider: result.provider,
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<SmsLog> _persist(SmsLog log, {bool isRetry = false}) async {
    try {
      final SmsLog saved;
      if (isRetry && log.id.isNotEmpty) {
        await _repo.update(log);
        saved = log;
      } else {
        saved = await _repo.add(log);
      }
      if (saved.type == NotificationType.readySms) {
        if (saved.success) {
          _localFallback.remove(saved.orderNo);
        } else {
          _localFallback[saved.orderNo] = saved;
        }
      }
      _upsertLocal(saved);
      notifyListeners();
      return saved;
    } catch (_) {
      // If the SIM already delivered the SMS, preserve success in-memory rather
      // than falsely telling the user the SMS failed.
      if (log.success) {
        final localSaved = log.id.isEmpty
            ? log.copyWith(id: 'local-${DateTime.now().microsecondsSinceEpoch}')
            : log;
        if (localSaved.type == NotificationType.readySms) {
          _localFallback.remove(localSaved.orderNo);
        }
        _upsertLocal(localSaved);
        notifyListeners();
        return localSaved;
      }
      final failed = log.copyWith(
        success: false,
        error: log.error.isNotEmpty
            ? log.error
            : 'Check the mobile number or the internet connection, then try again.',
      );
      if (failed.type == NotificationType.readySms) {
        _localFallback[failed.orderNo] = failed;
      }
      notifyListeners();
      return failed;
    }
  }

  void _upsertLocal(SmsLog log) {
    final i = _logs.indexWhere((l) => l.id == log.id);
    if (i >= 0) {
      _logs = [
        for (var k = 0; k < _logs.length; k++) k == i ? log : _logs[k],
      ];
    } else {
      _logs = [log, ..._logs];
    }
  }
}
