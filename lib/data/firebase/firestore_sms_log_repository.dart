import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/sms_log.dart';
import '../repositories/repositories.dart';
import '../shop/shop_scope.dart';
import 'firestore_helpers.dart';

/// Multi-tenant SMS & email delivery logs stored in `shops/{shopId}/sms_logs`.
class FirestoreSmsLogRepository implements SmsLogRepository {
  FirestoreSmsLogRepository(this._shopScope, [FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final ShopScope _shopScope;
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _logs(String shopId) =>
      _db.collection('shops').doc(shopId).collection('sms_logs');

  String _requireShopId() {
    final id = _shopScope.activeShopId;
    if (id.isEmpty) {
      throw const DomainException('No active shop workspace is connected.');
    }
    return id;
  }

  @override
  Stream<List<SmsLog>> watchAll() => _shopScope.switchStream(
        (shopId) => _logs(shopId)
            .orderBy('createdAt', descending: true)
            .snapshots()
            .map((snap) => snap.docs.map(_fromDoc).toList()),
        emptyValue: const <SmsLog>[],
      );

  @override
  Future<SmsLog> add(SmsLog log) async {
    final shopId = _requireShopId();
    final doc = _logs(shopId).doc();
    await doc.set(_toMap(log));
    return log.copyWith(id: doc.id);
  }

  @override
  Future<void> update(SmsLog log) {
    final shopId = _requireShopId();
    if (log.id.isEmpty) return add(log);
    return _logs(shopId).doc(log.id).set(_toMap(log));
  }

  @override
  Future<bool> hasUnclaimedLog(String orderNo) async {
    final shopId = _shopScope.activeShopId;
    if (shopId.isEmpty) return false;
    final snap = await _logs(shopId)
        .where('orderNo', isEqualTo: orderNo)
        .get();
    return snap.docs.any(
      (d) => d.data()['type'] == NotificationType.unclaimedSms.name,
    );
  }

  Map<String, dynamic> _toMap(SmsLog log) => {
        'orderNo': log.orderNo,
        'bookingId': log.bookingId,
        'mobile': log.mobile,
        'email': log.email,
        'type': log.type.name,
        'message': log.message,
        'success': log.success,
        'error': log.error,
        'provider': log.provider,
        'createdAt': fromDate(log.createdAt),
      };

  SmsLog _fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    return SmsLog(
      id: doc.id,
      orderNo: (d['orderNo'] as String?) ?? '',
      bookingId: (d['bookingId'] as String?) ?? '',
      mobile: (d['mobile'] as String?) ?? '',
      email: (d['email'] as String?) ?? '',
      type: enumByName(
        NotificationType.values,
        d['type'],
        NotificationType.readySms,
      ),
      message: (d['message'] as String?) ?? '',
      success: (d['success'] as bool?) ?? false,
      error: (d['error'] as String?) ?? '',
      provider: (d['provider'] as String?) ?? 'simulated',
      createdAt: toDate(d['createdAt']),
    );
  }
}
