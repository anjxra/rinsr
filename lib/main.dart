import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/theme/theme_provider.dart';
import 'data/auth/google_auth_service.dart';
import 'data/firebase/firebase_auth_repository.dart';
import 'data/firebase/firestore_booking_repository.dart';
import 'data/firebase/firestore_customer_repository.dart';
import 'data/firebase/firestore_feedback_repository.dart';
import 'data/firebase/firestore_order_repository.dart';
import 'data/firebase/firestore_settings_repository.dart';
import 'data/firebase/firestore_sms_log_repository.dart';
import 'data/local/local_database.dart';
import 'data/repositories/notification_gateway.dart';
import 'data/shop/shop_scope.dart';
import 'data/weather/open_meteo_weather_repository.dart';
import 'features/auth/session_provider.dart';
import 'features/bookings/bookings_provider.dart';
import 'features/customers/customers_provider.dart';
import 'features/feedback/feedback_provider.dart';
import 'features/notifications/sms_provider.dart';
import 'features/orders/orders_provider.dart';
import 'features/settings/settings_provider.dart';
import 'features/shop/shop_provider.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Enable Firestore offline persistence so each owner/staff shop workspace
  // stays fast and usable even during brief internet drops.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );

  // Lightweight local prefs storage for remembering the device's active Shop Code & theme.
  final localDb = await LocalDatabase.open();
  final shopScope = ShopScope(store: SqfliteShopPrefsStore(localDb));
  final theme = ThemeProvider(store: SqfliteThemePrefsStore(localDb));
  await Future.wait([shopScope.restore(), theme.restore()]);

  final authRepo = FirebaseAuthRepository(
    shopScope: shopScope,
    googleGateway: AndroidGoogleSignInGateway(
      serverClientId:
          '1024445725460-jhbkrg1mej701i7pvcpk3f405htuanv5.apps.googleusercontent.com',
    ),
  );

  final shop = ShopProvider(shopScope, authRepo);
  final session = SessionProvider(authRepo);
  final orders = OrdersProvider(FirestoreOrderRepository(shopScope));
  final customers = CustomersProvider(FirestoreCustomerRepository(shopScope));
  final bookings = BookingsProvider(FirestoreBookingRepository(shopScope));
  final feedback = FeedbackProvider(FirestoreFeedbackRepository(shopScope));
  final settings = SettingsProvider(
    FirestoreSettingsRepository(shopScope),
    LiveWeatherRepository(),
  );
  final sms = SmsProvider(
    FirestoreSmsLogRepository(shopScope),
    AndroidSmsNotificationGateway(),
    shopNameResolver: () {
      final fromSettings = settings.settings.shopName.trim();
      if (fromSettings.isNotEmpty && fromSettings != 'My Laundry Shop') {
        return fromSettings;
      }
      final fromScope = shopScope.activeShopName.trim();
      if (fromScope.isNotEmpty) return fromScope;
      return fromSettings.isNotEmpty ? fromSettings : 'Our Laundry Shop';
    },
  );

  String? lastBoundUid;
  String? lastBoundShopId;

  void syncAuthStreams() {
    final uid = session.user?.uid;
    final shopId = shopScope.activeShopId;

    if (session.isSignedIn && shopId.isNotEmpty) {
      final switchedContext = uid != lastBoundUid || shopId != lastBoundShopId;
      lastBoundUid = uid;
      lastBoundShopId = shopId;

      if (switchedContext) {
        orders.restartWatching();
        customers.restartWatching();
        bookings.restartWatching();
        sms.restartWatching();
      } else {
        orders.startWatching();
        customers.startWatching();
        bookings.startWatching();
        sms.startWatching();
      }
    } else {
      lastBoundUid = null;
      lastBoundShopId = null;
      orders.stopWatching();
      customers.stopWatching();
      bookings.stopWatching();
      sms.stopWatching();
    }
  }

  session.addListener(syncAuthStreams);
  shopScope.addListener(syncAuthStreams);

  await Future.wait([session.restore(), settings.startWatching()]);
  syncAuthStreams();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: theme),
        ChangeNotifierProvider.value(value: shop),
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
