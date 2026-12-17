import '../core/utils/formatters.dart';
import 'enums.dart';

/// What a customer may see about an order after entering the order number
/// AND the mobile number. Stored in `orderLookup/{orderNo}_{mobile}` and
/// mirrored to `globalOrderLookup/{orderNo}_{mobile}` so customers never need
/// to enter a Shop Code to track their order.
class OrderLookup {
  const OrderLookup({
    required this.orderNo,
    required this.customerName,
    required this.mobile,
    required this.service,
    required this.weightKg,
    required this.status,
    required this.estimatedReadyDate,
    required this.stamps,
    this.shopId = '',
    this.shopCode = '',
    this.shopName = '',
    this.deliveryOption = DeliveryOption.pickup,
    this.deliveryFee = 0,
  });

  final String orderNo;
  final String customerName;
  final String mobile;
  final ServiceType service;
  final double weightKg;
  final OrderStatus status;
  final DateTime estimatedReadyDate;
  final int stamps;
  final String shopId;
  final String shopCode;
  final String shopName;
  final DeliveryOption deliveryOption;
  final double deliveryFee;

  bool get isCompleted => status == OrderStatus.pickedUp;

  String get completionLabel =>
      deliveryOption.isDelivery ? 'Delivered' : 'Picked up';

  static String normalizeOrderNo(String orderNo) => orderNo
      .trim()
      .replaceAll('#', '')
      .replaceAll(RegExp(r'\s'), '')
      .toUpperCase();

  static String key(String orderNo, String mobile) =>
      '${normalizeOrderNo(orderNo)}_${mobile.replaceAll(RegExp(r'\s'), '')}';

  @override
  String toString() => 'OrderLookup($orderNo, ${shortDate(estimatedReadyDate)})';
}
