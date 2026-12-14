import 'package:flutter/foundation.dart';

import '../../data/repositories/repositories.dart';
import '../../models/feedback_entry.dart';

class FeedbackProvider extends ChangeNotifier {
  FeedbackProvider(this._repo);

  final FeedbackRepository _repo;

  Stream<List<FeedbackEntry>> watchAll() => _repo.watchAll();

  Stream<List<FeedbackEntry>> watchPublicReviews() =>
      _repo.watchPublicReviews();

  static double average(List<FeedbackEntry> entries) => entries.isEmpty
      ? 0
      : entries.fold<int>(0, (s, e) => s + e.rating) / entries.length;

  Future<void> submit({
    required String orderNo,
    required String customerName,
    required String mobile,
    required int rating,
    required String comment,
  }) {
    final entry = FeedbackEntry(
      orderNo: orderNo,
      customerName: customerName,
      rating: rating,
      comment: comment.trim(),
      createdAt: DateTime.now(),
    );
    return _repo.submit(entry, mobile);
  }

  Future<void> delete(FeedbackEntry entry) => _repo.delete(entry.id);
}
