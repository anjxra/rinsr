import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/section_title.dart';
import '../../core/widgets/status_chip.dart';
import '../../models/enums.dart';
import '../../models/order.dart';
import '../../models/sms_log.dart';
import '../orders/orders_provider.dart';
import '../orders/order_status_screen.dart';
import '../orders/widgets/orders_stream_builder.dart';
import 'sms_provider.dart';

/// Screen 07: shows the simulated SMS result ("SMS sent" or error with Retry)
/// and email receipt status from `sms_logs`.
class NotificationMessagesScreen extends StatefulWidget {
  const NotificationMessagesScreen({super.key});

  @override
  State<NotificationMessagesScreen> createState() =>
      _NotificationMessagesScreenState();
}

class _NotificationMessagesScreenState
    extends State<NotificationMessagesScreen> {
  bool _retrying = false;

  Future<void> _retry(Order order, SmsLog? failedLog) async {
    if (_retrying) return;
    setState(() => _retrying = true);
    final result = await context
        .read<SmsProvider>()
        .sendReadySms(order, retryLog: failedLog);
    if (!mounted) return;
    setState(() => _retrying = false);
    if (result.success) {
      showMessage(context, 'SMS sent to ${order.mobile}.');
    } else {
      showMessage(
        context,
        result.error.isEmpty ? 'SMS could not be sent.' : result.error,
        error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final orderNo = ModalRoute.of(context)!.settings.arguments as String;
    final sms = context.watch<SmsProvider>();
    final orderCreatedLog =
        sms.latestFor(orderNo, type: NotificationType.orderCreatedSms);
    final readyLog = sms.latestFor(orderNo, type: NotificationType.readySms);
    final pickedUpLog =
        sms.latestFor(orderNo, type: NotificationType.pickedUpSms);
    final unclaimedLog =
        sms.latestFor(orderNo, type: NotificationType.unclaimedSms);
    final emailLog =
        sms.latestFor(orderNo, type: NotificationType.emailReceipt);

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
        final next = order.status.next;
        final sent = readyLog != null && readyLog.success;
        final Widget? bottomAction = next == null
            ? null
            : (order.status == OrderStatus.ready && !order.receiptIssued)
                ? PrimaryButton(
                    label: 'Issue receipt',
                    icon: Icons.receipt_long_outlined,
                    onPressed: () => Navigator.pushNamed(
                      context,
                      Routes.receipt,
                      arguments: order.orderNo,
                    ),
                  )
                : PrimaryButton(
                    label:
                        'Mark as ${next == OrderStatus.pickedUp ? order.completionLabel : next.label}',
                    onPressed: () => advanceOrder(context, order),
                  );

        return PageScaffold(
          title: 'Order #${order.orderNo}',
          bottom: bottomAction,
          children: [
            Row(
              children: [
                Text('Status changed to',
                    style: GoogleFonts.dmSans(
                        fontSize: 14, color: AppColors.of(context).muted)),
                const SizedBox(width: 10),
                StatusChip.orderStatus(order),
              ],
            ),
            const SizedBox(height: 16),
            const SectionTitle('Ready SMS', muted: true),
            if (sent)
              InfoBanner(
                kind: BannerKind.success,
                icon: Icons.check_circle_outline,
                title: 'SMS sent',
                text: 'Message sent to ${readyLog.mobile}: ${readyLog.message}',
              )
            else ...[
              InfoBanner(
                kind: BannerKind.error,
                icon: Icons.error_outline,
                title: 'SMS could not be sent',
                text: (readyLog != null && readyLog.error.isNotEmpty)
                    ? readyLog.error
                    : 'Check the mobile number or the internet connection, '
                        'then try again.',
              ),
              const SizedBox(height: 12),
              SecondaryButton(
                label: _retrying ? 'Retrying…' : 'Retry',
                onPressed: _retrying ? null : () => _retry(order, readyLog),
              ),
            ],
            if (orderCreatedLog != null) ...[
              const SizedBox(height: 16),
              const SectionTitle('Order confirmation SMS', muted: true),
              InfoBanner(
                kind: orderCreatedLog.success
                    ? BannerKind.success
                    : BannerKind.error,
                icon: orderCreatedLog.success
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
                title: orderCreatedLog.success ? 'SMS sent' : 'SMS failed',
                text: 'To ${orderCreatedLog.mobile}: ${orderCreatedLog.message}',
              ),
            ],
            if (pickedUpLog != null) ...[
              const SizedBox(height: 16),
              const SectionTitle('Pickup confirmation SMS', muted: true),
              InfoBanner(
                kind: pickedUpLog.success
                    ? BannerKind.success
                    : BannerKind.error,
                icon: pickedUpLog.success
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
                title: pickedUpLog.success ? 'SMS sent' : 'SMS failed',
                text: 'To ${pickedUpLog.mobile}: ${pickedUpLog.message}',
              ),
            ],
            if (unclaimedLog != null) ...[
              const SizedBox(height: 16),
              const SectionTitle('Unclaimed reminder (3+ days)', muted: true),
              InfoBanner(
                kind: unclaimedLog.success
                    ? BannerKind.success
                    : BannerKind.error,
                icon: unclaimedLog.success
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
                title: unclaimedLog.success
                    ? 'Reminder SMS sent'
                    : 'Reminder SMS failed',
                text: 'To ${unclaimedLog.mobile}: ${unclaimedLog.message}',
              ),
            ],
            const SizedBox(height: 16),
            const SectionTitle('Email receipt', muted: true),
            if (emailLog != null && emailLog.success)
              InfoBanner(
                kind: BannerKind.success,
                icon: Icons.mark_email_read_outlined,
                title: 'Email receipt sent',
                text: 'Sent to ${emailLog.email}.',
              )
            else if (emailLog != null && !emailLog.success)
              InfoBanner(
                kind: BannerKind.error,
                icon: Icons.error_outline,
                title: 'Email receipt failed',
                text: emailLog.error.isEmpty
                    ? 'Could not send email receipt.'
                    : emailLog.error,
              )
            else
              const InfoBanner(
                kind: BannerKind.info,
                icon: Icons.mail_outline,
                text: 'Sent only if the customer gave an email address.',
              ),
          ],
        );
      },
    );
  }
}
