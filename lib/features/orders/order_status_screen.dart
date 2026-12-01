import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/confirm_delete_dialog.dart';
import '../../core/widgets/detail_row.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/section_title.dart';
import '../../core/widgets/status_chip.dart';
import '../../core/widgets/status_timeline.dart';
import '../../models/enums.dart';
import '../../models/order.dart';
import '../customers/customers_provider.dart';
import '../notifications/sms_provider.dart';
import 'orders_provider.dart';
import 'widgets/confirm_pickup_dialog.dart';
import 'widgets/orders_stream_builder.dart';

class OrderStatusScreen extends StatelessWidget {
  const OrderStatusScreen({super.key});

  Future<void> _deleteOrder(BuildContext context, Order order) async {
    final confirmed = await showConfirmDeleteDialog(
      context,
      title: 'Delete order #${order.orderNo}?',
      message: 'This removes the order for ${order.customerName} permanently.',
    );
    if (!confirmed || !context.mounted) return;
    final navigator = Navigator.of(context);
    try {
      await context.read<OrdersProvider>().delete(order);
      if (!context.mounted) return;
      showMessage(context, 'Order #${order.orderNo} deleted.');
      navigator.popUntil(
        (r) =>
            r.settings.name != Routes.orderStatus &&
            r.settings.name != Routes.receipt &&
            r.settings.name != Routes.notifications,
      );
    } catch (e) {
      if (context.mounted) showMessage(context, friendlyError(e), error: true);
    }
  }

  Widget? _buildBottomAction(BuildContext context, Order order) {
    final next = order.status.next;
    if (next == null) return null;
    if (order.status == OrderStatus.ready && !order.receiptIssued) {
      return PrimaryButton(
        label: 'Issue receipt',
        icon: Icons.receipt_long_outlined,
        onPressed: () => Navigator.pushNamed(
          context,
          Routes.receipt,
          arguments: order.orderNo,
        ),
      );
    }
    return PrimaryButton(
      label: 'Mark as ${next.label}',
      onPressed: () => advanceOrder(context, order),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orderNo = ModalRoute.of(context)!.settings.arguments as String;
    return OrdersStreamBuilder(
      withScaffold: true,
      builder: (context, allOrders) {
        final order = OrdersProvider.byNo(allOrders, orderNo);
        if (order == null) {
          return const PageScaffold(
            title: 'Order',
            children: [Text('This order could not be found.')],
          );
        }

        final readyHint =
            order.status == OrderStatus.ready && !order.receiptIssued
            ? 'SMS sent · Issue receipt to proceed to Picked up'
            : order.receiptIssued
            ? 'Receipt issued · ready to mark as picked up'
            : 'SMS is sent to the customer';

        return PageScaffold(
          title: 'Order #${order.orderNo}',
          trailing: IconButton(
            tooltip: 'Delete order',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.surface,
              side: const BorderSide(color: AppColors.cardBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.delete_outline, color: AppColors.error),
            onPressed: () => _deleteOrder(context, order),
          ),
          bottom: _buildBottomAction(context, order),
          children: [
            _DetailsCard(order: order),
            const SizedBox(height: 20),
            const SectionTitle('Status'),
            AppCard(
              padding: const EdgeInsets.all(18),
              child: StatusTimeline(
                current: order.status,
                currentHint: 'Current status',
                hints: {OrderStatus.ready: readyHint},
              ),
            ),
            const SizedBox(height: 16),
            if (order.status == OrderStatus.pickedUp)
              const InfoBanner(
                kind: BannerKind.success,
                icon: Icons.check_circle_outline,
                title: 'Completed',
                text: 'This order has been picked up and recorded.',
              )
            else if (order.status == OrderStatus.ready &&
                !order.receiptIssued) ...[
              InfoBanner(
                kind: BannerKind.info,
                icon: Icons.receipt_long_outlined,
                title: 'Issue receipt required',
                text: 'Issue the receipt (and confirm payment method if unpaid) before marking this order as Picked up.',
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.pushNamed(
                  context,
                  Routes.notifications,
                  arguments: order.orderNo,
                ),
                child: const InfoBanner(
                  kind: BannerKind.info,
                  icon: Icons.chat_bubble_outline,
                  text: 'Tap here to view SMS notification details.',
                ),
              ),
            ] else if (order.status == OrderStatus.ready &&
                order.receiptIssued) ...[
              const InfoBanner(
                kind: BannerKind.success,
                icon: Icons.receipt_long_outlined,
                title: 'Receipt issued',
                text: 'You can now proceed to mark this order as Picked up.',
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.pushNamed(
                  context,
                  Routes.notifications,
                  arguments: order.orderNo,
                ),
                child: const InfoBanner(
                  kind: BannerKind.info,
                  icon: Icons.chat_bubble_outline,
                  text: 'Tap here to view SMS notification details.',
                ),
              ),
            ] else
              const InfoBanner(
                kind: BannerKind.info,
                icon: Icons.chat_bubble_outline,
                spans: [
                  TextSpan(text: 'Changing the status to '),
                  TextSpan(
                    text: 'Ready',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextSpan(
                    text: ' sends an SMS: your laundry is ready for pickup.',
                  ),
                ],
              ),
            const SizedBox(height: 16),
            SecondaryButton(
              label: order.receiptIssued
                  ? 'View receipt'
                  : 'Issue / View receipt',
              icon: Icons.receipt_long_outlined,
              onPressed: () => Navigator.pushNamed(
                context,
                Routes.receipt,
                arguments: order.orderNo,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Moves an order to its next step. Ready sends the SIM SMS and
/// opens the notification screen; Picked up requires receiptIssued first and confirmation.
Future<void> advanceOrder(BuildContext context, Order order) async {
  final orders = context.read<OrdersProvider>();
  final sms = context.read<SmsProvider>();
  final customers = context.read<CustomersProvider>();
  final navigator = Navigator.of(context);
  final next = order.status.next;
  if (next == null) return;

  if (next == OrderStatus.pickedUp) {
    if (!order.receiptIssued) {
      showMessage(
        context,
        'Issue the receipt first before marking as picked up.',
        error: true,
      );
      navigator.pushNamed(Routes.receipt, arguments: order.orderNo);
      return;
    }
    final confirmed = await showConfirmPickupDialog(context);
    if (confirmed != true) return;
  }

  try {
    final updated = await orders.advance(order);
    if (updated == null || !context.mounted) return;

    if (updated.status == OrderStatus.ready) {
      final log = await sms.sendReadySms(updated);
      if (!context.mounted) return;
      if (log.success) {
        showMessage(context, 'Status changed to Ready. SMS sent.');
      } else {
        showMessage(
          context,
          'Status changed to Ready, but SMS could not be sent.',
          error: true,
        );
      }
      navigator.pushNamed(Routes.notifications, arguments: updated.orderNo);
    } else if (updated.status == OrderStatus.pickedUp) {
      final newStamps = await customers.addStamp(updated.mobile);
      await orders.syncStamps(updated.mobile, newStamps);
      final pickupSms = await sms.sendPickedUpSms(updated);
      if (!context.mounted) return;
      showMessage(
        context,
        pickupSms.success
            ? 'Order #${updated.orderNo} marked as picked up. SMS sent.'
            : 'Order #${updated.orderNo} marked as picked up.',
      );
      navigator.popUntil(
        (r) =>
            r.settings.name != Routes.notifications &&
            r.settings.name != Routes.receipt,
      );
    } else {
      showMessage(context, 'Status changed to ${updated.status.label}.');
    }
  } catch (e) {
    if (context.mounted) showMessage(context, friendlyError(e), error: true);
  }
}

class _DetailsCard extends StatelessWidget {
  const _DetailsCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusChip.status(order.status),
              StatusChip.payment(order.paymentStatus),
              if (order.receiptIssued)
                const StatusChip(
                  label: 'Receipt issued',
                  background: AppColors.primarySoft,
                  foreground: AppColors.navActive,
                ),
              if (order.rush) const StatusChip.rush(),
              if (order.isUnclaimed) const StatusChip.unclaimed(),
            ],
          ),
          const SizedBox(height: 6),
          DetailRow(
            label: 'Customer',
            value: order.customerName,
            divider: true,
          ),
          DetailRow(label: 'Mobile', value: order.mobile, divider: true),
          DetailRow(
            label: 'Service',
            value: '${order.service.label} · ${kgText(order.weightKg)} kg',
            divider: true,
          ),
          DetailRow(
            label: 'Payment',
            value: order.paymentStatus.label,
            divider: true,
          ),
          DetailRow(
            label: 'Pickup',
            value: longDate(order.pickupDate),
            divider: true,
          ),
          DetailRow(label: 'Total', value: peso(order.total), boldLabel: true),
        ],
      ),
    );
  }
}
