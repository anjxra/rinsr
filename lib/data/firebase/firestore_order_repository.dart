import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import '../../models/enums.dart';
import '../../models/order.dart';
import '../../models/order_lookup.dart';
import '../repositories/repositories.dart';
import 'firestore_helpers.dart';

/// Collections: `orders/{orderNo}`, `orderLookup/{orderNo}_{mobile}` (the
/// customer-safe copy) and `counters/orders` (next order number).
class FirestoreOrderRepository implements OrderRepository {
  FirestoreOrderRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _orders =>
      _db.collection('orders');
  CollectionReference<Map<String, dynamic>> get _lookup =>
      _db.collection('orderLookup');

  @override
  Stream<List<Order>> watchAll() => _orders
      .snapshots()
      .map((snap) => snap.docs.map((d) => _fromMap(d.data())).toList());

  @override
  Future<Order> create(Order template, {required int customerStamps}) {
    return _db.runTransaction((tx) async {
      final counterRef = _db.collection('counters').doc('orders');
      final counter = await tx.get(counterRef);
      final next = toInt(counter.data()?['next'], 1001);
      final order = template.copyWith(orderNo: next.toString().padLeft(4, '0'));

      tx.set(counterRef, {'next': next + 1});
      tx.set(_orders.doc(order.orderNo), _toMap(order));
      tx.set(
        _lookup.doc(OrderLookup.key(order.orderNo, order.mobile)),
        {..._lookupMap(order), 'stamps': customerStamps},
      );
      return order;
    });
  }

  @override
  Future<void> update(Order order) async {
    final batch = _db.batch();
    batch.update(_orders.doc(order.orderNo), _toMap(order));
    batch.set(
      _lookup.doc(OrderLookup.key(order.orderNo, order.mobile)),
      _lookupMap(order),
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  @override
  Future<void> delete(Order order) async {
    final batch = _db.batch();
    batch.delete(_orders.doc(order.orderNo));
    batch.delete(_lookup.doc(OrderLookup.key(order.orderNo, order.mobile)));
    await batch.commit();
  }

  @override
  Future<OrderLookup?> lookup(String orderNo, String mobile) async {
    final id = OrderLookup.key(orderNo, mobile);
    if (id.startsWith('_') || id.endsWith('_')) return null;
    final doc = await _lookup.doc(id).get();
    final d = doc.data();
    if (!doc.exists || d == null) return null;
    return OrderLookup(
      orderNo: (d['orderNo'] as String?) ?? '',
      customerName: (d['customerName'] as String?) ?? '',
      mobile: (d['mobile'] as String?) ?? '',
      service: enumByName(ServiceType.values, d['service'], ServiceType.washFold),
      weightKg: toDouble(d['weightKg']),
      status: enumByName(OrderStatus.values, d['status'], OrderStatus.received),
      estimatedReadyDate: toDate(d['estimatedReadyDate']),
      stamps: toInt(d['stamps']),
    );
  }

  @override
  Future<void> syncStamps(String mobile, int stamps) async {
    final docs = await _lookup.where('mobile', isEqualTo: mobile).get();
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
