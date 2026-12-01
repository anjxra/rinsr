import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/enums.dart';
import '../auth/session_provider.dart';
import '../bookings/bookings_provider.dart';
import '../customers/customers_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../notifications/sms_provider.dart';
import '../orders/orders_screen.dart';
import '../reports/reports_screen.dart';

/// Holds the bottom NavigationBar: Home, Orders, Customers and
/// Reports (Reports is owner only).
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _index = widget.initialIndex;
  OrderStatus? _ordersFilter;
  int _filterSeq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        unawaited(context.read<SmsProvider>().ensurePermission());
      } on ProviderNotFoundException {
        // Optional in isolated widget tests.
      }
    });
  }

  void _openOrdersFiltered(OrderStatus? status) {
    setState(() {
      _ordersFilter = status;
      _filterSeq++;
      _index = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isOwner = context.watch<SessionProvider>().isOwner;
    BookingsProvider? bookings;
    try {
      bookings = context.watch<BookingsProvider>();
    } on ProviderNotFoundException {
      bookings = null;
    }
    if (bookings != null && bookings.newlyArrivedBooking != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final arrived = bookings!.takeNewlyArrived();
        if (arrived == null) return;
        try {
          unawaited(
            context.read<SmsProvider>().dispatchPendingBookingReminders([arrived]),
          );
        } on ProviderNotFoundException {
          // Optional in isolated tests.
        }
        final messenger = ScaffoldMessenger.maybeOf(context);
        if (messenger == null) return;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.navActive,
              content: Text(
                'New booking: ${arrived.name} · ${arrived.type.shortLabel} (${shortDate(arrived.date)}, ${arrived.slot})',
              ),
              action: SnackBarAction(
                label: 'View',
                textColor: Colors.white,
                onPressed: () =>
                    Navigator.pushNamed(context, Routes.bookings),
              ),
            ),
          );
      });
    }
    final tabs = <Widget>[
      DashboardScreen(onSelectStatus: _openOrdersFiltered),
      OrdersScreen(
        initialStatus: _ordersFilter,
        filterRequestSeq: _filterSeq,
      ),
      const CustomersScreen(),
      if (isOwner) const ReportsScreen(),
    ];
    final index = _index.clamp(0, tabs.length - 1);
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: index, children: tabs),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.cardBorder)),
        ),
        child: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            const NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Orders',
            ),
            const NavigationDestination(
              icon: Icon(Icons.people_outline),
              selectedIcon: Icon(Icons.people),
              label: 'Customers',
            ),
            if (isOwner)
              const NavigationDestination(
                icon: Icon(Icons.bar_chart_outlined),
                selectedIcon: Icon(Icons.bar_chart_rounded),
                label: 'Reports',
              ),
          ],
        ),
      ),
    );
  }
}
