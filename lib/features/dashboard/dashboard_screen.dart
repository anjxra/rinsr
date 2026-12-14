import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/order_card.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/rinsr_logo.dart';
import '../../core/widgets/section_title.dart';
import '../../models/enums.dart';
import '../auth/session_provider.dart';
import '../bookings/bookings_provider.dart';
import '../customers/customers_provider.dart';
import '../notifications/sms_provider.dart';
import '../orders/orders_provider.dart';
import '../orders/widgets/orders_stream_builder.dart';
import '../settings/settings_provider.dart';
import '../shop/shop_code_banner.dart';
import '../users/users_provider.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, this.onSelectStatus});

  final ValueChanged<OrderStatus?>? onSelectStatus;

  Future<void> _confirmSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You will return to the login screen.'),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 48)),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style:
                      FilledButton.styleFrom(minimumSize: const Size(44, 48)),
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Sign out'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final navigator = Navigator.of(context);
    final session = context.read<SessionProvider>();
    final orders = context.read<OrdersProvider>();
    final customers = context.read<CustomersProvider>();
    final sms = context.read<SmsProvider>();
    BookingsProvider? bookings;
    try {
      bookings = context.read<BookingsProvider>();
    } on ProviderNotFoundException {
      bookings = null;
    }
    UsersProvider? users;
    try {
      users = context.read<UsersProvider>();
    } on ProviderNotFoundException {
      users = null;
    }
    navigator.popUntil((r) => r.isFirst);
    orders.stopWatching();
    customers.stopWatching();
    bookings?.stopWatching();
    users?.stopWatching();
    sms.stopWatching();
    await session.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final isOwner = context.watch<SessionProvider>().isOwner;
    BookingsProvider? bookingsProvider;
    try {
      bookingsProvider = context.watch<BookingsProvider>();
    } on ProviderNotFoundException {
      bookingsProvider = null;
    }
    final now = DateTime.now();

    return OrdersStreamBuilder(
      builder: (context, allOrders) {
        final activeBookings =
            bookingsProvider?.pendingBookingsWithOrders(allOrders) ?? const [];
        final pendingCount = activeBookings
            .where((b) => b.status == BookingStatus.scheduled && !b.hasOrder)
            .length;
        if (allOrders.any((o) => o.isUnclaimed) ||
            (bookingsProvider != null &&
                bookingsProvider.bookings.isNotEmpty)) {
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!context.mounted) return;
            final sms = context.read<SmsProvider>();
            if (allOrders.any((o) => o.isUnclaimed)) {
              final sent = await sms.checkUnclaimedOrders(allOrders);
              if (sent > 0 && context.mounted) {
                showMessage(
                  context,
                  '$sent unclaimed laundry SMS reminder${sent == 1 ? '' : 's'} sent.',
                );
              }
            }
            if (bookingsProvider != null &&
                bookingsProvider.bookings.isNotEmpty &&
                context.mounted) {
              await sms.dispatchPendingBookingReminders(
                bookingsProvider.bookings,
              );
            }
          });
        }
        final recent = OrdersProvider.recent(allOrders);
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const RinsrLogo.compact(),
                const SizedBox(width: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    isOwner ? 'Owner' : 'Staff',
                    style: GoogleFonts.dmSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navActive,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  longDate(now),
                  style: GoogleFonts.dmSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Sign out',
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  icon: const Icon(Icons.logout_rounded,
                      size: 22, color: AppColors.muted),
                  onPressed: () => _confirmSignOut(context),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const ShopWorkspaceBanner(),
            const SizedBox(height: 12),
            if (activeBookings.isNotEmpty) ...[
              _BookingAlertCard(
                count: activeBookings.length,
                pendingCount: pendingCount,
                nextBookingLabel:
                    '${activeBookings.first.name} · ${activeBookings.first.type.shortLabel} (${shortDate(activeBookings.first.date)}, ${activeBookings.first.slot})',
                onTap: () => Navigator.pushNamed(context, Routes.bookings),
              ),
              const SizedBox(height: 12),
            ],
            const _WeatherCard(),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    icon: Icons.payments_outlined,
                    label: 'Today’s income',
                    value: peso(OrdersProvider.incomeOn(allOrders, now)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatCard(
                    icon: Icons.local_laundry_service_outlined,
                    label: 'Orders today',
                    value: '${OrdersProvider.ordersToday(allOrders)}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const SectionTitle('Orders by status'),
            Row(
              children: [
                for (final s in [
                  OrderStatus.received,
                  OrderStatus.washing,
                  OrderStatus.drying,
                  OrderStatus.ready,
                ]) ...[
                  Expanded(
                    child: _StatusCountCard(
                      status: s,
                      count: OrdersProvider.countWithStatus(allOrders, s),
                      onTap: onSelectStatus == null
                          ? null
                          : () => onSelectStatus!(s),
                    ),
                  ),
                  if (s != OrderStatus.ready) const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'New order',
              icon: Icons.add_rounded,
              onPressed: () => Navigator.pushNamed(context, Routes.newOrder),
            ),
            const SizedBox(height: 20),
            const SectionTitle('Recent orders'),
            if (recent.isEmpty)
              AppCard(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 18),
                child: Row(
                  children: [
                    const Icon(Icons.inbox_outlined, color: AppColors.muted),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'No orders yet. Tap "+ New order" to start.',
                        style: GoogleFonts.dmSans(
                            fontSize: 14, color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final order in recent)
                OrderCard(order: order, showDue: false),
            const SizedBox(height: 8),
            if (isOwner) ...[
              Row(
                children: [
                  Expanded(
                    child: _LinkTile(
                      icon: Icons.calendar_month_outlined,
                      label: 'Bookings',
                      badgeCount: activeBookings.length,
                      onTap: () => Navigator.pushNamed(context, Routes.bookings),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _LinkTile(
                      icon: Icons.manage_accounts_outlined,
                      label: 'Users',
                      onTap: () => Navigator.pushNamed(context, Routes.users),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _LinkTile(
                      icon: Icons.star_outline_rounded,
                      label: 'Feedback',
                      onTap: () =>
                          Navigator.pushNamed(context, Routes.feedback),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _LinkTile(
                      icon: Icons.tune_rounded,
                      label: 'Settings',
                      onTap: () =>
                          Navigator.pushNamed(context, Routes.settings),
                    ),
                  ),
                ],
              ),
            ] else
              Row(
                children: [
                  Expanded(
                    child: _LinkTile(
                      icon: Icons.calendar_month_outlined,
                      label: 'Bookings',
                      badgeCount: activeBookings.length,
                      onTap: () => Navigator.pushNamed(context, Routes.bookings),
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard();

  @override
  Widget build(BuildContext context) {
    final weather = context.watch<SettingsProvider>().weather;
    final String title;
    final String text;
    final IconData icon;
    if (!weather.available) {
      title = 'Weather unavailable';
      text = 'Normal turnaround is used for estimated ready dates.';
      icon = Icons.cloud_off_outlined;
    } else if (weather.rainExpected) {
      title = '${weather.condition} · ${weather.tempC}°C';
      text = 'Rain expected, 1 extra drying day added.';
      icon = Icons.umbrella_outlined;
    } else {
      title = '${weather.condition} · ${weather.tempC}°C';
      text = 'Good sun-drying day, so expect faster turnaround.';
      icon = Icons.wb_sunny_outlined;
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.weatherBg,
        border: Border.all(color: AppColors.weatherBorder),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: Color(0xFFFFE599),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.weatherFg),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: GoogleFonts.dmSans(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.weatherFg)),
                const SizedBox(height: 2),
                Text(text,
                    style: GoogleFonts.dmSans(
                        fontSize: 14, color: AppColors.weatherFg)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: AppColors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dmSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value,
                style: GoogleFonts.dmSans(
                    fontSize: 26, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

class _StatusCountCard extends StatelessWidget {
  const _StatusCountCard({
    required this.status,
    required this.count,
    this.onTap,
  });

  final OrderStatus status;
  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      OrderStatus.received => (AppColors.receivedBg, AppColors.receivedFg),
      OrderStatus.washing => (AppColors.washingBg, AppColors.washingFg),
      OrderStatus.drying => (AppColors.dryingBg, AppColors.dryingFg),
      OrderStatus.ready => (AppColors.readyBg, AppColors.readyFg),
      OrderStatus.pickedUp => (AppColors.receivedBg, AppColors.receivedFg),
    };
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: fg,
              borderRadius: BorderRadius.circular(4),
              boxShadow: [BoxShadow(color: bg, spreadRadius: 2)],
            ),
          ),
          const SizedBox(height: 8),
          Text(status.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.dmSans(
                  fontSize: 12.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('$count',
              style: GoogleFonts.dmSans(
                  fontSize: 24, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(icon, size: 22, color: AppColors.primary),
              if (badgeCount > 0)
                Positioned(
                  right: -12,
                  top: -6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: AppColors.dryingFg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$badgeCount',
                      style: GoogleFonts.dmSans(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(label,
              style: GoogleFonts.dmSans(
                  fontSize: 14, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _BookingAlertCard extends StatelessWidget {
  const _BookingAlertCard({
    required this.count,
    required this.pendingCount,
    required this.nextBookingLabel,
    required this.onTap,
  });

  final int count;
  final int pendingCount;
  final String nextBookingLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final headline = pendingCount > 0
        ? '$pendingCount upcoming booking${pendingCount == 1 ? '' : 's'} need attention'
        : '$count active booking${count == 1 ? '' : 's'}';
    return AppCard(
      color: AppColors.primarySoft,
      borderColor: AppColors.infoBorder,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.notifications_active_outlined,
                color: Colors.white, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(headline,
                    style: GoogleFonts.dmSans(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text)),
                const SizedBox(height: 2),
                Text(nextBookingLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dmSans(
                        fontSize: 13, color: AppColors.navActive)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.infoBorder),
            ),
            child: Text('View',
                style: GoogleFonts.dmSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary)),
          ),
        ],
      ),
    );
  }
}
