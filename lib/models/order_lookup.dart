import '../core/utils/formatters.dart';
import 'enums.dart';

/// What a customer may see about an order after entering the order number
/// AND the mobile number. Stored in `orderLookup/{orderNo}_{mobile}`.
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
  });

  final String orderNo;
  final String customerName;
  final String mobile;
  final ServiceType service;
  final double weightKg;
  final OrderStatus status;
  final DateTime estimatedReadyDate;
  final int stamps;

  static String key(String orderNo, String mobile) =>
      '${orderNo.trim().replaceAll('#', '')}_${mobile.replaceAll(RegExp(r'\s'), '')}';

  @override
  String toString() => 'OrderLookup($orderNo, ${shortDate(estimatedReadyDate)})';
}
