import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/formatters.dart';
import '../../models/customer.dart';
import '../../models/order_lookup.dart';
import '../repositories/repositories.dart';
import '../shop/shop_scope.dart';
import 'firestore_helpers.dart';

/// Multi-tenant `shops/{shopId}/customers/{docId}` with archive-only policy
/// (customers are never deleted—even changing a mobile number updates the
/// existing customer document in place and cascades to orders, orderLookup,
/// bookings, feedback, and publicReviews).
class FirestoreCustomerRepository implements CustomerRepository {
  FirestoreCustomerRepository(this._shopScope, [FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final ShopScope _shopScope;
  final FirebaseFirestore _db;

  static String _cleanMobile(String mobile) =>
      mobile.replaceAll(RegExp(r'\s'), '');

  DocumentReference<Map<String, dynamic>> _shopDoc(String shopId) =>
      _db.collection('shops').doc(shopId);

  CollectionReference<Map<String, dynamic>> _customers(String shopId) =>
      _shopDoc(shopId).collection('customers');

  String _requireShopId() {
    final id = _shopScope.activeShopId;
    if (id.isEmpty) {
      throw const DomainException('No active shop workspace is connected.');
    }
    return id;
  }

  Future<DocumentSnapshot<Map<String, dynamic>>?> _findByMobile(
    String shopId,
    String cleanMobile,
  ) async {
    final query = await _customers(shopId)
        .where('mobile', isEqualTo: cleanMobile)
        .limit(1)
        .get();
    if (query.docs.isNotEmpty) {
      return query.docs.first;
    }
    // Fallback for any legacy document keyed directly by mobile without mobile field.
    final direct = await _customers(shopId).doc(cleanMobile).get();
    if (direct.exists) {
      final storedMobile = (direct.data()?['mobile'] as String?) ?? '';
      if (storedMobile.isEmpty || _cleanMobile(storedMobile) == cleanMobile) {
        return direct;
      }
    }
    return null;
  }

  @override
  Stream<List<Customer>> watchAll() => _shopScope.switchStream(
        (shopId) => _customers(shopId).orderBy('name').snapshots().map(
              (snap) => snap.docs
                  .map((d) => Customer(
                        name: (d.data()['name'] as String?) ?? '',
                        mobile: (d.data()['mobile'] as String?) ?? d.id,
                        email: (d.data()['email'] as String?) ?? '',
                        stamps: toInt(d.data()['stamps']),
                        archived: (d.data()['archived'] as bool?) ?? false,
                        archivedAt: toDateOrNull(d.data()['archivedAt']),
                      ))
                  .toList(),
            ),
        emptyValue: const <Customer>[],
      );

  @override
  Future<bool> exists(String mobile) async {
    final shopId = _requireShopId();
    final found = await _findByMobile(shopId, _cleanMobile(mobile));
    return found != null;
  }

  @override
  Future<int> ensure(Customer c) async {
    final shopId = _requireShopId();
    final cleanMobile = _cleanMobile(c.mobile);
    final existing = await _findByMobile(shopId, cleanMobile);
    if (existing != null) {
      final data = existing.data();
      final updates = <String, dynamic>{};
      if ((data?['archived'] as bool?) == true) {
        updates['archived'] = false;
        updates['archivedAt'] = null;
      }
      if (((data?['email'] as String?) ?? '').isEmpty &&
          c.email.trim().isNotEmpty) {
        updates['email'] = c.email.trim();
      }
      if (updates.isNotEmpty) {
        await existing.reference.update(updates);
      }
      return toInt(data?['stamps']);
    }
    await _customers(shopId).doc().set({
      'name': c.name.trim(),
      'mobile': cleanMobile,
      'email': c.email.trim(),
      'stamps': c.stamps,
      'archived': false,
      'archivedAt': null,
    });
    return c.stamps;
  }

  @override
  Future<void> save(Customer c) async {
    final shopId = _requireShopId();
    final cleanMobile = _cleanMobile(c.mobile);
    final existing = await _findByMobile(shopId, cleanMobile);
    final payload = {
      'name': c.name.trim(),
      'mobile': cleanMobile,
      'email': c.email.trim(),
      'stamps': c.stamps,
      'archived': c.archived,
      'archivedAt': c.archivedAt == null ? null : fromDate(c.archivedAt!),
    };
    if (existing != null) {
      await existing.reference.update(payload);
    } else {
      await _customers(shopId).doc().set(payload);
    }
  }

  @override
  Future<void> updateProfile(String previousMobile, Customer updated) async {
    final shopId = _requireShopId();
    final oldMobile = _cleanMobile(previousMobile);
    final newMobile = _cleanMobile(updated.mobile);
    final cleanName = updated.name.trim();
    final cleanEmail = updated.email.trim();

    final existing = await _findByMobile(shopId, oldMobile);
    if (existing == null) {
      throw const DomainException('That customer record no longer exists.');
    }
    if (oldMobile != newMobile) {
      final conflict = await _findByMobile(shopId, newMobile);
      if (conflict != null && conflict.id != existing.id) {
        throw const DomainException(
          'Another customer already uses this mobile number.',
        );
      }
    }

    final shopRef = _shopDoc(shopId);
    final ordersSnap = await shopRef
        .collection('orders')
        .where('mobile', isEqualTo: oldMobile)
        .get();
    final lookupsSnap = await shopRef
        .collection('orderLookup')
        .where('mobile', isEqualTo: oldMobile)
        .get();
    final bookingsSnap = await shopRef
        .collection('bookings')
        .where('mobile', isEqualTo: oldMobile)
        .get();

    // Collect every order number linked to this customer so feedback and
    // publicReviews update cleanly even for older feedback without a mobile field.
    final relatedOrderNos = <String>{};
    for (final doc in ordersSnap.docs) {
      final no = (doc.data()['orderNo'] as String?) ?? doc.id;
      if (no.isNotEmpty) relatedOrderNos.add(no);
    }
    final feedbackSnap = await shopRef
        .collection('feedback')
        .where('mobile', isEqualTo: oldMobile)
        .get();
    for (final doc in feedbackSnap.docs) {
      final no = (doc.data()['orderNo'] as String?) ?? '';
      if (no.isNotEmpty) relatedOrderNos.add(no);
    }

    final feedbackDocs = <String, DocumentSnapshot<Map<String, dynamic>>>{};
    final publicReviewDocs = <String, DocumentSnapshot<Map<String, dynamic>>>{};
    for (final orderNo in relatedOrderNos) {
      final oldId = OrderLookup.key(orderNo, oldMobile);
      final fb = await shopRef.collection('feedback').doc(oldId).get();
      if (fb.exists) feedbackDocs[oldId] = fb;
      final pub = await shopRef.collection('publicReviews').doc(oldId).get();
      if (pub.exists) publicReviewDocs[oldId] = pub;
    }

    final batch = _db.batch();

    // 1) Update customer document in place (customers are archive-only, never deleted).
    batch.update(existing.reference, {
      'name': cleanName,
      'mobile': newMobile,
      'email': cleanEmail,
      'stamps': updated.stamps,
      'archived': updated.archived,
      'archivedAt':
          updated.archivedAt == null ? null : fromDate(updated.archivedAt!),
    });

    // 2) Cascade to orders.
    for (final doc in ordersSnap.docs) {
      batch.update(doc.reference, {
        'customerName': cleanName,
        'mobile': newMobile,
        'email': cleanEmail,
      });
    }

    // 3) Cascade to shop orderLookup AND globalOrderLookup
    //    (rekeying `{orderNo}_{mobile}` if mobile changed).
    final globalLookup = _db.collection('globalOrderLookup');
    for (final doc in lookupsSnap.docs) {
      final data = Map<String, dynamic>.from(doc.data());
      final orderNo = (data['orderNo'] as String?) ?? '';
      data['shopId'] = (data['shopId'] as String?) ?? shopId;
      data['shopCode'] = (data['shopCode'] as String?) ?? _shopScope.activeShopCode;
      data['shopName'] = (data['shopName'] as String?) ?? _shopScope.activeShopName;
      if (oldMobile == newMobile || orderNo.isEmpty) {
        batch.update(doc.reference, {
          'customerName': cleanName,
          'mobile': newMobile,
        });
        batch.set(
          globalLookup.doc(doc.id),
          {
            ...data,
            'customerName': cleanName,
            'mobile': newMobile,
          },
          SetOptions(merge: true),
        );
      } else {
        data['customerName'] = cleanName;
        data['mobile'] = newMobile;
        final newLookupId = OrderLookup.key(orderNo, newMobile);
        batch.set(shopRef.collection('orderLookup').doc(newLookupId), data);
        batch.delete(doc.reference);
        batch.set(globalLookup.doc(newLookupId), data);
        batch.delete(globalLookup.doc(doc.id));
      }
    }

    // 4) Cascade to bookings.
    for (final doc in bookingsSnap.docs) {
      batch.update(doc.reference, {
        'name': cleanName,
        'mobile': newMobile,
      });
    }

    // 5) Cascade to owner feedback.
    for (final entry in feedbackDocs.entries) {
      final doc = entry.value;
      final data = Map<String, dynamic>.from(doc.data() ?? const {});
      final orderNo = (data['orderNo'] as String?) ?? '';
      if (oldMobile == newMobile || orderNo.isEmpty) {
        batch.update(doc.reference, {
          'customerName': cleanName,
          'mobile': newMobile,
        });
      } else {
        data['customerName'] = cleanName;
        data['mobile'] = newMobile;
        final newId = OrderLookup.key(orderNo, newMobile);
        batch.set(shopRef.collection('feedback').doc(newId), data);
        batch.delete(doc.reference);
      }
    }

    // 6) Cascade to public masked reviews (never stores raw name or mobile).
    final masked = maskCustomerName(cleanName);
    for (final entry in publicReviewDocs.entries) {
      final doc = entry.value;
      final data = Map<String, dynamic>.from(doc.data() ?? const {});
      final oldKey = entry.key;
      final orderNo = oldKey.contains('_') ? oldKey.split('_').first : '';
      if (oldMobile == newMobile || orderNo.isEmpty) {
        batch.update(doc.reference, {'maskedName': masked});
      } else {
        data['maskedName'] = masked;
        final newId = OrderLookup.key(orderNo, newMobile);
        batch.set(shopRef.collection('publicReviews').doc(newId), data);
        batch.delete(doc.reference);
      }
    }

    await batch.commit();
  }

  @override
  Future<void> setArchived(String mobile, {required bool archived}) async {
    final shopId = _requireShopId();
    final existing = await _findByMobile(shopId, _cleanMobile(mobile));
    if (existing == null) return;
    await existing.reference.update({
      'archived': archived,
      'archivedAt': archived ? fromDate(DateTime.now()) : null,
    });
  }

  @override
  Future<int> addStamp(String mobile) async {
    final shopId = _requireShopId();
    final cleanMobile = _cleanMobile(mobile);
    final existing = await _findByMobile(shopId, cleanMobile);
    if (existing == null) return 0;
    await existing.reference.update({'stamps': FieldValue.increment(1)});
    final refreshed = await existing.reference.get();
    return toInt(refreshed.data()?['stamps']);
  }
}
