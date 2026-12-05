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

  FeedbackEntry copyWith({
    String? id,
    String? orderNo,
    String? customerName,
    int? rating,
    String? comment,
    DateTime? createdAt,
  }) =>
      FeedbackEntry(
        id: id ?? this.id,
        orderNo: orderNo ?? this.orderNo,
        customerName: customerName ?? this.customerName,
        rating: rating ?? this.rating,
        comment: comment ?? this.comment,
        createdAt: createdAt ?? this.createdAt,
      );
}
