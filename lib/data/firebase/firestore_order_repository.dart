import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import '../../models/enums.dart';
import '../../models/order.dart';
import '../../models/order_lookup.dart';
import '../../models/shop_profile.dart';
import '../repositories/repositories.dart';
import '../shop/shop_scope.dart';
import 'firestore_helpers.dart';

/// Multi-tenant collections under `shops/{shopId}/`:
/// - `orders/{orderNo}` (unique shop-prefixed order numbers, e.g. `K7M4-1001`)
/// - `orderLookup/{orderNo}_{mobile}` (customer-safe shop copy)
/// - `counters/orders` (next sequential order number for this shop)
/// - `bookings/{id}` (unlinked automatically when an order is deleted)
///
/// Also mirrors customer-safe lookup records to top-level
/// `globalOrderLookup/{orderNo}_{mobile}` so customers can track their order
/// with just their unique Order Number + Mobile Number (no Shop Code needed).
class FirestoreOrderRepository implements OrderRepository {
  FirestoreOrderRepository(this._shopScope, [FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final ShopScope _shopScope;
  final FirebaseFirestore _db;

  static String _cleanMobile(String mobile) =>
      mobile.replaceAll(RegExp(r'\s'), '');

  DocumentReference<Map<String, dynamic>> _shopDoc(String shopId) =>
      _db.collection('shops').doc(shopId);

  CollectionReference<Map<String, dynamic>> _orders(String shopId) =>
      _shopDoc(shopId).collection('orders');

  CollectionReference<Map<String, dynamic>> _lookup(String shopId) =>
      _shopDoc(shopId).collection('orderLookup');

  CollectionReference<Map<String, dynamic>> _globalLookup() =>
      _db.collection('globalOrderLookup');

  CollectionReference<Map<String, dynamic>> _bookings(String shopId) =>
      _shopDoc(shopId).collection('bookings');

  /// Builds a globally unique, shop-scoped order number such as `K7M4-1001`.
  static String formatShopOrderNo(
    int sequence, {
    required String shopCode,
    required String shopId,
  }) {
    final normalizedCode = ShopScope.normalizeCode(shopCode);
    final rawPrefix = normalizedCode.isNotEmpty
        ? normalizedCode
        : shopId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final prefix = rawPrefix.isEmpty
        ? ''
        : rawPrefix.substring(0, math.min(4, rawPrefix.length));
    final numPart = sequence.toString().padLeft(4, '0');
    return prefix.isEmpty ? numPart : '$prefix-$numPart';
  }

  String _requireShopId({String? emptyMessage}) {
    final id = _shopScope.activeShopId;
    if (id.isEmpty) {
      throw DomainException(
        emptyMessage ?? 'No active shop workspace is connected.',
      );
    }
    return id;
  }

  @override
  Stream<List<Order>> watchAll() => _shopScope.switchStream(
        (shopId) => _orders(shopId).snapshots().map(
              (snap) => snap.docs.map((d) => _fromMap(d.data())).toList(),
            ),
        emptyValue: const <Order>[],
      );

  @override
  Future<Order> create(Order template, {required int customerStamps}) {
    final shopId = _requireShopId();
    final shopCode = _shopScope.activeShopCode;
    final shopName = _shopScope.activeShopName;
    final counterRef = _shopDoc(shopId).collection('counters').doc('orders');
    final cleanMobile = _cleanMobile(template.mobile);

    return _db.runTransaction((tx) async {
      final counter = await tx.get(counterRef);
      final next = toInt(counter.data()?['next'], 1001);
      final orderNo = formatShopOrderNo(
        next,
        shopCode: shopCode,
        shopId: shopId,
      );
      final order = template.copyWith(
        orderNo: orderNo,
        customerName: template.customerName.trim(),
        mobile: cleanMobile,
        email: template.email.trim(),
      );
      final lookupId = OrderLookup.key(order.orderNo, order.mobile);
      final lookupPayload = {
        ..._lookupMap(
          order,
          shopId: shopId,
          shopCode: shopCode,
          shopName: shopName,
        ),
        'stamps': customerStamps,
      };

      tx.set(counterRef, {'next': next + 1});
      tx.set(_orders(shopId).doc(order.orderNo), _toMap(order));
      tx.set(_lookup(shopId).doc(lookupId), lookupPayload);
      tx.set(_globalLookup().doc(lookupId), lookupPayload);
      return order;
    });
  }

  @override
  Future<void> update(Order order) async {
    final shopId = _requireShopId();
    final shopCode = _shopScope.activeShopCode;
    final shopName = _shopScope.activeShopName;
    final normalized = order.copyWith(
      customerName: order.customerName.trim(),
      mobile: _cleanMobile(order.mobile),
      email: order.email.trim(),
    );
    final lookupId = OrderLookup.key(normalized.orderNo, normalized.mobile);
    final lookupPayload = _lookupMap(
      normalized,
      shopId: shopId,
      shopCode: shopCode,
      shopName: shopName,
    );
    final batch = _db.batch();
    batch.set(
      _orders(shopId).doc(normalized.orderNo),
      _toMap(normalized),
      SetOptions(merge: true),
    );
    batch.set(
      _lookup(shopId).doc(lookupId),
      lookupPayload,
      SetOptions(merge: true),
    );
    batch.set(
      _globalLookup().doc(lookupId),
      lookupPayload,
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  @override
  Future<void> delete(Order order) async {
    final shopId = _requireShopId();
    final cleanMobile = _cleanMobile(order.mobile);
    final lookupId = OrderLookup.key(order.orderNo, cleanMobile);
    final linkedBookings = await _bookings(shopId)
        .where('orderNo', isEqualTo: order.orderNo)
        .get();

    final batch = _db.batch();
    batch.delete(_orders(shopId).doc(order.orderNo));
    batch.delete(_lookup(shopId).doc(lookupId));
    batch.delete(_globalLookup().doc(lookupId));
    for (final doc in linkedBookings.docs) {
      batch.update(doc.reference, {
        'orderNo': '',
        'status': BookingStatus.scheduled.name,
      });
    }
    await batch.commit();
  }

  @override
  Future<OrderLookup?> lookup(String orderNo, String mobile) async {
    final id = OrderLookup.key(orderNo, mobile);
    if (id.startsWith('_') || id.endsWith('_')) return null;

    // 1) Look up globally by unique Order # + Mobile # (no Shop Code needed!).
    final globalDoc = await _globalLookup().doc(id).get();
    final globalData = globalDoc.data();
    if (globalDoc.exists && globalData != null) {
      final parsed = _lookupFromMap(globalData);
      if (parsed.shopId.isNotEmpty &&
          parsed.shopCode.isNotEmpty &&
          _shopScope.activeShopId != parsed.shopId) {
        await _shopScope.setActiveShop(
          ShopProfile(
            shopId: parsed.shopId,
            shopCode: parsed.shopCode,
            shopName: parsed.shopName.isNotEmpty
                ? parsed.shopName
                : 'My Laundry Shop',
          ),
        );
      }
      return parsed;
    }

    // 2) Backwards-compatible fallback for older orders inside the connected shop.
    final shopId = _shopScope.activeShopId;
    if (shopId.isEmpty) return null;
    final doc = await _lookup(shopId).doc(id).get();
    final d = doc.data();
    if (!doc.exists || d == null) return null;
    return _lookupFromMap(
      d,
      fallbackShopId: shopId,
      fallbackShopCode: _shopScope.activeShopCode,
      fallbackShopName: _shopScope.activeShopName,
    );
  }

  @override
  Future<void> syncStamps(String mobile, int stamps) async {
    final shopId = _requireShopId();
    final clean = _cleanMobile(mobile);
    final docs = await _lookup(shopId).where('mobile', isEqualTo: clean).get();
    if (docs.docs.isEmpty) return;
    final batch = _db.batch();
    for (final d in docs.docs) {
      batch.update(d.reference, {'stamps': stamps});
      batch.set(
        _globalLookup().doc(d.id),
        {
          ...d.data(),
          'shopId': shopId,
          'shopCode': _shopScope.activeShopCode,
          'shopName': _shopScope.activeShopName,
          'stamps': stamps,
        },
        SetOptions(merge: true),
      );
    }
    await batch.commit();
  }

  Map<String, dynamic> _toMap(Order o) => {
        'orderNo': o.orderNo,
        'customerName': o.customerName,
        'mobile': o.mobile,
        'email': o.email,
        'service': o.service.name,
        'weightKg': o.weightKg,
        'pricePerKg': o.pricePerKg,
        'rush': o.rush,
        'rushFee': o.rushFee,
        'total': o.total,
        'paymentStatus': o.paymentStatus.name,
        'status': o.status.name,
        'createdAt': fromDate(o.createdAt),
        'pickupDate': fromDate(o.pickupDate),
        'estimatedReadyDate': fromDate(o.estimatedReadyDate),
        'readyAt': o.readyAt == null ? null : fromDate(o.readyAt!),
        'receiptIssued': o.receiptIssued,
        'receiptIssuedAt':
            o.receiptIssuedAt == null ? null : fromDate(o.receiptIssuedAt!),
        'deliveryOption': o.deliveryOption.name,
        'deliveryFee': o.effectiveDeliveryFee,
        'deliveryAddress': o.deliveryAddress.trim(),
      };

  /// Only what a customer is allowed to see.
  Map<String, dynamic> _lookupMap(
    Order o, {
    required String shopId,
    required String shopCode,
    required String shopName,
  }) =>
      {
        'shopId': shopId,
        'shopCode': shopCode,
        'shopName': shopName,
        'orderNo': o.orderNo,
        'customerName': o.customerName,
        'mobile': o.mobile,
        'service': o.service.name,
        'weightKg': o.weightKg,
        'status': o.status.name,
        'estimatedReadyDate': fromDate(o.estimatedReadyDate),
        'deliveryOption': o.deliveryOption.name,
        'deliveryFee': o.effectiveDeliveryFee,
      };

  OrderLookup _lookupFromMap(
    Map<String, dynamic> d, {
    String fallbackShopId = '',
    String fallbackShopCode = '',
    String fallbackShopName = '',
  }) =>
      OrderLookup(
        orderNo: (d['orderNo'] as String?) ?? '',
        customerName: (d['customerName'] as String?) ?? '',
        mobile: (d['mobile'] as String?) ?? '',
        service:
            enumByName(ServiceType.values, d['service'], ServiceType.washFold),
        weightKg: toDouble(d['weightKg']),
        status:
            enumByName(OrderStatus.values, d['status'], OrderStatus.received),
        estimatedReadyDate: toDate(d['estimatedReadyDate']),
        stamps: toInt(d['stamps']),
        shopId: (d['shopId'] as String?) ?? fallbackShopId,
        shopCode: (d['shopCode'] as String?) ?? fallbackShopCode,
        shopName: (d['shopName'] as String?) ?? fallbackShopName,
        deliveryOption: enumByName(
          DeliveryOption.values,
          d['deliveryOption'],
          DeliveryOption.pickup,
        ),
        deliveryFee: toDouble(d['deliveryFee']),
      );

  Order _fromMap(Map<String, dynamic> d) => Order(
        orderNo: (d['orderNo'] as String?) ?? '',
        customerName: (d['customerName'] as String?) ?? '',
        mobile: (d['mobile'] as String?) ?? '',
        email: (d['email'] as String?) ?? '',
        service:
            enumByName(ServiceType.values, d['service'], ServiceType.washFold),
        weightKg: toDouble(d['weightKg']),
        pricePerKg: toDouble(d['pricePerKg']),
        rush: (d['rush'] as bool?) ?? false,
        rushFee: toDouble(d['rushFee']),
        paymentStatus: enumByName(
            PaymentStatus.values, d['paymentStatus'], PaymentStatus.unpaid),
        status: enumByName(OrderStatus.values, d['status'], OrderStatus.received),
        createdAt: toDate(d['createdAt']),
        pickupDate: toDate(d['pickupDate']),
        estimatedReadyDate: toDate(d['estimatedReadyDate']),
        readyAt: toDateOrNull(d['readyAt']),
        receiptIssued: (d['receiptIssued'] as bool?) ?? false,
        receiptIssuedAt: toDateOrNull(d['receiptIssuedAt']),
        deliveryOption: enumByName(
          DeliveryOption.values,
          d['deliveryOption'],
          DeliveryOption.pickup,
        ),
        deliveryFee: toDouble(d['deliveryFee']),
        deliveryAddress: (d['deliveryAddress'] as String?) ?? '',
      );
}
