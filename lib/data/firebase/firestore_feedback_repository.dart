import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/formatters.dart';
import '../../models/feedback_entry.dart';
import '../../models/order_lookup.dart';
import '../repositories/repositories.dart';
import '../shop/shop_scope.dart';
import 'firestore_helpers.dart';

/// Multi-tenant feedback under `shops/{shopId}/`:
/// - `feedback/{orderNo}_{mobile}`: full review (owner/staff view)
/// - `publicReviews/{orderNo}_{mobile}`: public masked review shown on Login
///   screen (contains ONLY `maskedName`, `rating`, `comment`, `createdAt`).
class FirestoreFeedbackRepository implements FeedbackRepository {
  FirestoreFeedbackRepository(this._shopScope, [FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final ShopScope _shopScope;
  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _shopDoc(String shopId) =>
      _db.collection('shops').doc(shopId);

  CollectionReference<Map<String, dynamic>> _feedback(String shopId) =>
      _shopDoc(shopId).collection('feedback');

  CollectionReference<Map<String, dynamic>> _publicReviews(String shopId) =>
      _shopDoc(shopId).collection('publicReviews');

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
  Stream<List<FeedbackEntry>> watchAll() => _shopScope.switchStream(
        (shopId) => _feedback(shopId)
            .orderBy('createdAt', descending: true)
            .snapshots()
            .map(
              (snap) => snap.docs
                  .map((d) => FeedbackEntry(
                        id: d.id,
                        orderNo: (d['orderNo'] as String?) ?? '',
                        customerName: (d['customerName'] as String?) ?? '',
                        rating: toInt(d['rating']),
                        comment: (d['comment'] as String?) ?? '',
                        createdAt: toDate(d['createdAt']),
                      ))
                  .toList(),
            ),
        emptyValue: const <FeedbackEntry>[],
      );

  @override
  Stream<List<FeedbackEntry>> watchPublicReviews() => _shopScope.switchStream(
        (shopId) => _publicReviews(shopId)
            .orderBy('createdAt', descending: true)
            .limit(10)
            .snapshots()
            .map(
              (snap) => snap.docs
                  .map((d) => FeedbackEntry(
                        id: d.id,
                        orderNo: '',
                        customerName:
                            (d['maskedName'] as String?) ?? 'C*******',
                        rating: toInt(d['rating']),
                        comment: (d['comment'] as String?) ?? '',
                        createdAt: toDate(d['createdAt']),
                      ))
                  .toList(),
            ),
        emptyValue: const <FeedbackEntry>[],
      );

  @override
  Future<void> submit(FeedbackEntry e, String mobile) async {
    final shopId = _requireShopId(
      emptyMessage: 'Connect a Shop Code before submitting feedback.',
    );
    final cleanMobile = mobile.replaceAll(RegExp(r'\s'), '');
    final id = OrderLookup.key(e.orderNo, cleanMobile);
    final ts = fromDate(e.createdAt);

    final batch = _db.batch();
    batch.set(_feedback(shopId).doc(id), {
      'orderNo': e.orderNo,
      'customerName': e.customerName.trim(),
      'mobile': cleanMobile,
      'rating': e.rating,
      'comment': e.comment.trim(),
      'createdAt': ts,
    });
    batch.set(_publicReviews(shopId).doc(id), {
      'maskedName': maskCustomerName(e.customerName),
      'rating': e.rating,
      'comment': e.comment.trim(),
      'createdAt': ts,
    });
    await batch.commit();
  }

  @override
  Future<void> delete(String id) async {
    final shopId = _requireShopId();
    final batch = _db.batch();
    batch.delete(_feedback(shopId).doc(id));
    batch.delete(_publicReviews(shopId).doc(id));
    await batch.commit();
  }
}
