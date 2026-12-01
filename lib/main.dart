import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/firebase/firebase_auth_repository.dart';
import 'data/firebase/firestore_booking_repository.dart';
import 'data/firebase/firestore_customer_repository.dart';
import 'data/firebase/firestore_feedback_repository.dart';
import 'data/firebase/firestore_order_repository.dart';
import 'data/firebase/firestore_settings_repository.dart';
import 'data/firebase/firestore_sms_log_repository.dart';
import 'data/repositories/notification_gateway.dart';
import 'data/weather/openweather_weather_repository.dart';
import 'features/auth/session_provider.dart';
import 'features/bookings/bookings_provider.dart';
import 'features/customers/customers_provider.dart';
import 'features/feedback/feedback_provider.dart';
import 'features/notifications/sms_provider.dart';
import 'features/orders/orders_provider.dart';
import 'features/settings/settings_provider.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    runApp(_FirebaseSetupError(details: '$e'));
    return;
  }

  final session = SessionProvider(FirebaseAuthRepository());
  final orders = OrdersProvider(FirestoreOrderRepository());
  final customers = CustomersProvider(FirestoreCustomerRepository());
  final bookings = BookingsProvider(FirestoreBookingRepository());
  final feedback = FeedbackProvider(FirestoreFeedbackRepository());
  final settings = SettingsProvider(
    FirestoreSettingsRepository(),
    OpenWeatherWeatherRepository(),
  );
  final sms = SmsProvider(
    FirestoreSmsLogRepository(),
    AndroidSmsNotificationGateway(),
  );

  void syncAuthStreams() {
    if (session.isSignedIn) {
      orders.startWatching();
      customers.startWatching();
      bookings.startWatching();
      sms.startWatching();
    } else {
      orders.stopWatching();
      customers.stopWatching();
      bookings.stopWatching();
      sms.stopWatching();
    }
  }

  session.addListener(syncAuthStreams);

  await Future.wait([session.restore(), settings.startWatching()]);
  syncAuthStreams();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider.value(value: orders),
        ChangeNotifierProvider.value(value: customers),
        ChangeNotifierProvider.value(value: bookings),
        ChangeNotifierProvider.value(value: feedback),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: sms),
      ],
      child: const RinsrApp(),
    ),
  );
}

/// Shown instead of the app when Firebase could not start
/// (for example before `flutterfire configure` has been run).
class _FirebaseSetupError extends StatelessWidget {
  const _FirebaseSetupError({required this.details});

  final String details;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.cloud_off, size: 48),
                const SizedBox(height: 16),
                const Text(
                  'Firebase is not set up yet.',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(details, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
