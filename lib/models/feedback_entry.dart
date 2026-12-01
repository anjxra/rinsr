class FeedbackEntry {
  const FeedbackEntry({
    this.id = '',
    required this.orderNo,
    required this.customerName,
    required this.rating,
    required this.comment,
    required this.createdAt,
  });

  final String id;
  final String orderNo;
  final String customerName;
  final int rating;
  final String comment;
  final DateTime createdAt;
}
