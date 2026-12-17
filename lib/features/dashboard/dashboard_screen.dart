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
import '../../core/widgets/theme_mode_button.dart';
import '../../models/enums.dart';
import '../auth/session_provider.dart';
import '../bookings/bookings_provider.dart';
import '../customers/customers_provider.dart';
import '../notifications/sms_provider.dart';
import '../orders/orders_provider.dart';
import '../orders/widgets/orders_stream_builder.dart';
import '../settings/settings_provider.dart';
import '../shop/shop_provider.dart';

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
                      minimumSize: const Size(44, 46)),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style:
                      FilledButton.styleFrom(minimumSize: const Size(44, 46)),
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
    navigator.popUntil((r) => r.isFirst);
    orders.stopWatching();
    customers.stopWatching();
    bookings?.stopWatching();
    sms.stopWatching();
    await session.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final settingsShopName =
        context.watch<SettingsProvider>().settings.shopName.trim();
    String shopName = settingsShopName;
    try {
      final scopeName = context.watch<ShopProvider>().activeShopName.trim();
      if (shopName.isEmpty || shopName == 'My Laundry Shop') {
        if (scopeName.isNotEmpty) shopName = scopeName;
      }
    } on ProviderNotFoundException {
      // Optional in isolated widget tests.
    }
    BookingsProvider? bookingsProvider;
    try {
      bookingsProvider = context.watch<BookingsProvider>();
    } on ProviderNotFoundException {
      bookingsProvider = null;
    }
    final now = DateTime.now();

    return OrdersStreamBuilder(
      builder: (context, allOrders) {
        final pendingBookings =
            bookingsProvider?.pendingBookingsWithoutOrder(allOrders) ??
                const [];
        final activeOrderCount = allOrders
            .where((o) => o.status != OrderStatus.pickedUp)
            .length;
        final notifCount = pendingBookings.length + activeOrderCount;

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
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const RinsrLogo.compact(),
                const Spacer(),
                _NotificationsBellButton(
                  count: notifCount,
                  onTap: () => Navigator.pushNamed(
                    context,
                    Routes.notificationsCenter,
                  ),
                ),
                const ThemeModeButton(),
                IconButton(
                  tooltip: 'Sign out',
                  constraints:
                      const BoxConstraints(minWidth: 40, minHeight: 40),
                  icon: Icon(Icons.logout_rounded, size: 20, color: c.muted),
                  onPressed: () => _confirmSignOut(context),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                if (shopName.isNotEmpty) ...[
                  Icon(Icons.storefront_outlined, size: 14, color: c.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      shopName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.dmSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: c.navActive,
                      ),
                    ),
                  ),
                ] else
                  const Spacer(),
                Text(
                  longDate(now),
                  style: GoogleFonts.dmSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const _WeatherCard(),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    icon: Icons.payments_outlined,
                    label: 'Today’s income',
                    value: peso(OrdersProvider.incomeOn(allOrders, now)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatCard(
                    icon: Icons.local_laundry_service_outlined,
                    label: 'Orders today',
                    value: '${OrdersProvider.ordersToday(allOrders)}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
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
            const SizedBox(height: 14),
            PrimaryButton(
              label: 'New order',
              icon: Icons.add_rounded,
              onPressed: () => Navigator.pushNamed(context, Routes.newOrder),
            ),
            const SizedBox(height: 16),
            const SectionTitle('Recent orders'),
            if (recent.isEmpty)
              AppCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                child: Row(
                  children: [
                    Icon(Icons.inbox_outlined, size: 20, color: c.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'No orders yet. Tap "+ New order" to start.',
                        style: GoogleFonts.dmSans(fontSize: 13, color: c.muted),
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final order in recent)
                OrderCard(order: order, showDue: false),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _LinkTile(
                    icon: Icons.calendar_month_outlined,
                    label: 'Bookings',
                    badgeCount: pendingBookings.length,
                    onTap: () => Navigator.pushNamed(context, Routes.bookings),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _LinkTile(
                    icon: Icons.star_outline_rounded,
                    label: 'Feedback',
                    onTap: () => Navigator.pushNamed(context, Routes.feedback),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _LinkTile(
                    icon: Icons.tune_rounded,
                    label: 'Settings',
                    onTap: () => Navigator.pushNamed(context, Routes.settings),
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

class _NotificationsBellButton extends StatelessWidget {
  const _NotificationsBellButton({
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final badgeFg = Theme.of(context).brightness == Brightness.dark
        ? c.onPrimary
        : Colors.white;
    return IconButton(
      tooltip: 'Notifications',
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      onPressed: onTap,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(
            count > 0
                ? Icons.notifications_active_outlined
                : Icons.notifications_outlined,
            size: 21,
            color: count > 0 ? c.primary : c.muted,
          ),
          if (count > 0)
            Positioned(
              right: -6,
              top: -5,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
                decoration: BoxDecoration(
                  color: c.dryingFg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: GoogleFonts.dmSans(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: badgeFg,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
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
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: c.weatherBg,
        border: Border.all(color: c.weatherBorder),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c.weatherIconBg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: c.weatherFg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: GoogleFonts.dmSans(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: c.weatherFg)),
                const SizedBox(height: 2),
                Text(text,
                    style: GoogleFonts.dmSans(
                        fontSize: 12.5, color: c.weatherFg)),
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
    final c = AppColors.of(context);
    return AppCard(
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: c.primary),
              const SizedBox(width: 5),
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dmSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: c.muted)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value,
                style: GoogleFonts.dmSans(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: c.text)),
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
    final c = AppColors.of(context);
    final (bg, fg) = switch (status) {
      OrderStatus.received => (c.receivedBg, c.receivedFg),
      OrderStatus.washing => (c.washingBg, c.washingFg),
      OrderStatus.drying => (c.dryingBg, c.dryingFg),
      OrderStatus.ready => (c.readyBg, c.readyFg),
      OrderStatus.pickedUp => (c.receivedBg, c.receivedFg),
    };
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: fg,
              borderRadius: BorderRadius.circular(4),
              boxShadow: [BoxShadow(color: bg, spreadRadius: 2)],
            ),
          ),
          const SizedBox(height: 6),
          Text(status.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.dmSans(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: c.text)),
          const SizedBox(height: 5),
          Text('$count',
              style: GoogleFonts.dmSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: c.text)),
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
    final c = AppColors.of(context);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(icon, size: 20, color: c.primary),
              if (badgeCount > 0)
                Positioned(
                  right: -12,
                  top: -6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: c.dryingFg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$badgeCount',
                      style: GoogleFonts.dmSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? c.onPrimary
                            : Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.dmSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: c.text)),
        ],
      ),
    );
  }
}
