import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/sms_log.dart';
import '../repositories/repositories.dart';
import 'firestore_helpers.dart';

/// Simulated SMS & email delivery logs stored in `sms_logs`.
class FirestoreSmsLogRepository implements SmsLogRepository {
  FirestoreSmsLogRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _logs =>
      _db.collection('sms_logs');

  @override
  Stream<List<SmsLog>> watchAll() =>
      _logs.orderBy('createdAt', descending: true).snapshots().map(
            (snap) => snap.docs.map(_fromDoc).toList(),
          );

  @override
  Future<SmsLog> add(SmsLog log) async {
    final doc = _logs.doc();
    await doc.set(_toMap(log));
    return log.copyWith(id: doc.id);
  }

  @override
  Future<void> update(SmsLog log) {
    if (log.id.isEmpty) return add(log);
    return _logs.doc(log.id).set(_toMap(log));
  }

  @override
  Future<bool> hasUnclaimedLog(String orderNo) async {
    final snap = await _logs
        .where('orderNo', isEqualTo: orderNo)
        .where('type', isEqualTo: NotificationType.unclaimedSms.name)
        .limit(1)
        .get();
    return snap.docs.isNotEmpty;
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
