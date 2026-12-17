import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/constants/routes.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'features/auth/auth_gate.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/session_provider.dart';
import 'features/bookings/book_screen.dart';
import 'features/bookings/booking_confirmed_screen.dart';
import 'features/bookings/booking_schedule_screen.dart';
import 'features/customer_portal/check_my_order_screen.dart';
import 'features/customers/customer_detail_screen.dart';
import 'features/feedback/customer_feedback_screen.dart';
import 'features/feedback/rate_service_screen.dart';
import 'features/home/main_shell.dart';
import 'features/notifications/notification_messages_screen.dart';
import 'features/notifications/notifications_center_screen.dart';
import 'features/orders/new_order_screen.dart';
import 'features/orders/order_status_screen.dart';
import 'features/orders/receipt_screen.dart';
import 'features/settings/settings_screen.dart';

class RinsrApp extends StatelessWidget {
  const RinsrApp({super.key});

  @override
  Widget build(BuildContext context) {
    ThemeMode mode = ThemeMode.light;
    try {
      mode = context.watch<ThemeProvider>().themeMode;
    } on ProviderNotFoundException {
      mode = ThemeMode.light;
    }

    return MaterialApp(
      title: 'Rinsr',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      home: const AuthGate(),
      routes: {
        Routes.home: (_) => const _OwnerOnly(child: MainShell()),
        Routes.orders: (_) =>
            const _OwnerOnly(child: MainShell(initialIndex: 1)),
        Routes.customers: (_) =>
            const _OwnerOnly(child: MainShell(initialIndex: 2)),
        Routes.customerDetail: (_) =>
            const _OwnerOnly(child: CustomerDetailScreen()),
        Routes.reports: (_) =>
            const _OwnerOnly(child: MainShell(initialIndex: 3)),
        Routes.newOrder: (_) => const _OwnerOnly(child: NewOrderScreen()),
        Routes.orderStatus: (_) => const _OwnerOnly(child: OrderStatusScreen()),
        Routes.receipt: (_) => const _OwnerOnly(child: ReceiptScreen()),
        Routes.notifications: (_) =>
            const _OwnerOnly(child: NotificationMessagesScreen()),
        Routes.notificationsCenter: (_) =>
            const _OwnerOnly(child: NotificationsCenterScreen()),
        Routes.bookings: (_) =>
            const _OwnerOnly(child: BookingScheduleScreen()),
        Routes.feedback: (_) =>
            const _OwnerOnly(child: CustomerFeedbackScreen()),
        Routes.settings: (_) => const _OwnerOnly(child: SettingsScreen()),
        Routes.checkOrder: (_) => const CheckMyOrderScreen(),
        Routes.book: (_) => const BookScreen(),
        Routes.bookingConfirmed: (_) => const BookingConfirmedScreen(),
        Routes.rate: (_) => const RateServiceScreen(),
      },
    );
  }
}

/// Signed-in owner screens.
class _OwnerOnly extends StatelessWidget {
  const _OwnerOnly({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final signedIn = context.watch<SessionProvider>().isSignedIn;
    return signedIn ? child : const LoginScreen();
  }
}
