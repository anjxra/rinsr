import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/feedback_entry.dart';
import '../../models/order_lookup.dart';
import '../repositories/repositories.dart';
import 'firestore_helpers.dart';

/// `feedback/{orderNo}_{mobile}`: one per order, readable by the owner only.
class FirestoreFeedbackRepository implements FeedbackRepository {
  FirestoreFeedbackRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _feedback =>
      _db.collection('feedback');

  @override
  Stream<List<FeedbackEntry>> watchAll() =>
      _feedback.orderBy('createdAt', descending: true).snapshots().map(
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
          );

  @override
  Future<void> submit(FeedbackEntry e, String mobile) =>
      _feedback.doc(OrderLookup.key(e.orderNo, mobile)).set({
        'orderNo': e.orderNo,
        'customerName': e.customerName,
        'rating': e.rating,
        'comment': e.comment,
        'createdAt': fromDate(e.createdAt),
      });

  @override
  Future<void> delete(String id) => _feedback.doc(id).delete();
}
