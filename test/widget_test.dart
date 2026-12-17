import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:rinsr/core/constants/app_constants.dart';
import 'package:rinsr/core/constants/routes.dart';
import 'package:rinsr/core/utils/formatters.dart';
import 'package:rinsr/core/utils/validators.dart';
import 'package:rinsr/core/widgets/rinsr_logo.dart';
import 'package:rinsr/data/mock/mock_repositories.dart';
import 'package:rinsr/data/mock/mock_seed.dart';
import 'package:rinsr/data/repositories/auth_repository.dart';
import 'package:rinsr/data/repositories/notification_gateway.dart';
import 'package:rinsr/data/repositories/repositories.dart';
import 'package:rinsr/data/weather/openweather_weather_repository.dart';
import 'package:rinsr/features/auth/login_screen.dart';
import 'package:rinsr/features/auth/session_provider.dart';
import 'package:rinsr/features/bookings/book_screen.dart';
import 'package:rinsr/features/bookings/booking_schedule_screen.dart';
import 'package:rinsr/features/bookings/bookings_provider.dart';
import 'package:rinsr/features/customer_portal/check_my_order_screen.dart';
import 'package:rinsr/features/customers/customer_detail_screen.dart';
import 'package:rinsr/features/customers/customers_provider.dart';
import 'package:rinsr/features/customers/customers_screen.dart';
import 'package:rinsr/features/dashboard/dashboard_screen.dart';
import 'package:rinsr/features/notifications/notification_messages_screen.dart';
import 'package:rinsr/features/notifications/notifications_center_screen.dart';
import 'package:rinsr/features/notifications/sms_provider.dart';
import 'package:rinsr/features/orders/new_order_screen.dart';
import 'package:rinsr/features/orders/order_status_screen.dart';
import 'package:rinsr/features/orders/orders_provider.dart';
import 'package:rinsr/features/orders/orders_screen.dart';
import 'package:rinsr/features/orders/receipt_screen.dart';
import 'package:rinsr/features/reports/report_pdf.dart';
import 'package:rinsr/features/reports/reports_screen.dart';
import 'package:rinsr/features/settings/settings_provider.dart';
import 'package:rinsr/models/app_user.dart';
import 'package:rinsr/models/booking.dart';
import 'package:rinsr/models/customer.dart';
import 'package:rinsr/models/enums.dart';
import 'package:rinsr/models/order.dart';
import 'package:rinsr/models/sms_log.dart';
import 'package:rinsr/models/weather_info.dart';

void main() {
  group('Validators', () {
    test('name is required', () {
      expect(Validators.name(''), isNotNull);
      expect(Validators.name('Maria'), isNull);
    });

    test('mobile needs 11 digits', () {
      expect(Validators.mobile('0912 345'), isNotNull);
      expect(Validators.mobile('09123456789'), isNull);
      expect(Validators.mobile('0912 345 6789'), isNull);
    });

    test('weight must be above zero', () {
      expect(Validators.weight('0'), 'Must be above zero.');
      expect(Validators.weight(''), isNotNull);
      expect(Validators.weight('2.5'), isNull);
    });
  });

  group('Order', () {
    test('total is weight x price per kilo, plus rush fee', () {
      final base = seedOrders().firstWhere((o) => o.orderNo == '1002');
      expect(base.total, 3.5 * 40);
      final rush = seedOrders().firstWhere((o) => o.orderNo == '1003');
      expect(rush.total, 2 * 40 + 50);
    });

    test('ready for more than 3 days is unclaimed', () {
      final old = seedOrders().firstWhere((o) => o.orderNo == '1001');
      final recent = seedOrders().firstWhere((o) => o.orderNo == '1005');
      expect(old.isUnclaimed, isTrue);
      expect(recent.isUnclaimed, isFalse);
    });
  });

  group('Repositories and providers', () {
    test('order create, lookup, update and delete work', () async {
      final repo = MockOrderRepository(initial: []);
      final provider = OrdersProvider(repo);

      final created = await provider.create(
        customerName: 'Maria Santos',
        mobile: '09171234561',
        email: '',
        service: ServiceType.washFold,
        weightKg: 3,
        pricePerKg: 40,
        rush: false,
        rushFee: 50,
        paymentStatus: PaymentStatus.unpaid,
        pickupDate: DateTime(2026, 12, 2),
        estimatedReadyDate: DateTime(2026, 12, 2),
        customerStamps: 2,
      );
      expect(created.orderNo, '1001');
      expect(await provider.lookup('1001', '09170000000'), isNull);

      final found = await provider.lookup('#1001', '0917 123 4561');
      expect(found, isNotNull);
      expect(found!.stamps, 2);

      final updated = await provider.advance(created);
      expect(updated?.status, OrderStatus.washing);

      await provider.delete(updated!);
      expect(await provider.lookup('1001', '09171234561'), isNull);
      provider.dispose();
    });

    test('booking stops when slot reaches limit and frees up on delete',
        () async {
      final repo = MockBookingRepository(initial: [], limit: 2);
      final provider = BookingsProvider(repo);
      final date = DateTime(2026, 12, 5);
      final slot = kTimeSlots.first;

      final first = await provider.book(
        type: BookingType.dropOff,
        date: date,
        slot: slot,
        name: 'Maria',
        mobile: '09171234561',
        address: '',
      );
      await provider.book(
        type: BookingType.dropOff,
        date: date,
        slot: slot,
        name: 'Juan',
        mobile: '09171234562',
        address: '',
      );

      await expectLater(
        provider.book(
          type: BookingType.dropOff,
          date: date,
          slot: slot,
          name: 'Ana',
          mobile: '09171234563',
          address: '',
        ),
        throwsA(isA<SlotFullException>()),
      );

      await provider.delete(first);
      final third = await provider.book(
        type: BookingType.dropOff,
        date: date,
        slot: slot,
        name: 'Ana',
        mobile: '09171234563',
        address: '',
      );
      expect(third.name, 'Ana');
    });

    testWidgets(
        'BookingScheduleScreen displays customer bookings for today and future dates',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final repo = MockBookingRepository(initial: [], limit: 3);
      final bookings = BookingsProvider(repo);
      final settings = SettingsProvider(
        MockSettingsRepository(),
        _FixedWeatherRepo(const WeatherInfo(available: false)),
      );
      await settings.startWatching();

      final today = dateOnly(DateTime.now());
      final tomorrow = today.add(const Duration(days: 1));
      await bookings.book(
        type: BookingType.pickup,
        date: tomorrow,
        slot: kTimeSlots[1],
        name: 'Pedro Reyes',
        mobile: '09179998888',
        address: '10 Mabini St',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: bookings),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: const MaterialApp(home: BookingScheduleScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Tomorrow's date pill appears immediately even while viewing today:
      final pillFinder = find.text('${shortDate(tomorrow)} (1)');
      expect(pillFinder, findsOneWidget);

      await tester.tap(pillFinder);
      await tester.pumpAndSettle();

      expect(find.text('Pedro Reyes'), findsOneWidget);
      expect(find.textContaining('10 Mabini St'), findsOneWidget);

      settings.dispose();
    });

    testWidgets('OrdersScreen updates in real time via StreamBuilder',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final repo = MockOrderRepository(initial: []);
      final provider = OrdersProvider(repo);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(home: Scaffold(body: OrdersScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No orders match your search.'), findsOneWidget);

      final created = await provider.create(
        customerName: 'Maria Santos',
        mobile: '09171234561',
        email: '',
        service: ServiceType.washFold,
        weightKg: 3.5,
        pricePerKg: 40,
        rush: false,
        rushFee: 50,
        paymentStatus: PaymentStatus.unpaid,
        pickupDate: DateTime(2026, 12, 2),
        estimatedReadyDate: DateTime(2026, 12, 2),
        customerStamps: 0,
      );
      await tester.pumpAndSettle();

      expect(find.text('#1001 · Maria Santos'), findsOneWidget);
      expect(find.text('Received'), findsNWidgets(2));

      final updated = await provider.advance(created);
      await tester.pumpAndSettle();
      expect(find.text('Washing'), findsNWidgets(2));

      await provider.delete(updated!);
      await tester.pumpAndSettle();
      expect(find.text('#1001 · Maria Santos'), findsNothing);
      provider.dispose();
    });
  });

  group('Weather estimate', () {
    Map<String, dynamic> slot({
      double temp = 30,
      int id = 800,
      String main = 'Clear',
      double pop = 0.0,
      double? rain3h,
    }) =>
        {
          'main': {'temp': temp},
          'weather': [
            {'id': id, 'main': main},
          ],
          'pop': pop,
          if (rain3h != null) 'rain': {'3h': rain3h},
        };

    test('detects rain via id < 600, pop >= 0.5, or rain.3h > 0 within window',
        () async {
      final clearBody = jsonEncode({
        'list': [
          for (var i = 0; i < 8; i++) slot(temp: 31.4, id: 800, main: 'Clear'),
          // 9th slot (hour 24+) has rain, outside 1-day turnaround window:
          slot(id: 500, main: 'Rain', pop: 0.9, rain3h: 2.0),
        ],
      });
      final clearRepo = OpenWeatherWeatherRepository(
        apiKey: 'test-key',
        client: MockClient((_) async => http.Response(clearBody, 200)),
      );
      final clearInfo = await clearRepo.fetch('Quezon City');
      expect(clearInfo.available, isTrue);
      expect(clearInfo.condition, 'Clear');
      expect(clearInfo.tempC, 31);
      expect(clearInfo.rainExpected, isFalse);

      // Same feed with 2-day turnaround picks up slot #9:
      final twoDayInfo =
          await clearRepo.fetch('Quezon City', turnaroundDays: 2);
      expect(twoDayInfo.rainExpected, isTrue);

      // pop >= 0.5 triggers rain even with cloudy code 803:
      final popBody = jsonEncode({
        'list': [slot(id: 803, main: 'Clouds', pop: 0.5)],
      });
      final popRepo = OpenWeatherWeatherRepository(
        apiKey: 'test-key',
        client: MockClient((_) async => http.Response(popBody, 200)),
      );
      expect((await popRepo.fetch('Manila')).rainExpected, isTrue);

      // rain.3h > 0 triggers rain:
      final volumeBody = jsonEncode({
        'list': [slot(id: 801, main: 'Clouds', pop: 0.1, rain3h: 0.4)],
      });
      final volumeRepo = OpenWeatherWeatherRepository(
        apiKey: 'test-key',
        client: MockClient((_) async => http.Response(volumeBody, 200)),
      );
      expect((await volumeRepo.fetch('Manila')).rainExpected, isTrue);
    });

    test('caches for 1 hour and refreshes after expiry or location change',
        () async {
      var calls = 0;
      var currentTime = DateTime(2026, 12, 1, 10, 0);
      final body = jsonEncode({
        'list': [
          {'main': {'temp': 29}, 'weather': [{'id': 800, 'main': 'Clear'}], 'pop': 0},
        ],
      });
      final repo = OpenWeatherWeatherRepository(
        apiKey: 'test-key',
        now: () => currentTime,
        client: MockClient((req) async {
          calls++;
          expect(req.url.queryParameters['appid'], 'test-key');
          return http.Response(body, 200);
        }),
      );

      await repo.fetch('Quezon City');
      expect(calls, 1);

      currentTime = currentTime.add(const Duration(minutes: 45));
      await repo.fetch('Quezon City');
      expect(calls, 1);

      // Location change invalidates cache immediately:
      await repo.fetch('Makati');
      expect(calls, 2);

      // After 1 hour passes, refreshes again:
      currentTime = currentTime.add(const Duration(hours: 1));
      await repo.fetch('Makati');
      expect(calls, 3);
    });

    test('returns unavailable on missing key or API error without caching',
        () async {
      final noKeyRepo = OpenWeatherWeatherRepository(
        apiKey: '',
        client: MockClient((_) async => throw StateError('should not call')),
      );
      expect((await noKeyRepo.fetch('Quezon City')).available, isFalse);

      var calls = 0;
      final flakyRepo = OpenWeatherWeatherRepository(
        apiKey: 'test-key',
        client: MockClient((_) async {
          calls++;
          if (calls == 1) return http.Response('error', 500);
          return http.Response(
            jsonEncode({
              'list': [
                {'main': {'temp': 28}, 'weather': [{'id': 500, 'main': 'Rain'}], 'pop': 0.8},
              ],
            }),
            200,
          );
        }),
      );
      final first = await flakyRepo.fetch('Quezon City');
      expect(first.available, isFalse);
      final second = await flakyRepo.fetch('Quezon City');
      expect(second.available, isTrue);
      expect(second.rainExpected, isTrue);
      expect(calls, 2);
    });

    test('SettingsProvider adds 1 extra day only when rain is forecast',
        () async {
      final orderDate = DateTime(2026, 12, 1, 14, 30);

      final rainySettings = SettingsProvider(
        MockSettingsRepository(),
        _FixedWeatherRepo(const WeatherInfo(
          available: true,
          condition: 'Rain',
          tempC: 27,
          rainExpected: true,
        )),
      );
      await rainySettings.startWatching();
      expect(rainySettings.estimatedReady(orderDate), DateTime(2026, 12, 3));
      expect(
          rainySettings.weatherNote, 'Rain expected, 1 extra drying day added.');
      rainySettings.dispose();

      final clearSettings = SettingsProvider(
        MockSettingsRepository(),
        _FixedWeatherRepo(const WeatherInfo(
          available: true,
          condition: 'Clear',
          tempC: 32,
          rainExpected: false,
        )),
      );
      await clearSettings.startWatching();
      expect(clearSettings.estimatedReady(orderDate), DateTime(2026, 12, 2));
      expect(clearSettings.weatherNote, isEmpty);
      clearSettings.dispose();

      final failedSettings = SettingsProvider(
        MockSettingsRepository(),
        _FixedWeatherRepo(const WeatherInfo(available: false)),
      );
      await failedSettings.startWatching();
      expect(failedSettings.estimatedReady(orderDate), DateTime(2026, 12, 2));
      expect(failedSettings.weatherNote, 'Weather unavailable');
      failedSettings.dispose();
    });

    testWidgets(
        'Dashboard, NewOrder and CheckMyOrder show rain note and fallback',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final session = SessionProvider(_FakeAuthRepo());
      await session.restore();

      final orders = OrdersProvider(MockOrderRepository());
      final customers = CustomersProvider(MockCustomerRepository());
      final sms =
          SmsProvider(MockSmsLogRepository(), SimulatedNotificationGateway());
      final rainyRepo = OpenWeatherWeatherRepository(
        apiKey: 'test-key',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'list': [
                {
                  'main': {'temp': 27.2},
                  'weather': [
                    {'id': 500, 'main': 'Rain'},
                  ],
                  'pop': 0.85,
                },
              ],
            }),
            200,
          ),
        ),
      );
      final settings =
          SettingsProvider(MockSettingsRepository(), rainyRepo);
      await settings.startWatching();

      Widget wrap(Widget child) => MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: session),
              ChangeNotifierProvider.value(value: orders),
              ChangeNotifierProvider.value(value: customers),
              ChangeNotifierProvider.value(value: settings),
              ChangeNotifierProvider.value(value: sms),
            ],
            child: MaterialApp(home: Scaffold(body: child)),
          );

      // 1) Dashboard shows rainy forecast
      await tester.pumpWidget(wrap(const DashboardScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Rain · 27°C'), findsOneWidget);
      expect(
          find.text('Rain expected, 1 extra drying day added.'), findsOneWidget);

      // 2) New Order shows +2 days estimate and rain note
      final rainyExpected = longDate(dateOnly(DateTime.now()).add(const Duration(days: 2)));
      await tester.pumpWidget(wrap(const NewOrderScreen()));
      await tester.pumpAndSettle();
      expect(find.textContaining('Estimated ready: $rainyExpected'),
          findsOneWidget);
      expect(find.textContaining('Rain expected, 1 extra drying day added.'),
          findsOneWidget);

      // 3) Check My Order shows rain note for order 1002
      await tester.pumpWidget(wrap(const CheckMyOrderScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '1002');
      await tester.enterText(find.byType(TextField).at(1), '09171234561');
      await tester.tap(find.text('Check status'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Rain expected, 1 extra drying day added.'),
          findsOneWidget);

      // 4) Failure fallback shows "Weather unavailable" and normal (+1 day) estimate
      final failingSettings = SettingsProvider(
        MockSettingsRepository(),
        OpenWeatherWeatherRepository(apiKey: ''),
      );
      await failingSettings.startWatching();

      Widget wrapFailed(Widget child) => MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: session),
              ChangeNotifierProvider.value(value: orders),
              ChangeNotifierProvider.value(value: customers),
              ChangeNotifierProvider.value(value: failingSettings),
              ChangeNotifierProvider.value(value: sms),
            ],
            child: MaterialApp(home: Scaffold(body: child)),
          );

      await tester.pumpWidget(wrapFailed(const DashboardScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Weather unavailable'), findsOneWidget);

      final normalExpected = longDate(dateOnly(DateTime.now()).add(const Duration(days: 1)));
      await tester.pumpWidget(wrapFailed(const NewOrderScreen()));
      await tester.pumpAndSettle();
      expect(find.textContaining('Estimated ready: $normalExpected'),
          findsOneWidget);
      expect(find.textContaining('Weather unavailable'), findsOneWidget);

      await tester.pumpWidget(wrapFailed(const CheckMyOrderScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '1002');
      await tester.enterText(find.byType(TextField).at(1), '09171234561');
      await tester.tap(find.text('Check status'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Weather unavailable'), findsOneWidget);

      orders.dispose();
      customers.dispose();
      sms.dispose();
      settings.dispose();
      failingSettings.dispose();
    });
  });

  group('Notifications (Phase 5)', () {
    test('logs Ready SMS, booking reminder, unclaimed check, and email receipt',
        () async {
      final smsRepo = MockSmsLogRepository();
      final sms = SmsProvider(smsRepo, SimulatedNotificationGateway());
      final orders = seedOrders();
      final readyOrder = orders.firstWhere((o) => o.orderNo == '1002');
      final unclaimedOrder = orders.firstWhere((o) => o.orderNo == '1001');

      final readyLog = await sms.sendReadySms(readyOrder);
      expect(readyLog.success, isTrue);
      expect(readyLog.type, NotificationType.readySms);

      final booking = Booking(
        id: 'BK-1001',
        type: BookingType.dropOff,
        date: DateTime(2026, 12, 5),
        slot: kTimeSlots.first,
        name: 'Maria Santos',
        mobile: '09171234561',
        createdAt: DateTime(2026, 12, 1),
      );
      final bookingLog = await sms.sendBookingReminder(booking);
      expect(bookingLog.success, isTrue);
      expect(bookingLog.type, NotificationType.bookingReminder);

      // Daily check sends once for order 1001 (Ready > 3 days) and skips 1005 (1 day).
      final firstCount = await sms.checkUnclaimedOrders(orders);
      expect(firstCount, 1);
      final secondCount = await sms.checkUnclaimedOrders(orders);
      expect(secondCount, 0);
      expect(
        sms.latestFor(unclaimedOrder.orderNo,
            type: NotificationType.unclaimedSms),
        isNotNull,
      );

      final emailLog = await sms.sendEmailReceipt(readyOrder);
      expect(emailLog.success, isTrue);
      expect(emailLog.type, NotificationType.emailReceipt);

      sms.dispose();
    });

    testWidgets('NotificationMessagesScreen shows error with Retry and recovers',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final gateway = _FlakyGateway(failFirstSms: true);
      final smsRepo = MockSmsLogRepository();
      final sms = SmsProvider(smsRepo, gateway);
      final orders = OrdersProvider(MockOrderRepository());

      final order = seedOrders().firstWhere((o) => o.orderNo == '1005');
      await sms.sendReadySms(order);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: sms),
          ],
          child: MaterialApp(
            onGenerateRoute: (_) => MaterialPageRoute(
              settings: const RouteSettings(arguments: '1005'),
              builder: (_) => const NotificationMessagesScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SMS could not be sent'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('SMS sent'), findsOneWidget);
      expect(find.text('SMS could not be sent'), findsNothing);

      orders.dispose();
      sms.dispose();
    });
  });

  group('Reports and PDF (Phase 6)', () {
    testWidgets('ReportsScreen renders Day/Week/Month, BarChart, and builds PDF',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final ordersList = seedOrders();
      final orders = OrdersProvider(MockOrderRepository(initial: ordersList));

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: orders,
          child: const MaterialApp(home: Scaffold(body: ReportsScreen())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Income today'), findsOneWidget);
      expect(find.text('₱130'), findsOneWidget); // 1003 (paid GCash today: 2*40+50)
      expect(find.byType(BarChart), findsOneWidget);

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(find.text('Income this week'), findsOneWidget);

      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      expect(find.text('Income this month'), findsOneWidget);

      final pdfBytes = await buildReportPdf(
        period: ReportPeriod.week,
        orders: ordersList,
        shopLocation: 'Quezon City',
      );
      expect(pdfBytes.length, greaterThan(500));
      expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');

      orders.dispose();
    });
  });

  group('Brand & UI polish', () {
    testWidgets(
        'LoginScreen renders RinsrLogo and toggles password visibility',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final session = SessionProvider(_FakeAuthRepo());

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: session,
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RinsrLogo), findsOneWidget);
      expect(find.byType(RinsrMark), findsOneWidget);
      expect(find.text('rinsr'), findsOneWidget);

      final passwordFieldFinder = find.byWidgetPredicate(
        (w) => w is EditableText && w.obscureText == true,
      );
      expect(passwordFieldFinder, findsOneWidget);

      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();

      expect(
        find.byWidgetPredicate(
          (w) => w is EditableText && w.obscureText == true,
        ),
        findsNothing,
      );
      expect(find.byTooltip('Hide password'), findsOneWidget);

      session.dispose();
    });

    testWidgets(
        'DashboardScreen renders compact logo and filters on status tap',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final session = SessionProvider(_FakeAuthRepo());
      await session.restore();
      final orders = OrdersProvider(MockOrderRepository());
      final customers = CustomersProvider(MockCustomerRepository());
      final sms =
          SmsProvider(MockSmsLogRepository(), SimulatedNotificationGateway());
      final settings = SettingsProvider(
        MockSettingsRepository(),
        const _FixedWeatherRepo(WeatherInfo(
          available: true,
          condition: 'Clear',
          tempC: 31,
          rainExpected: false,
        )),
      );
      await settings.startWatching();

      OrderStatus? selectedStatus;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: customers),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: sms),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DashboardScreen(
                onSelectStatus: (status) => selectedStatus = status,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RinsrLogo), findsOneWidget);
      expect(find.text('rinsr'), findsOneWidget);
      expect(find.text('Orders by status'), findsOneWidget);

      await tester.tap(find.text('Washing').first);
      await tester.pump();
      expect(selectedStatus, OrderStatus.washing);

      orders.dispose();
      customers.dispose();
      sms.dispose();
      settings.dispose();
      session.dispose();
    });
  });

  group('Workflow refinements', () {
    test('past booking days and started time slots are marked past', () {
      final now = DateTime(2026, 12, 1, 10, 15);
      final yesterday = DateTime(2026, 11, 30);
      final today = DateTime(2026, 12, 1);
      final tomorrow = DateTime(2026, 12, 2);

      // Yesterday: every slot is past
      for (final slot in kTimeSlots) {
        expect(BookingsProvider.isSlotPast(yesterday, slot, now: now), isTrue);
      }
      // Today at 10:15 AM: 8-10 AM and 10 AM-12 PM have started -> past
      expect(BookingsProvider.isSlotPast(today, kTimeSlots[0], now: now), isTrue);
      expect(BookingsProvider.isSlotPast(today, kTimeSlots[1], now: now), isTrue);
      // 1-3 PM starts at 13:00 -> still upcoming
      expect(BookingsProvider.isSlotPast(today, kTimeSlots[2], now: now), isFalse);
      // Tomorrow: all slots open
      for (final slot in kTimeSlots) {
        expect(BookingsProvider.isSlotPast(tomorrow, slot, now: now), isFalse);
      }
    });

    test('booking prevents creating duplicate order and tracks fulfillment status',
        () async {
      final repo = MockBookingRepository(initial: [], limit: 3);
      final bookings = BookingsProvider(repo);
      final created = await bookings.book(
        type: BookingType.pickup,
        date: DateTime(2026, 12, 2),
        slot: kTimeSlots[0],
        name: 'Elena Cruz',
        mobile: '09171112222',
        address: '45 Katipunan Ave',
      );
      expect(created.status, BookingStatus.scheduled);
      expect(created.statusLabel, 'Pending pickup');
      expect(created.hasOrder, isFalse);

      await bookings.attachOrder(created.docId!, '1009');
      final linked = await bookings.byId(created.docId!);
      expect(linked?.hasOrder, isTrue);
      expect(linked?.orderNo, '1009');
      expect(linked?.status, BookingStatus.pickedUp);

      await expectLater(
        bookings.attachOrder(created.docId!, '1010'),
        throwsA(isA<BookingAlreadyOrderedException>()),
      );
      bookings.dispose();
    });

    testWidgets(
        'BookingScheduleScreen shows handover status and locks second Create order',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final repo = MockBookingRepository(initial: [], limit: 3);
      final bookings = BookingsProvider(repo);
      final settings = SettingsProvider(
        MockSettingsRepository(),
        const _FixedWeatherRepo(WeatherInfo(available: false)),
      );
      await settings.startWatching();

      final tomorrow = dateOnly(DateTime.now()).add(const Duration(days: 1));
      final b = await bookings.book(
        type: BookingType.dropOff,
        date: tomorrow,
        slot: kTimeSlots[0],
        name: 'Carlos Mendoza',
        mobile: '09172223333',
        address: '',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: bookings),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: const MaterialApp(home: BookingScheduleScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('${shortDate(tomorrow)} (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Pending drop-off'), findsOneWidget);
      expect(find.text('Mark dropped off'), findsOneWidget);
      // Create order is hidden until dropped off or picked up first.
      expect(find.text('Create order'), findsNothing);

      await tester.tap(find.text('Mark dropped off'));
      await tester.pumpAndSettle();
      expect(find.text('Dropped off'), findsOneWidget);
      expect(find.text('Create order'), findsOneWidget);

      await bookings.attachOrder(b.docId!, '1020');
      await tester.pumpAndSettle();
      expect(find.text('Create order'), findsNothing);
      expect(find.text('View order #1020'), findsOneWidget);

      settings.dispose();
      bookings.dispose();
    });

    testWidgets(
        'DashboardScreen shows Notifications bell icon and opens NotificationsCenterScreen',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final session = SessionProvider(_FakeAuthRepo());
      await session.restore();
      final orders = OrdersProvider(MockOrderRepository(initial: []));
      final customers = CustomersProvider(MockCustomerRepository());
      final sms =
          SmsProvider(MockSmsLogRepository(), SimulatedNotificationGateway());
      final bookings = BookingsProvider(MockBookingRepository(initial: []));
      bookings.startWatching();
      await bookings.book(
        type: BookingType.pickup,
        date: dateOnly(DateTime.now()).add(const Duration(days: 1)),
        slot: kTimeSlots[2],
        name: 'Nora Reyes',
        mobile: '09173334444',
        address: '88 Aurora Blvd',
      );
      final settings = SettingsProvider(
        MockSettingsRepository(),
        const _FixedWeatherRepo(WeatherInfo(available: false)),
      );
      await settings.startWatching();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: customers),
            ChangeNotifierProvider.value(value: bookings),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: sms),
          ],
          child: MaterialApp(
            home: const Scaffold(body: DashboardScreen()),
            routes: {
              Routes.notificationsCenter: (_) =>
                  const NotificationsCenterScreen(),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Alert banner is NOT placed on the Dashboard body; tap bell to open Notifications screen.
      expect(find.textContaining('Nora Reyes'), findsNothing);
      expect(find.byTooltip('Notifications'), findsOneWidget);

      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();

      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('1 pending booking'), findsWidgets);
      expect(find.textContaining('Nora Reyes'), findsOneWidget);

      orders.dispose();
      customers.dispose();
      bookings.dispose();
      sms.dispose();
      settings.dispose();
      session.dispose();
    });

    testWidgets(
        'Ready order requires Issue receipt before Picked up and supports GCash, Bank transfer, and Cash',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final orderRepo = MockOrderRepository(initial: [
        Order(
          orderNo: '1050',
          customerName: 'Liza Tan',
          mobile: '09174445555',
          service: ServiceType.washFold,
          weightKg: 4,
          pricePerKg: 40,
          rush: false,
          rushFee: 50,
          paymentStatus: PaymentStatus.unpaid,
          status: OrderStatus.ready,
          createdAt: DateTime(2026, 12, 1, 9),
          pickupDate: DateTime(2026, 12, 2),
          estimatedReadyDate: DateTime(2026, 12, 2),
          readyAt: DateTime(2026, 12, 1, 12),
        ),
      ]);
      final orders = OrdersProvider(orderRepo);
      final customers = CustomersProvider(MockCustomerRepository());
      final sms =
          SmsProvider(MockSmsLogRepository(), SimulatedNotificationGateway());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: customers),
            ChangeNotifierProvider.value(value: sms),
          ],
          child: MaterialApp(
            onGenerateRoute: (settings) {
              if (settings.name == Routes.receipt) {
                return MaterialPageRoute(
                  settings: settings,
                  builder: (_) => const ReceiptScreen(),
                );
              }
              return MaterialPageRoute(
                settings: const RouteSettings(arguments: '1050'),
                builder: (_) => const OrderStatusScreen(),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Must issue receipt first on Ready order
      expect(find.text('Issue receipt'), findsOneWidget);
      expect(find.text('Mark as Picked up'), findsNothing);

      await tester.tap(find.text('Issue receipt'));
      await tester.pumpAndSettle();

      // ReceiptScreen exposes all 3 payment methods
      await tester.ensureVisible(find.text('GCash'));
      expect(find.text('GCash'), findsOneWidget);
      expect(find.text('Bank transfer'), findsOneWidget);
      expect(find.text('Cash'), findsOneWidget);

      await tester.tap(find.text('Bank transfer'));
      await tester.pump();
      await tester.ensureVisible(find.text('Issue receipt (Bank transfer)'));
      await tester.tap(find.text('Issue receipt (Bank transfer)'));
      await tester.pumpAndSettle();

      // Now Paid · Bank transfer is saved and Mark as Picked up unlocks!
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('Bank transfer'), findsOneWidget);
      await tester.ensureVisible(find.text('Mark as Picked up'));
      expect(find.text('Mark as Picked up'), findsOneWidget);

      await tester.tap(find.text('Mark as Picked up'));
      await tester.pumpAndSettle();
      expect(find.text('Mark as Picked up?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Mark as picked up'));
      await tester.pumpAndSettle();
      expect(find.text('Completed'), findsOneWidget);

      orders.dispose();
      customers.dispose();
      sms.dispose();
    });

    testWidgets(
        'CustomersScreen archives and restores customers instead of deleting',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final customers = CustomersProvider(MockCustomerRepository(initial: [
        const Customer(name: 'Ana Reyes', mobile: '09175556666', stamps: 4),
      ]));
      final orders = OrdersProvider(MockOrderRepository(initial: []));
      orders.startWatching();
      final settings = SettingsProvider(
        MockSettingsRepository(),
        const _FixedWeatherRepo(WeatherInfo(available: false)),
      );
      await settings.startWatching();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: customers),
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: MaterialApp(
            home: const Scaffold(body: CustomersScreen()),
            routes: {
              Routes.customerDetail: (_) => const CustomerDetailScreen(),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Active (1)'), findsOneWidget);
      expect(find.text('Archived (0)'), findsOneWidget);
      expect(find.text('Ana Reyes'), findsOneWidget);

      // Tap customer -> opens CustomerDetailScreen with order history & edit action.
      await tester.tap(find.text('Ana Reyes'));
      await tester.pumpAndSettle();
      expect(find.text('Order history (0)'), findsOneWidget);

      await tester.tap(find.text('Edit customer details'));
      await tester.pumpAndSettle();

      expect(find.text('Delete customer'), findsNothing);
      expect(find.text('Archive customer'), findsOneWidget);

      await tester.tap(find.text('Archive customer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archive'));
      await tester.pumpAndSettle();

      // Return to Customers list
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('Active (0)'), findsOneWidget);
      expect(find.text('Archived (1)'), findsOneWidget);

      await tester.tap(find.text('Archived (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Reyes'), findsOneWidget);

      await tester.tap(find.text('Ana Reyes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit customer details'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore customer'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('Active (1)'), findsOneWidget);
      expect(find.text('Archived (0)'), findsOneWidget);

      settings.dispose();
      orders.dispose();
      customers.dispose();
    });

    testWidgets('BookScreen shows non-clickable Past chips on today after hours',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final bookings = BookingsProvider(MockBookingRepository(initial: []));
      final settings = SettingsProvider(
        MockSettingsRepository(),
        const _FixedWeatherRepo(WeatherInfo(available: false)),
      );
      await settings.startWatching();
      final sms =
          SmsProvider(MockSmsLogRepository(), SimulatedNotificationGateway());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: bookings),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: sms),
          ],
          child: const MaterialApp(home: BookScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final today = dateOnly(DateTime.now());
      final todayLabel = '${today.day}';
      // Select today if tomorrow was auto-selected after 5 PM:
      await tester.tap(find.text(todayLabel).first);
      await tester.pumpAndSettle();

      // If at least one slot on today is past (depends on current time of day), Past chip renders.
      final hasPastSlotToday =
          kTimeSlots.any((s) => BookingsProvider.isSlotPast(today, s));
      if (hasPastSlotToday) {
        expect(find.text('Past'), findsWidgets);
      }

      sms.dispose();
      settings.dispose();
      bookings.dispose();
    });

    testWidgets(
        'BookingScheduleScreen locks Create order as non-clickable when matching orders are Picked up (done)',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final today = dateOnly(DateTime.now());
      final tomorrow = today.add(const Duration(days: 1));
      final bookingRepo = MockBookingRepository(initial: [
        Booking(
          id: 'BK-201',
          docId: 'bk201',
          type: BookingType.dropOff,
          date: tomorrow,
          slot: kTimeSlots[0],
          name: 'Bea Cruz',
          mobile: '09171110001',
          createdAt: today.add(const Duration(hours: 9)),
        ),
        Booking(
          id: 'BK-202',
          docId: 'bk202',
          type: BookingType.pickup,
          date: tomorrow,
          slot: kTimeSlots[1],
          name: 'Leo Santos',
          mobile: '09171110002',
          address: '12 Pine St',
          createdAt: today.add(const Duration(hours: 10)),
        ),
      ]);
      final orderRepo = MockOrderRepository(initial: [
        Order(
          orderNo: '1091',
          customerName: 'Bea Cruz',
          mobile: '09171110001',
          service: ServiceType.washFold,
          weightKg: 3,
          pricePerKg: 40,
          rush: false,
          rushFee: 50,
          paymentStatus: PaymentStatus.paidGcash,
          status: OrderStatus.pickedUp,
          createdAt: today.add(const Duration(hours: 11)),
          pickupDate: tomorrow,
          estimatedReadyDate: tomorrow,
          receiptIssued: true,
        ),
        Order(
          orderNo: '1092',
          customerName: 'Leo Santos',
          mobile: '09171110002',
          service: ServiceType.washDryFold,
          weightKg: 5,
          pricePerKg: 40,
          rush: false,
          rushFee: 50,
          paymentStatus: PaymentStatus.paidCash,
          status: OrderStatus.pickedUp,
          createdAt: today.add(const Duration(hours: 12)),
          pickupDate: tomorrow,
          estimatedReadyDate: tomorrow,
          receiptIssued: true,
        ),
      ]);
      final bookings = BookingsProvider(bookingRepo);
      final orders = OrdersProvider(orderRepo);
      final settings = SettingsProvider(
        MockSettingsRepository(),
        const _FixedWeatherRepo(WeatherInfo(available: false)),
      );
      await settings.startWatching();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: bookings),
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: const MaterialApp(home: BookingScheduleScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('${shortDate(tomorrow)} (2)'));
      await tester.pumpAndSettle();

      expect(find.text('Create order'), findsNothing);
      expect(find.text('Mark dropped off'), findsNothing);
      expect(find.text('Mark picked up'), findsNothing);
      expect(find.text('Done · Order #1091'), findsOneWidget);
      expect(find.text('Done · Order #1092'), findsOneWidget);

      final done1 = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Done · Order #1091'),
      );
      final done2 = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Done · Order #1092'),
      );
      expect(done1.onPressed, isNull);
      expect(done2.onPressed, isNull);

      orders.dispose();
      settings.dispose();
      bookings.dispose();
    });

    test('automatic SMS templates use clean ASCII GSM-7 text for order created, ready, booking, and pickup',
        () async {
      final repo = MockSmsLogRepository();
      final sms = SmsProvider(repo, SimulatedNotificationGateway());
      final order = seedOrders().firstWhere((o) => o.orderNo == '1002');
      final booking = Booking(
        id: 'BK-501',
        type: BookingType.dropOff,
        date: DateTime(2026, 12, 5),
        slot: kTimeSlots[1], // "10 AM–12 PM" contains en-dash
        name: 'Maria Santos',
        mobile: '09171234561',
        createdAt: DateTime(2026, 12, 1),
      );

      final createdLog = await sms.sendOrderCreatedSms(order);
      final bookingLog = await sms.sendBookingReminder(booking);
      final readyLog = await sms.sendReadySms(order);
      final pickupLog = await sms.sendPickedUpSms(order);

      for (final log in [createdLog, bookingLog, readyLog, pickupLog]) {
        expect(log.success, isTrue);
        expect(log.message.contains('₱'), isFalse);
        expect(log.message.contains('–'), isFalse);
        expect(log.message.length, lessThanOrEqualTo(160));
      }
      expect(createdLog.type, NotificationType.orderCreatedSms);
      expect(bookingLog.type, NotificationType.bookingReminder);
      expect(readyLog.type, NotificationType.readySms);
      expect(pickupLog.type, NotificationType.pickedUpSms);

      sms.dispose();
    });
  });
}

class _FlakyGateway implements NotificationGateway {
  _FlakyGateway({this.failFirstSms = false});
  bool failFirstSms;

  @override
  Future<bool> ensureSmsPermission() async => true;

  @override
  Future<NotificationSendResult> sendSms({
    required String mobile,
    required String message,
  }) async {
    if (failFirstSms) {
      failFirstSms = false;
      return const NotificationSendResult(
        success: false,
        provider: 'simulated',
        error: 'Simulated temporary failure.',
      );
    }
    return const NotificationSendResult(success: true, provider: 'simulated');
  }

  @override
  Future<NotificationSendResult> sendEmail({
    required String email,
    required String subject,
    required String body,
    String? senderName,
  }) async =>
      const NotificationSendResult(success: true, provider: 'simulated');
}

class _FakeAuthRepo implements AuthRepository {
  @override
  Future<AppUser?> restore() async => const AppUser(
        uid: 'u1',
        email: 'owner@rinsr.com',
        name: 'Owner',
        role: UserRole.owner,
      );

  @override
  Future<bool> hasAnyUser() async => true;

  @override
  Future<AppUser> createInitialOwner({
    required String name,
    required String email,
    required String password,
    bool allowGoogle = true,
    String shopName = '',
  }) async =>
      (await restore())!;

  @override
  Future<AppUser?> signInWithGoogle() async => restore();

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<AppUser> signIn(String email, String password) async =>
      (await restore())!;

  @override
  Future<void> signOut() async {}
}

class _FixedWeatherRepo implements WeatherRepository {
  const _FixedWeatherRepo(this.info);
  final WeatherInfo info;

  @override
  Future<WeatherInfo> fetch(String shopLocation, {int turnaroundDays = 1}) async =>
      info;
}
