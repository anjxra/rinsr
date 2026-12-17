import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/section_title.dart';
import '../../core/widgets/status_chip.dart';
import '../../models/booking.dart';
import '../../models/enums.dart';
import '../../models/order.dart';
import '../../models/sms_log.dart';
import '../bookings/bookings_provider.dart';
import '../orders/widgets/orders_stream_builder.dart';
import 'sms_provider.dart';

/// Dedicated Owner Notifications Center:
/// - Pending bookings (no order created yet)
/// - Active orders (in-progress orders, including orders created from bookings)
/// - Unclaimed laundry reminders (Ready for 3+ days)
/// - Recent automatic SMS & email activity
class NotificationsCenterScreen extends StatelessWidget {
  const NotificationsCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    BookingsProvider? bookingsProvider;
    try {
      bookingsProvider = context.watch<BookingsProvider>();
    } on ProviderNotFoundException {
      bookingsProvider = null;
    }
    SmsProvider? smsProvider;
    try {
      smsProvider = context.watch<SmsProvider>();
    } on ProviderNotFoundException {
      smsProvider = null;
    }

    return OrdersStreamBuilder(
      withScaffold: true,
      builder: (context, allOrders) {
        final pendingBookings =
            bookingsProvider?.pendingBookingsWithoutOrder(allOrders) ??
                const <Booking>[];
        final activeOrders = allOrders
            .where((o) => o.status != OrderStatus.pickedUp)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        final unclaimedOrders =
            allOrders.where((o) => o.isUnclaimed).toList();
        final recentLogs = (smsProvider?.logs ?? const <SmsLog>[])
            .take(10)
            .toList();

        final hasAlerts = pendingBookings.isNotEmpty ||
            activeOrders.isNotEmpty ||
            unclaimedOrders.isNotEmpty;

        return PageScaffold(
          title: 'Notifications',
          children: [
            Row(
              children: [
                Expanded(
                  child: _SummaryPill(
                    icon: Icons.calendar_month_outlined,
                    label: pendingBookings.length == 1
                        ? '1 pending booking'
                        : '${pendingBookings.length} pending bookings',
                    accent: pendingBookings.isNotEmpty ? c.primary : c.muted,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryPill(
                    icon: Icons.local_laundry_service_outlined,
                    label: activeOrders.length == 1
                        ? '1 active order'
                        : '${activeOrders.length} active orders',
                    accent: activeOrders.isNotEmpty ? c.readyFg : c.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (!hasAlerts && recentLogs.isEmpty)
              AppCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                child: Column(
                  children: [
                    Icon(Icons.notifications_none_rounded,
                        size: 36, color: c.muted),
                    const SizedBox(height: 8),
                    Text(
                      'You’re all caught up!',
                      style: GoogleFonts.dmSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: c.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'New customer bookings, active orders, and SMS updates will appear here.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dmSans(fontSize: 12.5, color: c.muted),
                    ),
                  ],
                ),
              ),
            if (unclaimedOrders.isNotEmpty) ...[
              SectionTitle(
                'Unclaimed laundry (${unclaimedOrders.length})',
              ),
              for (final order in unclaimedOrders)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.pushNamed(
                      context,
                      Routes.orderStatus,
                      arguments: order.orderNo,
                    ),
                    child: InfoBanner(
                      kind: BannerKind.weather,
                      icon: Icons.schedule_rounded,
                      title: 'Order #${order.orderNo} · ${order.customerName}',
                      text:
                          'Ready for over 3 days. Tap to view order or resend reminder.',
                    ),
                  ),
                ),
              const SizedBox(height: 8),
            ],
            if (pendingBookings.isNotEmpty) ...[
              SectionTitle(
                pendingBookings.length == 1
                    ? '1 pending booking'
                    : '${pendingBookings.length} pending bookings',
              ),
              for (final b in pendingBookings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _PendingBookingNotifCard(booking: b),
                ),
              const SizedBox(height: 8),
            ],
            if (activeOrders.isNotEmpty) ...[
              SectionTitle(
                activeOrders.length == 1
                    ? '1 active order'
                    : '${activeOrders.length} active orders',
              ),
              for (final order in activeOrders)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ActiveOrderNotifCard(order: order),
                ),
              const SizedBox(height: 8),
            ],
            if (recentLogs.isNotEmpty) ...[
              const SectionTitle('Recent SMS & email activity', muted: true),
              for (final log in recentLogs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ActivityLogCard(log: log),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.icon,
    required this.label,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Row(
        children: [
          Icon(icon, size: 17, color: accent),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.dmSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: c.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingBookingNotifCard extends StatelessWidget {
  const _PendingBookingNotifCard({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final nextHint = booking.status.isCompleted
        ? '${booking.status.label} · Ready to create order'
        : booking.type == BookingType.pickup
            ? 'Waiting for doorstep pickup'
            : 'Waiting for customer drop-off';

    return AppCard(
      onTap: () => Navigator.pushNamed(context, Routes.bookings),
      padding: const EdgeInsets.all(13),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.primarySoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.event_note_outlined, size: 19, color: c.primary),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${booking.name} · ${booking.type.shortLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${shortDate(booking.date)}, ${booking.slot} · $nextHint',
                  style: GoogleFonts.dmSans(fontSize: 12, color: c.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusChip.booking(booking),
        ],
      ),
    );
  }
}

class _ActiveOrderNotifCard extends StatelessWidget {
  const _ActiveOrderNotifCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final detail = order.status == OrderStatus.ready && !order.receiptIssued
        ? 'Ready · Issue receipt & choose pickup or delivery'
        : order.status == OrderStatus.ready && order.receiptIssued
            ? 'Receipt issued · Ready to mark ${order.completionLabel.toLowerCase()}'
            : '${kgText(order.weightKg)} kg · ${order.service.label} · ${peso(order.total)}';

    return AppCard(
      onTap: () => Navigator.pushNamed(
        context,
        Routes.orderStatus,
        arguments: order.orderNo,
      ),
      padding: const EdgeInsets.all(13),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.primarySoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.local_laundry_service_outlined,
              size: 19,
              color: c.primary,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '#${order.orderNo} · ${order.customerName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: GoogleFonts.dmSans(fontSize: 12, color: c.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusChip.orderStatus(order),
        ],
      ),
    );
  }
}

class _ActivityLogCard extends StatelessWidget {
  const _ActivityLogCard({required this.log});

  final SmsLog log;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final isEmail = log.type == NotificationType.emailReceipt;
    final target = isEmail ? log.email : log.mobile;
    final title = switch (log.type) {
      NotificationType.orderCreatedSms => 'Order SMS',
      NotificationType.readySms => 'Ready SMS',
      NotificationType.pickedUpSms => 'Completion SMS',
      NotificationType.bookingReminder => 'Booking SMS',
      NotificationType.unclaimedSms => 'Unclaimed Reminder',
      NotificationType.emailReceipt => 'Email Receipt',
    };

    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            log.success
                ? (isEmail
                    ? Icons.mark_email_read_outlined
                    : Icons.check_circle_outline)
                : Icons.error_outline,
            size: 18,
            color: log.success ? c.readyFg : c.error,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$title${target.isNotEmpty ? ' · $target' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dmSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: c.text,
                        ),
                      ),
                    ),
                    Text(
                      shortDate(log.createdAt),
                      style: GoogleFonts.dmSans(fontSize: 11, color: c.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  log.success
                      ? log.message
                      : (log.error.isNotEmpty ? log.error : 'Delivery failed'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 11.5,
                    color: log.success ? c.muted : c.error,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
