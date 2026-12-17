import '../core/constants/app_constants.dart';
import 'enums.dart';

class Order {
  const Order({
    required this.orderNo,
    required this.customerName,
    required this.mobile,
    this.email = '',
    required this.service,
    required this.weightKg,
    required this.pricePerKg,
    required this.rush,
    required this.rushFee,
    required this.paymentStatus,
    required this.status,
    required this.createdAt,
    required this.pickupDate,
    required this.estimatedReadyDate,
    this.readyAt,
    this.receiptIssued = false,
    this.receiptIssuedAt,
    this.deliveryOption = DeliveryOption.pickup,
    this.deliveryFee = 0,
    this.deliveryAddress = '',
  });

  final String orderNo;
  final String customerName;
  final String mobile;
  final String email;
  final ServiceType service;
  final double weightKg;
  final double pricePerKg;
  final bool rush;
  final double rushFee;
  final PaymentStatus paymentStatus;
  final OrderStatus status;
  final DateTime createdAt;
  final DateTime pickupDate;
  final DateTime estimatedReadyDate;
  final DateTime? readyAt;
  final bool receiptIssued;
  final DateTime? receiptIssuedAt;
  final DeliveryOption deliveryOption;
  final double deliveryFee;
  final String deliveryAddress;

  /// Effective delivery fee (₱50 for 1–5 kg, ₱100 for 6–10 kg, ₱150 for 11+ kg)
  /// when Delivery is selected, or 0 for Pickup.
  double get effectiveDeliveryFee => deliveryOption.isDelivery
      ? (deliveryFee > 0 ? deliveryFee : deliveryFeeForWeight(weightKg))
      : 0;

  /// Total = weight x price per kilo (+ rush fee + delivery fee if Delivery).
  double get total =>
      weightKg * pricePerKg + (rush ? rushFee : 0) + effectiveDeliveryFee;

  /// Final step label adapts cleanly to Pickup vs Delivery.
  String get completionLabel =>
      deliveryOption.isDelivery ? 'Delivered' : 'Picked up';

  /// Display label for the order's current status.
  String get statusLabel =>
      status == OrderStatus.pickedUp ? completionLabel : status.label;

  /// Customers can proceed to Picked up / Delivered on Ready orders only after the receipt is issued.
  bool get canMarkPickedUp => status == OrderStatus.ready && receiptIssued;

  /// Ready for more than 3 days.
  bool get isUnclaimed =>
      status == OrderStatus.ready &&
      readyAt != null &&
      DateTime.now().difference(readyAt!) >
          const Duration(days: kUnclaimedDays);

  Order copyWith({
    String? orderNo,
    String? customerName,
    String? mobile,
    String? email,
    ServiceType? service,
    double? weightKg,
    bool? rush,
    DateTime? pickupDate,
    DateTime? estimatedReadyDate,
    PaymentStatus? paymentStatus,
    OrderStatus? status,
    DateTime? readyAt,
    bool? receiptIssued,
    DateTime? receiptIssuedAt,
    DeliveryOption? deliveryOption,
    double? deliveryFee,
    String? deliveryAddress,
  }) {
    final nextWeight = weightKg ?? this.weightKg;
    final nextOption = deliveryOption ?? this.deliveryOption;
    final nextFee = deliveryFee ??
        (nextOption.isDelivery ? deliveryFeeForWeight(nextWeight) : 0.0);
    return Order(
      orderNo: orderNo ?? this.orderNo,
      customerName: customerName ?? this.customerName,
      mobile: mobile ?? this.mobile,
      email: email ?? this.email,
      service: service ?? this.service,
      weightKg: nextWeight,
      pricePerKg: pricePerKg,
      rush: rush ?? this.rush,
      rushFee: rushFee,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      status: status ?? this.status,
      createdAt: createdAt,
      pickupDate: pickupDate ?? this.pickupDate,
      estimatedReadyDate: estimatedReadyDate ?? this.estimatedReadyDate,
      readyAt: readyAt ?? this.readyAt,
      receiptIssued: receiptIssued ?? this.receiptIssued,
      receiptIssuedAt: receiptIssuedAt ?? this.receiptIssuedAt,
      deliveryOption: nextOption,
      deliveryFee: nextFee,
      deliveryAddress: deliveryAddress ?? this.deliveryAddress,
    );
  }
}
