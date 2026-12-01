enum NotificationType {
  orderCreatedSms('Order confirmation SMS'),
  readySms('Ready SMS'),
  pickedUpSms('Pickup confirmation SMS'),
  bookingReminder('Booking reminder'),
  unclaimedSms('Unclaimed reminder'),
  emailReceipt('Email receipt');

  const NotificationType(this.label);
  final String label;
}

class SmsLog {
  const SmsLog({
    required this.id,
    required this.orderNo,
    this.bookingId = '',
    required this.mobile,
    this.email = '',
    this.type = NotificationType.readySms,
    required this.message,
    required this.success,
    this.error = '',
    this.provider = 'simulated',
    required this.createdAt,
  });

  final String id;
  final String orderNo;
  final String bookingId;
  final String mobile;
  final String email;
  final NotificationType type;
  final String message;
  final bool success;
  final String error;
  final String provider;
  final DateTime createdAt;

  SmsLog copyWith({
    String? id,
    bool? success,
    String? error,
    String? provider,
    DateTime? createdAt,
  }) {
    return SmsLog(
      id: id ?? this.id,
      orderNo: orderNo,
      bookingId: bookingId,
      mobile: mobile,
      email: email,
      type: type,
      message: message,
      success: success ?? this.success,
      error: error ?? this.error,
      provider: provider ?? this.provider,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
