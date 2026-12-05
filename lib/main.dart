import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/auth/google_auth_service.dart';
import 'data/local/local_auth_repository.dart';
import 'data/local/local_database.dart';
import 'data/local/local_repositories.dart';
import 'data/repositories/notification_gateway.dart';
import 'data/weather/openweather_weather_repository.dart';
import 'features/auth/session_provider.dart';
import 'features/bookings/bookings_provider.dart';
import 'features/customers/customers_provider.dart';
import 'features/feedback/feedback_provider.dart';
import 'features/notifications/sms_provider.dart';
import 'features/orders/orders_provider.dart';
import 'features/settings/settings_provider.dart';
import 'features/users/users_provider.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Keep Firebase initialization non-blocking so local-first operation works
  // offline on any device while supporting Google Sign-In when online.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {}

  final localDb = await LocalDatabase.open();
  final localAuth = LocalAuthRepository(
    localDb,
    AndroidGoogleSignInGateway(
      serverClientId:
          '1024445725460-jhbkrg1mej701i7pvcpk3f405htuanv5.apps.googleusercontent.com',
    ),
  );

  final session = SessionProvider(localAuth);
  final users = UsersProvider(localAuth);
  final orders = OrdersProvider(LocalOrderRepository(localDb));
  final customers = CustomersProvider(LocalCustomerRepository(localDb));
  final bookings = BookingsProvider(LocalBookingRepository(localDb));
  final feedback = FeedbackProvider(LocalFeedbackRepository(localDb));
  final settings = SettingsProvider(
    LocalSettingsRepository(localDb),
    OpenWeatherWeatherRepository(),
  );
  final sms = SmsProvider(
    LocalSmsLogRepository(localDb),
    AndroidSmsNotificationGateway(),
  );

  void syncAuthStreams() {
    if (session.isSignedIn) {
      orders.startWatching();
      customers.startWatching();
      bookings.startWatching();
      sms.startWatching();
      if (session.isOwner) {
        users.startWatching();
      } else {
        users.stopWatching();
      }
    } else {
      orders.stopWatching();
      customers.stopWatching();
      bookings.stopWatching();
      sms.stopWatching();
      users.stopWatching();
    }
  }

  session.addListener(syncAuthStreams);

  await Future.wait([session.restore(), settings.startWatching()]);
  syncAuthStreams();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider.value(value: users),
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
