import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import '../../models/enums.dart';
import '../../models/order.dart';
import '../../models/order_lookup.dart';
import '../repositories/repositories.dart';
import '../shop/shop_scope.dart';
import 'firestore_helpers.dart';

/// Multi-tenant collections under `shops/{shopId}/`:
/// - `orders/{orderNo}`
/// - `orderLookup/{orderNo}_{mobile}` (customer-safe copy)
/// - `counters/orders` (next order number)
/// - `bookings/{id}` (unlinked automatically when an order is deleted)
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

  CollectionReference<Map<String, dynamic>> _bookings(String shopId) =>
      _shopDoc(shopId).collection('bookings');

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
    final counterRef = _shopDoc(shopId).collection('counters').doc('orders');
    final cleanMobile = _cleanMobile(template.mobile);

    return _db.runTransaction((tx) async {
      final counter = await tx.get(counterRef);
      final next = toInt(counter.data()?['next'], 1001);
      final order = template.copyWith(
        orderNo: next.toString().padLeft(4, '0'),
        customerName: template.customerName.trim(),
        mobile: cleanMobile,
        email: template.email.trim(),
      );

      tx.set(counterRef, {'next': next + 1});
      tx.set(_orders(shopId).doc(order.orderNo), _toMap(order));
      tx.set(
        _lookup(shopId).doc(OrderLookup.key(order.orderNo, order.mobile)),
        {..._lookupMap(order), 'stamps': customerStamps},
      );
      return order;
    });
  }

  @override
  Future<void> update(Order order) async {
    final shopId = _requireShopId();
    final normalized = order.copyWith(
      customerName: order.customerName.trim(),
      mobile: _cleanMobile(order.mobile),
      email: order.email.trim(),
    );
    final batch = _db.batch();
    batch.set(
      _orders(shopId).doc(normalized.orderNo),
      _toMap(normalized),
      SetOptions(merge: true),
    );
    batch.set(
      _lookup(shopId)
          .doc(OrderLookup.key(normalized.orderNo, normalized.mobile)),
      _lookupMap(normalized),
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  @override
  Future<void> delete(Order order) async {
    final shopId = _requireShopId();
    final cleanMobile = _cleanMobile(order.mobile);
    final linkedBookings = await _bookings(shopId)
        .where('orderNo', isEqualTo: order.orderNo)
        .get();

    final batch = _db.batch();
    batch.delete(_orders(shopId).doc(order.orderNo));
    batch.delete(
      _lookup(shopId).doc(OrderLookup.key(order.orderNo, cleanMobile)),
    );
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
    final shopId = _requireShopId(
      emptyMessage:
          'Enter the shop’s Shop Code first so we know which laundry shop to check.',
    );
    final id = OrderLookup.key(orderNo, mobile);
    if (id.startsWith('_') || id.endsWith('_')) return null;
    final doc = await _lookup(shopId).doc(id).get();
    final d = doc.data();
    if (!doc.exists || d == null) return null;
    return OrderLookup(
      orderNo: (d['orderNo'] as String?) ?? '',
      customerName: (d['customerName'] as String?) ?? '',
      mobile: (d['mobile'] as String?) ?? '',
      service:
          enumByName(ServiceType.values, d['service'], ServiceType.washFold),
      weightKg: toDouble(d['weightKg']),
      status: enumByName(OrderStatus.values, d['status'], OrderStatus.received),
      estimatedReadyDate: toDate(d['estimatedReadyDate']),
      stamps: toInt(d['stamps']),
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
      };

  /// Only what a customer is allowed to see.
  Map<String, dynamic> _lookupMap(Order o) => {
        'orderNo': o.orderNo,
        'customerName': o.customerName,
        'mobile': o.mobile,
        'service': o.service.name,
        'weightKg': o.weightKg,
        'status': o.status.name,
        'estimatedReadyDate': fromDate(o.estimatedReadyDate),
      };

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
      );
}
