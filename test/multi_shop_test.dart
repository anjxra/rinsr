import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:rinsr/core/theme/theme_provider.dart';
import 'package:rinsr/data/firebase/firestore_order_repository.dart';
import 'package:rinsr/data/local/local_database.dart';
import 'package:rinsr/data/mock/mock_repositories.dart';
import 'package:rinsr/data/repositories/repositories.dart';
import 'package:rinsr/data/shop/shop_scope.dart';
import 'package:rinsr/data/weather/open_meteo_weather_repository.dart';
import 'package:rinsr/data/weather/openweather_weather_repository.dart';
import 'package:rinsr/features/auth/login_screen.dart';
import 'package:rinsr/features/auth/session_provider.dart';
import 'package:rinsr/features/bookings/booking_schedule_screen.dart';
import 'package:rinsr/features/bookings/bookings_provider.dart';
import 'package:rinsr/features/customer_portal/check_my_order_screen.dart';
import 'package:rinsr/features/dashboard/dashboard_screen.dart';
import 'package:rinsr/features/feedback/feedback_provider.dart';
import 'package:rinsr/features/feedback/rate_service_screen.dart';
import 'package:rinsr/features/notifications/notifications_center_screen.dart';
import 'package:rinsr/features/notifications/sms_provider.dart';
import 'package:rinsr/features/orders/order_status_screen.dart';
import 'package:rinsr/features/orders/orders_provider.dart';
import 'package:rinsr/features/customers/customers_provider.dart';
import 'package:rinsr/features/settings/settings_provider.dart';
import 'package:rinsr/features/settings/settings_screen.dart';
import 'package:rinsr/features/shop/shop_provider.dart';
import 'package:rinsr/data/repositories/notification_gateway.dart';
import 'package:rinsr/models/booking.dart';
import 'package:rinsr/models/enums.dart';
import 'package:rinsr/models/feedback_entry.dart';
import 'package:rinsr/models/order.dart';
import 'package:rinsr/models/order_lookup.dart';
import 'package:rinsr/models/shop_profile.dart';
import 'package:rinsr/models/sms_log.dart';
import 'package:rinsr/models/weather_info.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _OfflineWeatherRepo implements WeatherRepository {
  const _OfflineWeatherRepo();

  @override
  Future<WeatherInfo> fetch(String shopLocation, {int turnaroundDays = 1}) async =>
      const WeatherInfo(available: false);
}

void main() {
  sqfliteFfiInit();

  group('Option 3 Per-Shop Workspace (ShopScope & ShopProvider)', () {
    test('ShopScope normalizes & generates clean 6-char codes and switches streams without leakage',
        () async {
      final code = ShopScope.generateCode();
      expect(code.length, 6);
      expect(RegExp(r'^[A-HJ-NP-Z2-9]{6}$').hasMatch(code), isTrue);
      expect(ShopScope.normalizeCode('  rn-4k 7p '), 'RN4K7P');

      final shopAStream = StreamController<List<String>>.broadcast();
      final shopBStream = StreamController<List<String>>.broadcast();
      addTearDown(() async {
        await shopAStream.close();
        await shopBStream.close();
      });

      final scope = ShopScope(store: InMemoryShopPrefsStore());
      final received = <List<String>>[];

      final sub = scope
          .switchStream<List<String>>(
            (shopId) =>
                shopId == 'shop_a' ? shopAStream.stream : shopBStream.stream,
            emptyValue: const [],
          )
          .listen(received.add);
      addTearDown(sub.cancel);

      // Initially disconnected -> empty list emitted.
      await Future<void>.delayed(Duration.zero);
      expect(received.last, isEmpty);

      // Connect Shop A -> receives only Shop A events.
      await scope.setActiveShop(const ShopProfile(
        shopId: 'shop_a',
        shopCode: 'AAA111',
        shopName: 'Shop A',
      ));
      shopAStream.add(['Order A1']);
      shopBStream.add(['Order B_leaked']);
      await Future<void>.delayed(Duration.zero);
      expect(received.last, ['Order A1']);

      // Switch to Shop B -> Shop A events are ignored, Shop B events arrive cleanly.
      await scope.setActiveShop(const ShopProfile(
        shopId: 'shop_b',
        shopCode: 'BBB222',
        shopName: 'Shop B',
      ));
      shopAStream.add(['Order A2_should_not_appear']);
      shopBStream.add(['Order B1']);
      await Future<void>.delayed(Duration.zero);
      expect(received.last, ['Order B1']);
      expect(
        received.any((list) => list.contains('Order A2_should_not_appear')),
        isFalse,
      );
      expect(
        received.any((list) => list.contains('Order B_leaked')),
        isFalse,
      );
    });

    test('SqfliteShopPrefsStore persists active Shop Code across app restarts',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('rinsr_shop_pref_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final db = await LocalDatabase.open(
        factoryOverride: databaseFactoryFfi,
        pathOverride: p.join(tempDir.path, 'prefs.db'),
      );
      addTearDown(db.close);

      final store = SqfliteShopPrefsStore(db);
      expect(await store.read(), isNull);

      final scope1 = ShopScope(store: store);
      await scope1.setActiveShop(const ShopProfile(
        shopId: 'shop_owner_1',
        shopCode: 'K7M4P2',
        shopName: 'Fresh Spin Laundry',
        ownerUid: 'owner_1',
      ));

      final scope2 = ShopScope(store: store);
      await scope2.restore();
      expect(scope2.hasShop, isTrue);
      expect(scope2.activeShopId, 'shop_owner_1');
      expect(scope2.activeShopCode, 'K7M4P2');
      expect(scope2.activeShopName, 'Fresh Spin Laundry');
    });

    test('ShopProvider connects by valid code, rejects invalid code, and renames shop',
        () async {
      final scope = ShopScope(store: InMemoryShopPrefsStore());
      final repo = MockShopRepository(initial: const [
        ShopProfile(
          shopId: 'shop_1',
          shopCode: 'K7M4P2',
          shopName: 'Sparkle Wash',
          ownerUid: 'u1',
        ),
      ]);
      final provider = ShopProvider(scope, repo);
      addTearDown(provider.dispose);

      await expectLater(
        provider.connectByCode('ZZZZZZ'),
        throwsA(isA<DomainException>()),
      );

      final connected = await provider.connectByCode('k7m-4p2');
      expect(connected.shopId, 'shop_1');
      expect(provider.activeShopCode, 'K7M4P2');
      expect(provider.activeShopName, 'Sparkle Wash');

      await provider.renameShop('Sparkle Wash QC');
      expect(provider.activeShopName, 'Sparkle Wash QC');
      expect((await repo.findByCode('K7M4P2'))?.shopName, 'Sparkle Wash QC');
    });
  });

  group('Revisions UI & business-logic flows (Tabs, Hidden Shop Code, Bookings, Branding)', () {
    testWidgets(
        'LoginScreen separates Owner and Customer tabs, hides Shop Code, and shows masked reviews',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final scope = ShopScope(
        initial: const ShopProfile(
          shopId: 'shop_1',
          shopCode: 'K7M4P2',
          shopName: 'Fresh Spin Laundry',
        ),
      );
      final shopRepo = MockShopRepository(initial: const [
        ShopProfile(
          shopId: 'shop_1',
          shopCode: 'K7M4P2',
          shopName: 'Fresh Spin Laundry',
        ),
      ]);
      final shop = ShopProvider(scope, shopRepo);
      final session = SessionProvider(MockAuthRepository());
      await session.restore();
      final feedback = FeedbackProvider(MockFeedbackRepository(initial: [
        FeedbackEntry(
          id: '1001_09171234561',
          orderNo: 'K7M4-1001',
          customerName: 'Maria Santos',
          rating: 5,
          comment: 'Fast turnaround!',
          createdAt: DateTime.now(),
        ),
      ]));

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: shop),
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider.value(value: feedback),
          ],
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Shop Code & private cloud subtitle are hidden on Login; both tabs are visible.
      expect(find.text('K7M4P2'), findsNothing);
      expect(
        find.text('Each new owner gets their own private cloud shop.'),
        findsNothing,
      );
      expect(find.text('Owner'), findsOneWidget);
      expect(find.text('Customer'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);

      // Toggle into Owner Signup mode anytime.
      await tester.ensureVisible(
          find.text('New shop owner? Create owner account'));
      await tester.tap(find.text('New shop owner? Create owner account'));
      await tester.pumpAndSettle();
      expect(find.text('Owner name'), findsOneWidget);
      expect(find.text('Laundry shop name (optional)'), findsOneWidget);

      // Switch to Customer tab -> customer actions & masked reviews show immediately without scrolling.
      await tester.tap(find.text('Customer'));
      await tester.pumpAndSettle();
      expect(find.text('Check my order'), findsOneWidget);
      expect(find.text('Book a drop-off or pickup'), findsOneWidget);
      expect(find.text('M**** S*****'), findsOneWidget);
      expect(find.text('K7M4P2'), findsNothing);

      shop.dispose();
      session.dispose();
    });

    testWidgets(
        'Shop Code is hidden on Dashboard & CheckMyOrder and shown ONLY in Owner Settings',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final scope = ShopScope(
        initial: const ShopProfile(
          shopId: 'shop_1',
          shopCode: 'K7M4P2',
          shopName: 'Fresh Spin Laundry',
        ),
      );
      final shopRepo = MockShopRepository(initial: const [
        ShopProfile(
          shopId: 'shop_1',
          shopCode: 'K7M4P2',
          shopName: 'Fresh Spin Laundry',
        ),
      ]);
      final shop = ShopProvider(scope, shopRepo);
      final authRepo = MockAuthRepository();
      final session = SessionProvider(authRepo);
      await session.signIn('owner@rinsr.com', 'owner123');
      final orders = OrdersProvider(MockOrderRepository());
      final customers = CustomersProvider(MockCustomerRepository());
      final sms =
          SmsProvider(MockSmsLogRepository(), SimulatedNotificationGateway());
      final settings = SettingsProvider(
        MockSettingsRepository(),
        const _OfflineWeatherRepo(),
      );
      await settings.startWatching();

      // 1) Dashboard shows Shop Name, hides Shop Code, and has no Users/Staff link.
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: shop),
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: customers),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: sms),
          ],
          child: const MaterialApp(
            key: ValueKey('dash'),
            home: Scaffold(body: DashboardScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Fresh Spin Laundry'), findsOneWidget);
      expect(find.text('K7M4P2'), findsNothing);
      await tester.scrollUntilVisible(find.text('Bookings'), 200);
      await tester.pumpAndSettle();
      expect(find.text('Users'), findsNothing);
      expect(find.text('Bookings'), findsOneWidget);
      expect(find.text('Feedback'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // 2) CheckMyOrder hides Shop Code completely.
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: shop),
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: const MaterialApp(
            key: ValueKey('check'),
            home: CheckMyOrderScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('K7M4P2'), findsNothing);
      expect(find.text('Connect with a Shop Code'), findsNothing);
      expect(find.text('Order number'), findsOneWidget);

      // 3) Owner Settings displays Shop Code, hides User management, and saves Shop Name.
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: shop),
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: const MaterialApp(
            key: ValueKey('settings'),
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Shop Code'), findsOneWidget);
      expect(find.text('K7M4P2'), findsOneWidget);
      expect(find.text('User management'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'Clean Wave Shop');
      await tester.tap(find.text('Save settings'));
      await tester.pumpAndSettle();

      expect(shop.activeShopName, 'Clean Wave Shop');
      expect(settings.settings.shopName, 'Clean Wave Shop');

      shop.dispose();
      session.dispose();
      orders.dispose();
      customers.dispose();
      settings.dispose();
      sms.dispose();
    });

    testWidgets(
        'Repeat customer booking with same name & mobile after a completed order is NOT marked Done',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final now = DateTime.now();
      final earlierToday = now.subtract(const Duration(hours: 2));

      // Customer already completed an earlier order today.
      final completedOrder = Order(
        orderNo: 'K7M4-1001',
        customerName: 'Maria Santos',
        mobile: '09171234561',
        service: ServiceType.washFold,
        weightKg: 4,
        pricePerKg: 40,
        rush: false,
        rushFee: 50,
        paymentStatus: PaymentStatus.paidCash,
        status: OrderStatus.pickedUp,
        createdAt: earlierToday,
        pickupDate: now,
        estimatedReadyDate: now,
        receiptIssued: true,
      );
      // Same customer makes a brand-new booking AFTER the earlier order was completed.
      final newBooking = Booking(
        id: 'BK-NEW001',
        docId: 'doc_new_1',
        type: BookingType.dropOff,
        date: now,
        slot: '3–5 PM',
        name: 'Maria Santos',
        mobile: '09171234561',
        status: BookingStatus.scheduled,
        orderNo: '',
        createdAt: now,
      );

      // Pure matcher check: earlier completed order must NOT attach to newer booking!
      final matched = OrdersProvider.matchOrdersToBookings(
        [newBooking],
        [completedOrder],
      );
      expect(matched.containsKey('doc_new_1'), isFalse);

      // UI check: BookingScheduleScreen shows "Pending drop-off" and active "Create order".
      final orders = OrdersProvider(MockOrderRepository(initial: [completedOrder]))
        ..startWatching();
      final bookings = BookingsProvider(
        MockBookingRepository(initial: [newBooking]),
      )..startWatching();
      final settings = SettingsProvider(
        MockSettingsRepository(),
        const _OfflineWeatherRepo(),
      );
      await settings.startWatching();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: bookings),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: const MaterialApp(home: BookingScheduleScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Maria Santos'), findsOneWidget);
      expect(find.text('Pending drop-off'), findsOneWidget);
      expect(find.text('Mark dropped off'), findsOneWidget);
      expect(find.text('Create order'), findsNothing);
      expect(find.textContaining('Done · Order'), findsNothing);

      // Once marked dropped off, Create order appears.
      await tester.tap(find.text('Mark dropped off'));
      await tester.pumpAndSettle();
      expect(find.text('Dropped off'), findsOneWidget);
      expect(find.text('Create order'), findsOneWidget);

      orders.dispose();
      bookings.dispose();
      settings.dispose();
    });

    test('Tiered delivery fees: 1–5 kg = ₱50, 6–10 kg = ₱100, 11+ kg = ₱150',
        () {
      expect(deliveryFeeForWeight(1), 50);
      expect(deliveryFeeForWeight(5), 50);
      expect(deliveryFeeForWeight(6), 100);
      expect(deliveryFeeForWeight(10), 100);
      expect(deliveryFeeForWeight(11), 150);
      expect(deliveryFeeForWeight(18.5), 150);

      final order5kg = Order(
        orderNo: 'K7M4-1001',
        customerName: 'Ana',
        mobile: '09171234561',
        service: ServiceType.washFold,
        weightKg: 5,
        pricePerKg: 40,
        rush: false,
        rushFee: 50,
        paymentStatus: PaymentStatus.unpaid,
        status: OrderStatus.ready,
        createdAt: DateTime.now(),
        pickupDate: DateTime.now(),
        estimatedReadyDate: DateTime.now(),
      );
      expect(order5kg.total, 200);
      final delivery5kg =
          order5kg.copyWith(deliveryOption: DeliveryOption.delivery);
      expect(delivery5kg.effectiveDeliveryFee, 50);
      expect(delivery5kg.total, 250);
      expect(delivery5kg.completionLabel, 'Delivered');

      final delivery8kg = order5kg.copyWith(
        weightKg: 8,
        deliveryOption: DeliveryOption.delivery,
      );
      expect(delivery8kg.effectiveDeliveryFee, 100);
      expect(delivery8kg.total, 420);

      final delivery12kg = order5kg.copyWith(
        weightKg: 12,
        deliveryOption: DeliveryOption.delivery,
      );
      expect(delivery12kg.effectiveDeliveryFee, 150);
      expect(delivery12kg.total, 630);
    });

    testWidgets(
        'NotificationsCenterScreen shows ordered booking as 1 active order (not active booking)',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final now = DateTime.now();
      final orderedBooking = Booking(
        id: 'BK-001',
        docId: 'doc_b1',
        type: BookingType.dropOff,
        date: now,
        slot: '1–3 PM',
        name: 'Maria Santos',
        mobile: '09171234561',
        status: BookingStatus.droppedOff,
        orderNo: 'K7M4-1001',
        createdAt: now.subtract(const Duration(hours: 1)),
      );
      final activeOrder = Order(
        orderNo: 'K7M4-1001',
        customerName: 'Maria Santos',
        mobile: '09171234561',
        service: ServiceType.washFold,
        weightKg: 4,
        pricePerKg: 40,
        rush: false,
        rushFee: 50,
        paymentStatus: PaymentStatus.unpaid,
        status: OrderStatus.washing,
        createdAt: now,
        pickupDate: now,
        estimatedReadyDate: now,
      );

      final orders = OrdersProvider(MockOrderRepository(initial: [activeOrder]))
        ..startWatching();
      final bookings = BookingsProvider(
        MockBookingRepository(initial: [orderedBooking]),
      )..startWatching();
      final sms =
          SmsProvider(MockSmsLogRepository(), SimulatedNotificationGateway());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: bookings),
            ChangeNotifierProvider.value(value: sms),
          ],
          child: const MaterialApp(home: NotificationsCenterScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0 pending bookings'), findsOneWidget);
      expect(find.text('1 active order'), findsWidgets);
      expect(find.textContaining('1 active booking'), findsNothing);
      expect(find.textContaining('#K7M4-1001 · Maria Santos'), findsOneWidget);

      orders.dispose();
      bookings.dispose();
      sms.dispose();
    });

    testWidgets(
        'Unfinished orders cannot be rated; Copy/Paste buttons and Dark Mode toggle work cleanly',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final now = DateTime.now();
      final inProgress = Order(
        orderNo: 'K7M4-1001',
        customerName: 'Maria Santos',
        mobile: '09171234561',
        service: ServiceType.washFold,
        weightKg: 4,
        pricePerKg: 40,
        rush: false,
        rushFee: 50,
        paymentStatus: PaymentStatus.unpaid,
        status: OrderStatus.ready,
        createdAt: now,
        pickupDate: now,
        estimatedReadyDate: now,
      );
      final orders = OrdersProvider(MockOrderRepository(initial: [inProgress]))
        ..startWatching();
      final settings = SettingsProvider(
        MockSettingsRepository(),
        const _OfflineWeatherRepo(),
      );
      await settings.startWatching();
      final feedback = FeedbackProvider(MockFeedbackRepository());
      final theme = ThemeProvider(store: InMemoryThemePrefsStore());

      // 1) ThemeProvider toggles Light <-> Dark mode.
      expect(theme.isDark, isFalse);
      await theme.toggle();
      expect(theme.isDark, isTrue);
      await theme.setDark(false);
      expect(theme.isDark, isFalse);

      // 2) CheckMyOrderScreen has Paste button and blocks rating while Ready (not done).
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: feedback),
            ChangeNotifierProvider.value(value: theme),
          ],
          child: const MaterialApp(home: CheckMyOrderScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Paste order number'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'K7M4-1001');
      await tester.enterText(find.byType(TextField).at(1), '09171234561');
      await tester.tap(find.text('Check status'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Rating unlocks once your order is completed (picked up or delivered).',
        ),
        findsOneWidget,
      );
      final rateBtn = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Rate our service'),
      );
      expect(rateBtn.onPressed, isNull);

      // 3) Direct navigation to RateServiceScreen with unfinished order also disables submit.
      final unfinishedLookup = OrderLookup(
        orderNo: 'K7M4-1001',
        customerName: 'Maria Santos',
        mobile: '09171234561',
        service: ServiceType.washFold,
        weightKg: 4,
        status: OrderStatus.ready,
        estimatedReadyDate: now,
        stamps: 2,
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: feedback),
          ],
          child: MaterialApp(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              settings: RouteSettings(arguments: unfinishedLookup),
              builder: (_) => const RateServiceScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Order still in progress'), findsOneWidget);
      final submitBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Submit feedback'),
      );
      expect(submitBtn.onPressed, isNull);

      // 4) OrderStatusScreen shows Copy button and Pickup/Delivery selector on Ready order.
      final customers = CustomersProvider(MockCustomerRepository());
      final sms =
          SmsProvider(MockSmsLogRepository(), SimulatedNotificationGateway());
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: customers),
            ChangeNotifierProvider.value(value: sms),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: MaterialApp(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              settings: const RouteSettings(arguments: 'K7M4-1001'),
              builder: (_) => const OrderStatusScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Copy order number'), findsOneWidget);
      expect(find.text('Pickup or Delivery'), findsOneWidget);
      expect(find.text('Delivery (+₱50)'), findsOneWidget);

      orders.dispose();
      customers.dispose();
      sms.dispose();
      settings.dispose();
      theme.dispose();
    });

    test('Unique shop-prefixed order numbers and shop-branded SMS & emails',
        () async {
      // 1) Shop-prefixed unique order numbers & lookup normalization.
      expect(
        FirestoreOrderRepository.formatShopOrderNo(
          1001,
          shopCode: 'K7M4P2',
          shopId: 'shop_1',
        ),
        'K7M4-1001',
      );
      expect(
        FirestoreOrderRepository.formatShopOrderNo(
          1001,
          shopCode: 'B9N3Q4',
          shopId: 'shop_2',
        ),
        'B9N3-1001',
      );
      expect(
        OrderLookup.key('#k7m4-1001', '0917 123 4561'),
        'K7M4-1001_09171234561',
      );

      // 2) SMS and Email Receipt use the Owner's Shop Name (not "Rinsr" or "Rinsr Laundry").
      final sms = SmsProvider(
        MockSmsLogRepository(),
        SimulatedNotificationGateway(),
        shopNameResolver: () => 'Fresh Spin Laundry',
      );
      final order = Order(
        orderNo: 'K7M4-1001',
        customerName: 'Ana Cruz',
        mobile: '09171234562',
        email: 'ana@gmail.com',
        service: ServiceType.washFold,
        weightKg: 3,
        pricePerKg: 40,
        rush: false,
        rushFee: 50,
        paymentStatus: PaymentStatus.paidGcash,
        status: OrderStatus.ready,
        createdAt: DateTime.now(),
        pickupDate: DateTime.now(),
        estimatedReadyDate: DateTime.now(),
        readyAt: DateTime.now().subtract(const Duration(days: 4)),
      );
      final booking = Booking(
        id: 'BK-001',
        type: BookingType.dropOff,
        date: DateTime.now(),
        slot: '1–3 PM',
        name: 'Ana Cruz',
        mobile: '09171234562',
        createdAt: DateTime.now(),
      );

      final createdLog = await sms.sendOrderCreatedSms(order);
      final readyLog = await sms.sendReadySms(order);
      final pickedLog = await sms.sendPickedUpSms(order);
      final bookLog = await sms.sendBookingReminder(booking);
      final emailLog = await sms.sendEmailReceipt(order);
      await sms.checkUnclaimedOrders([order]);

      for (final log in [createdLog, readyLog, pickedLog, bookLog, emailLog]) {
        expect(log.message, contains('Fresh Spin Laundry'));
        expect(log.message.toLowerCase(), isNot(contains('rinsr')));
      }
      final unclaimedLog = sms.latestFor(
        order.orderNo,
        type: NotificationType.unclaimedSms,
      );
      expect(unclaimedLog?.message, contains('Fresh Spin Laundry'));
      expect(unclaimedLog?.message.toLowerCase(), isNot(contains('rinsr')));
      sms.dispose();
    });
  });

  group('Open-Meteo live weather fallback', () {
    test('fetches clear and rainy forecasts, caches for 1 hour, and falls back when no OpenWeather key is set',
        () async {
      var geocodeCalls = 0;
      var forecastCalls = 0;
      var currentTime = DateTime(2026, 12, 15, 10, 0);
      var returnRain = false;

      final mockClient = MockClient((req) async {
        if (req.url.host == 'geocoding-api.open-meteo.com') {
          geocodeCalls++;
          final name = req.url.queryParameters['name'] ?? '';
          if (name.toLowerCase().contains('unknown')) {
            return http.Response(jsonEncode({'results': []}), 200);
          }
          return http.Response(
            jsonEncode({
              'results': [
                {'latitude': 14.6488, 'longitude': 121.0509},
              ],
            }),
            200,
          );
        }
        forecastCalls++;
        return http.Response(
          jsonEncode({
            'current': {
              'time': '2026-12-15T10:00',
              'temperature_2m': returnRain ? 27.4 : 31.2,
              'weather_code': returnRain ? 61 : 0,
            },
            'hourly': {
              'time': ['2026-12-15T10:00', '2026-12-15T11:00'],
              'precipitation_probability': returnRain ? [80, 70] : [10, 5],
              'precipitation': returnRain ? [2.1, 1.4] : [0.0, 0.0],
              'weather_code': returnRain ? [61, 63] : [0, 1],
            },
          }),
          200,
        );
      });

      final meteo = OpenMeteoWeatherRepository(
        client: mockClient,
        now: () => currentTime,
      );
      final live = LiveWeatherRepository(
        primary: OpenWeatherWeatherRepository(apiKey: ''),
        fallback: meteo,
      );

      // 1) Falls back seamlessly to Open-Meteo when OpenWeather key is empty.
      final clear = await live.fetch('Quezon City');
      expect(clear.available, isTrue);
      expect(clear.condition, 'Clear');
      expect(clear.tempC, 31);
      expect(clear.rainExpected, isFalse);
      expect(geocodeCalls, 1);
      expect(forecastCalls, 1);

      // 2) Cached for 1 hour.
      currentTime = currentTime.add(const Duration(minutes: 30));
      await live.fetch('Quezon City');
      expect(forecastCalls, 1);

      // 3) After 1 hour, refreshes and detects rain.
      returnRain = true;
      currentTime = currentTime.add(const Duration(hours: 1));
      final rainy = await live.fetch('Quezon City');
      expect(rainy.available, isTrue);
      expect(rainy.condition, 'Rain');
      expect(rainy.tempC, 27);
      expect(rainy.rainExpected, isTrue);
      expect(forecastCalls, 2);

      // 4) Unknown city gracefully returns unavailable.
      final unknown = await live.fetch('UnknownFakeCityXYZ');
      expect(unknown.available, isFalse);
    });
  });

  group('LiveEmailSender (Brevo, EmailJS & simulated fallback)', () {
    test('sends formatted receipt via Brevo and handles API errors cleanly',
        () async {
      Map<String, dynamic>? capturedBody;
      String? capturedKey;

      final brevoSender = LiveEmailSender(
        brevoApiKey: 'xkeysib-test-123',
        brevoSenderEmail: 'owner@rinsr.com',
        brevoSenderName: 'Rinsr Demo',
        client: MockClient((req) async {
          expect(req.url.toString(), 'https://api.brevo.com/v3/smtp/email');
          capturedKey = req.headers['api-key'];
          capturedBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({'messageId': '<ok@brevo>'}), 201);
        }),
      );

      final res = await brevoSender.send(
        email: 'customer@gmail.com',
        subject: 'Fresh Spin Laundry Receipt - Order #K7M4-1001',
        body: 'Total: PHP 210',
        senderName: 'Fresh Spin Laundry',
      );
      expect(res.success, isTrue);
      expect(res.provider, 'brevo');
      expect(capturedKey, 'xkeysib-test-123');
      expect((capturedBody?['sender'] as Map)['email'], 'owner@rinsr.com');
      expect((capturedBody?['sender'] as Map)['name'], 'Fresh Spin Laundry');
      expect(((capturedBody?['to'] as List).first as Map)['email'],
          'customer@gmail.com');
      expect(capturedBody?['htmlContent'], contains('PHP 210'));
      expect(capturedBody?['htmlContent'], contains('Fresh Spin Laundry'));
      expect(
        (capturedBody?['htmlContent'] as String).toLowerCase(),
        isNot(contains('rinsr')),
      );

      // Error handling on 401
      final failingBrevo = LiveEmailSender(
        brevoApiKey: 'bad-key',
        brevoSenderEmail: 'owner@rinsr.com',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'message': 'Key not found'}),
            401,
          ),
        ),
      );
      final errRes = await failingBrevo.send(
        email: 'customer@gmail.com',
        subject: 'Receipt',
        body: 'Body',
      );
      expect(errRes.success, isFalse);
      expect(errRes.error, 'Key not found');
    });

    test('sends receipt via EmailJS and falls back to simulated when unconfigured',
        () async {
      final emailJs = LiveEmailSender(
        emailJsServiceId: 'svc_123',
        emailJsTemplateId: 'tpl_456',
        emailJsPublicKey: 'pub_789',
        client: MockClient((req) async {
          expect(req.url.toString(),
              'https://api.emailjs.com/api/v1.0/email/send');
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['service_id'], 'svc_123');
          expect(body['template_id'], 'tpl_456');
          expect((body['template_params'] as Map)['to_email'], 'ana@gmail.com');
          return http.Response('OK', 200);
        }),
      );
      final ok = await emailJs.send(
        email: 'ana@gmail.com',
        subject: 'Rinsr Receipt',
        body: 'Total: PHP 160',
      );
      expect(ok.success, isTrue);
      expect(ok.provider, 'emailjs');

      final unconfigured = LiveEmailSender(
        brevoApiKey: '',
        brevoSenderEmail: '',
        emailJsServiceId: '',
        emailJsTemplateId: '',
        emailJsPublicKey: '',
      );
      final sim = await unconfigured.send(
        email: 'ana@gmail.com',
        subject: 'Rinsr Receipt',
        body: 'Total: PHP 160',
      );
      expect(sim.success, isTrue);
      expect(sim.provider, 'simulated');
    });
  });
}
