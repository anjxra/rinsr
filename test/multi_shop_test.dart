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
import 'package:rinsr/data/local/local_database.dart';
import 'package:rinsr/data/mock/mock_repositories.dart';
import 'package:rinsr/data/repositories/repositories.dart';
import 'package:rinsr/data/shop/shop_scope.dart';
import 'package:rinsr/data/weather/open_meteo_weather_repository.dart';
import 'package:rinsr/data/weather/openweather_weather_repository.dart';
import 'package:rinsr/features/auth/login_screen.dart';
import 'package:rinsr/features/auth/session_provider.dart';
import 'package:rinsr/features/customer_portal/check_my_order_screen.dart';
import 'package:rinsr/features/dashboard/dashboard_screen.dart';
import 'package:rinsr/features/feedback/feedback_provider.dart';
import 'package:rinsr/features/notifications/sms_provider.dart';
import 'package:rinsr/features/orders/orders_provider.dart';
import 'package:rinsr/features/customers/customers_provider.dart';
import 'package:rinsr/features/settings/settings_provider.dart';
import 'package:rinsr/features/settings/settings_screen.dart';
import 'package:rinsr/features/shop/shop_provider.dart';
import 'package:rinsr/features/users/user_management_screen.dart';
import 'package:rinsr/features/users/users_provider.dart';
import 'package:rinsr/data/repositories/notification_gateway.dart';
import 'package:rinsr/models/app_user.dart';
import 'package:rinsr/models/enums.dart';
import 'package:rinsr/models/feedback_entry.dart';
import 'package:rinsr/models/shop_profile.dart';
import 'package:rinsr/models/weather_info.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _CloudLikeUserRepo extends MockAuthRepository {
  _CloudLikeUserRepo({super.initialUsers});

  @override
  bool get supportsDirectPasswordChange => false;

  @override
  bool get supportsEmailEdit => false;
}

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

  group('Option 3 UI flows (Shop Code, Signup, Cloud User Management, Settings)', () {
    testWidgets(
        'LoginScreen supports owner signup toggle, Shop Code switching, and masked reviews',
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
        ShopProfile(
          shopId: 'shop_2',
          shopCode: 'B9N3Q4',
          shopName: 'Bubble Hub Laundry',
        ),
      ]);
      final shop = ShopProvider(scope, shopRepo);
      final session = SessionProvider(MockAuthRepository());
      await session.restore();
      final feedback = FeedbackProvider(MockFeedbackRepository(initial: [
        FeedbackEntry(
          id: '1001_09171234561',
          orderNo: '1001',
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

      // Connected shop card and masked review appear cleanly.
      expect(find.text('Fresh Spin Laundry'), findsOneWidget);
      expect(find.text('Shop Code: K7M4P2'), findsOneWidget);
      expect(find.text('M**** S*****'), findsOneWidget);

      // Toggle into Owner Signup mode anytime.
      await tester.ensureVisible(
          find.text('New shop owner? Create owner account'));
      await tester.tap(find.text('New shop owner? Create owner account'));
      await tester.pumpAndSettle();
      expect(find.text('Owner name'), findsOneWidget);
      expect(find.text('Laundry shop name (optional)'), findsOneWidget);

      // Switch back to Sign in and test changing Shop Code via dialog.
      await tester.ensureVisible(find.text('Back to Sign in'));
      await tester.tap(find.text('Back to Sign in'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Change'));
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, 'B9N3Q4');
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();

      expect(shop.activeShopCode, 'B9N3Q4');
      expect(find.text('Bubble Hub Laundry'), findsOneWidget);

      shop.dispose();
      session.dispose();
    });

    testWidgets(
        'DashboardScreen and SettingsScreen display Shop Code and save Shop Name',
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
      expect(find.text('K7M4P2'), findsOneWidget);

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
        'CheckMyOrderScreen prompts for Shop Code when disconnected',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final scope = ShopScope(store: InMemoryShopPrefsStore());
      final shop = ShopProvider(scope, MockShopRepository());
      final orders = OrdersProvider(MockOrderRepository());
      final settings = SettingsProvider(
        MockSettingsRepository(),
        const _OfflineWeatherRepo(),
      );
      await settings.startWatching();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: shop),
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: const MaterialApp(home: CheckMyOrderScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Connect with a Shop Code'), findsOneWidget);
      expect(find.text('Enter Shop Code'), findsOneWidget);

      shop.dispose();
      orders.dispose();
      settings.dispose();
    });

    testWidgets(
        'UserManagementScreen shows Pending Google badge and password reset button in cloud mode',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final repo = _CloudLikeUserRepo(
        initialUsers: const [
          AppUser(
            uid: 'owner_1',
            email: 'owner@rinsr.com',
            name: 'Shop Owner',
            role: UserRole.owner,
            allowGoogle: true,
            active: true,
            hasPassword: true,
          ),
          AppUser(
            uid: 'staff_1',
            email: 'staff@rinsr.com',
            name: 'Marco Staff',
            role: UserRole.staff,
            allowGoogle: false,
            active: true,
            hasPassword: true,
          ),
          AppUser(
            uid: 'invite_google',
            email: 'lisa@gmail.com',
            name: 'Lisa Google',
            role: UserRole.staff,
            allowGoogle: true,
            active: true,
            hasPassword: false,
            pendingInvite: true,
          ),
        ],
      );
      final session = SessionProvider(repo);
      await session.signIn('owner@rinsr.com', 'owner123');
      final users = UsersProvider(repo)..startWatching();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider.value(value: users),
          ],
          child: const MaterialApp(home: UserManagementScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pending Google sign-in'), findsOneWidget);

      // Tap password staff -> shows Send password reset email instead of direct password overwrite.
      await tester.tap(find.text('Marco Staff'));
      await tester.pumpAndSettle();

      expect(find.text('Email address (read-only)'), findsOneWidget);
      expect(find.text('Send password reset email'), findsOneWidget);

      users.dispose();
      session.dispose();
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
        subject: 'Rinsr Receipt - Order #1001',
        body: 'Total: PHP 210',
      );
      expect(res.success, isTrue);
      expect(res.provider, 'brevo');
      expect(capturedKey, 'xkeysib-test-123');
      expect((capturedBody?['sender'] as Map)['email'], 'owner@rinsr.com');
      expect(((capturedBody?['to'] as List).first as Map)['email'],
          'customer@gmail.com');
      expect(capturedBody?['htmlContent'], contains('PHP 210'));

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
