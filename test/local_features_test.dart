import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:rinsr/core/constants/app_constants.dart';
import 'package:rinsr/core/constants/routes.dart';
import 'package:rinsr/core/utils/error_text.dart';
import 'package:rinsr/core/utils/formatters.dart';
import 'package:rinsr/data/auth/google_auth_service.dart';
import 'package:rinsr/data/local/local_auth_repository.dart';
import 'package:rinsr/data/local/local_database.dart';
import 'package:rinsr/data/local/local_repositories.dart';
import 'package:rinsr/data/mock/mock_repositories.dart';
import 'package:rinsr/data/repositories/auth_repository.dart';
import 'package:rinsr/data/repositories/notification_gateway.dart';
import 'package:rinsr/data/repositories/repositories.dart';
import 'package:rinsr/features/auth/login_screen.dart';
import 'package:rinsr/features/auth/session_provider.dart';
import 'package:rinsr/features/customers/customer_detail_screen.dart';
import 'package:rinsr/features/customers/customers_provider.dart';
import 'package:rinsr/features/customers/customers_screen.dart';
import 'package:rinsr/features/feedback/feedback_provider.dart';
import 'package:rinsr/features/notifications/sms_provider.dart';
import 'package:rinsr/features/orders/order_status_screen.dart';
import 'package:rinsr/features/orders/orders_provider.dart';
import 'package:rinsr/features/settings/settings_provider.dart';
import 'package:rinsr/features/users/user_management_screen.dart';
import 'package:rinsr/features/users/users_provider.dart';
import 'package:rinsr/models/customer.dart';
import 'package:rinsr/models/enums.dart';
import 'package:rinsr/models/feedback_entry.dart';
import 'package:rinsr/models/order.dart';
import 'package:rinsr/models/weather_info.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeGoogleGateway implements GoogleSignInGateway {
  GoogleAccountProfile? nextAccount;
  Object? nextError;
  bool signedOutCalled = false;

  @override
  Future<GoogleAccountProfile?> authenticate() async {
    if (nextError != null) throw nextError!;
    return nextAccount;
  }

  @override
  Future<void> signOut() async {
    signedOutCalled = true;
  }
}

class _FixedWeatherRepo implements WeatherRepository {
  const _FixedWeatherRepo();

  @override
  Future<WeatherInfo> fetch(String shopLocation, {int turnaroundDays = 1}) async =>
      const WeatherInfo(available: false);
}

Future<LocalDatabase> _openTempDb(Directory dir, String filename) async {
  return LocalDatabase.open(
    factoryOverride: databaseFactoryFfi,
    pathOverride: p.join(dir.path, filename),
  );
}

void main() {
  sqfliteFfiInit();

  group('Name masking & error formatting', () {
    test('maskCustomerName masks names using asterisks', () {
      expect(maskCustomerName('Maria Santos'), 'M**** S*****');
      expect(maskCustomerName('Ana'), 'A**');
      expect(maskCustomerName('J. Dela Cruz'), 'J** D*** C***');
      expect(maskCustomerName(''), 'C*******');
    });

    test('friendlyError maps domain, auth, and format exceptions clearly', () {
      expect(
        friendlyError(const DomainException('Custom domain message.')),
        'Custom domain message.',
      );
      expect(
        friendlyError(const AuthFailure('Invalid role setup.')),
        'Invalid role setup.',
      );
      expect(
        friendlyError(const SocketException('Connection refused')),
        contains('Network connection error'),
      );
      expect(
        friendlyError(const FormatException('bad number')),
        contains('check the values'),
      );
    });
  });

  group('Local per-device SQLite isolation & cascading CRUD', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('rinsr_local_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('separate device databases stay completely isolated', () async {
      final dbDeviceA = await _openTempDb(tempDir, 'device_a.db');
      final dbDeviceB = await _openTempDb(tempDir, 'device_b.db');
      addTearDown(() async {
        await dbDeviceA.close();
        await dbDeviceB.close();
      });

      final googleA = _FakeGoogleGateway();
      final authA = LocalAuthRepository(dbDeviceA, googleA);
      final authB = LocalAuthRepository(dbDeviceB, _FakeGoogleGateway());

      await authA.createInitialOwner(
        name: 'Owner A',
        email: 'ownera@rinsr.com',
        password: 'password123',
      );
      expect(await authA.hasAnyUser(), isTrue);
      expect(await authB.hasAnyUser(), isFalse);

      final custA = LocalCustomerRepository(dbDeviceA);
      final ordA = LocalOrderRepository(dbDeviceA);
      final custB = LocalCustomerRepository(dbDeviceB);
      final ordB = LocalOrderRepository(dbDeviceB);

      await custA.ensure(
        const Customer(name: 'Maria Santos', mobile: '09171234561'),
      );
      await ordA.create(
        Order(
          orderNo: '',
          customerName: 'Maria Santos',
          mobile: '09171234561',
          service: ServiceType.washFold,
          weightKg: 3.5,
          pricePerKg: 40,
          rush: false,
          rushFee: 50,
          paymentStatus: PaymentStatus.unpaid,
          status: OrderStatus.received,
          createdAt: DateTime.now(),
          pickupDate: DateTime.now().add(const Duration(days: 1)),
          estimatedReadyDate: DateTime.now().add(const Duration(days: 1)),
        ),
        customerStamps: 0,
      );

      expect((await custA.watchAll().first).length, 1);
      expect((await ordA.watchAll().first).length, 1);
      expect((await custB.watchAll().first), isEmpty);
      expect((await ordB.watchAll().first), isEmpty);
    });

    test(
        'updating customer name, mobile, and email cascades across orders, lookup, bookings, and feedback',
        () async {
      final db = await _openTempDb(tempDir, 'cascade.db');
      addTearDown(db.close);

      final custRepo = LocalCustomerRepository(db);
      final orderRepo = LocalOrderRepository(db);
      final bookingRepo = LocalBookingRepository(db);
      final feedbackRepo = LocalFeedbackRepository(db);

      await custRepo.save(const Customer(
        name: 'Maria Santos',
        mobile: '09171234561',
        email: 'old@example.com',
        stamps: 4,
      ));
      await custRepo.save(const Customer(
        name: 'Other Customer',
        mobile: '09179999999',
      ));

      final createdOrder = await orderRepo.create(
        Order(
          orderNo: '',
          customerName: 'Maria Santos',
          mobile: '09171234561',
          email: 'old@example.com',
          service: ServiceType.washDryFold,
          weightKg: 5,
          pricePerKg: 40,
          rush: false,
          rushFee: 50,
          paymentStatus: PaymentStatus.paidGcash,
          status: OrderStatus.pickedUp,
          createdAt: DateTime.now(),
          pickupDate: DateTime.now(),
          estimatedReadyDate: DateTime.now(),
        ),
        customerStamps: 4,
      );

      final booking = await bookingRepo.book(
        type: BookingType.dropOff,
        date: DateTime.now().add(const Duration(days: 1)),
        slot: kTimeSlots[0],
        name: 'Maria Santos',
        mobile: '09171234561',
        address: '',
      );
      await bookingRepo.attachOrder(booking.id, createdOrder.orderNo);

      await feedbackRepo.submit(
        FeedbackEntry(
          orderNo: createdOrder.orderNo,
          customerName: 'Maria Santos',
          rating: 5,
          comment: 'Fresh!',
          createdAt: DateTime.now(),
        ),
        '09171234561',
      );

      // Updating mobile to a conflicting existing mobile must fail cleanly.
      await expectLater(
        custRepo.updateProfile(
          '09171234561',
          const Customer(
            name: 'Maria Santos',
            mobile: '09179999999',
          ),
        ),
        throwsA(isA<DomainException>()),
      );

      // Update name, mobile, AND email cleanly.
      await custRepo.updateProfile(
        '09171234561',
        const Customer(
          name: 'Maria Reyes',
          mobile: '09181112222',
          email: 'maria.reyes@example.com',
          stamps: 4,
        ),
      );

      final customers = await custRepo.watchAll().first;
      expect(customers.any((c) => c.mobile == '09171234561'), isFalse);
      final updatedCustomer =
          customers.firstWhere((c) => c.mobile == '09181112222');
      expect(updatedCustomer.name, 'Maria Reyes');
      expect(updatedCustomer.email, 'maria.reyes@example.com');
      expect(updatedCustomer.stamps, 4);

      final orders = await orderRepo.watchAll().first;
      expect(orders.single.customerName, 'Maria Reyes');
      expect(orders.single.mobile, '09181112222');
      expect(orders.single.email, 'maria.reyes@example.com');

      final lookupOld = await orderRepo.lookup(createdOrder.orderNo, '09171234561');
      final lookupNew = await orderRepo.lookup(createdOrder.orderNo, '09181112222');
      expect(lookupOld, isNull);
      expect(lookupNew?.customerName, 'Maria Reyes');
      expect(lookupNew?.mobile, '09181112222');

      final bookings = await bookingRepo.watchAll().first;
      expect(bookings.single.name, 'Maria Reyes');
      expect(bookings.single.mobile, '09181112222');

      final feedbackList = await feedbackRepo.watchAll().first;
      expect(feedbackList.single.customerName, 'Maria Reyes');
      expect(feedbackList.single.id, '${createdOrder.orderNo}_09181112222');

      // Deleting the order unlinks the booking cleanly.
      await orderRepo.delete(orders.single);
      final bookingsAfterDelete = await bookingRepo.watchAll().first;
      expect(bookingsAfterDelete.single.orderNo, '');
      expect(bookingsAfterDelete.single.status, BookingStatus.scheduled);
    });

    test('local auth supports owner setup, staff CRUD, Google sign-in, and safety guards',
        () async {
      final db = await _openTempDb(tempDir, 'auth.db');
      addTearDown(db.close);

      final google = _FakeGoogleGateway();
      final auth = LocalAuthRepository(db, google);

      // Fresh device has zero users.
      expect(await auth.hasAnyUser(), isFalse);

      // Google Sign-In on a fresh device sets up the Google account as Owner.
      google.nextAccount = const GoogleAccountProfile(
        id: 'g_owner',
        email: 'Owner.Gmail@gmail.com',
        displayName: 'Shop Owner',
      );
      final owner = await auth.signInWithGoogle();
      expect(owner?.role, UserRole.owner);
      expect(owner?.email, 'owner.gmail@gmail.com');

      // Session restores cleanly across restarts.
      await auth.signOut();
      expect(await auth.restore(), isNull);
      google.nextAccount = const GoogleAccountProfile(
        id: 'g_owner',
        email: 'owner.gmail@gmail.com',
        displayName: 'Shop Owner',
      );
      final signedOwner = await auth.signInWithGoogle();
      expect(signedOwner?.uid, owner!.uid);

      // Owner adds a Staff user with email + password and Google disabled.
      final staff = await auth.createUser(
        name: 'Pedro Staff',
        email: 'pedro@rinsr.com',
        role: UserRole.staff,
        password: 'password123',
        allowGoogle: false,
      );
      expect(staff.role, UserRole.staff);

      // Duplicate email fails.
      await expectLater(
        auth.createUser(
          name: 'Dup',
          email: 'PEDRO@rinsr.com',
          role: UserRole.staff,
          password: 'password123',
        ),
        throwsA(isA<AuthFailure>()),
      );

      // Unregistered Google email is blocked once device has an owner.
      google.nextAccount = const GoogleAccountProfile(
        id: 'g_stranger',
        email: 'stranger@gmail.com',
        displayName: 'Stranger',
      );
      await expectLater(auth.signInWithGoogle(), throwsA(isA<AuthFailure>()));

      // Staff with allowGoogle == false is blocked on Google Sign-In until enabled.
      google.nextAccount = const GoogleAccountProfile(
        id: 'g_pedro',
        email: 'pedro@rinsr.com',
        displayName: 'Pedro',
      );
      await expectLater(auth.signInWithGoogle(), throwsA(isA<AuthFailure>()));

      // Staff logs in via password.
      final signedStaff = await auth.signIn('pedro@rinsr.com', 'password123');
      expect(signedStaff.role, UserRole.staff);

      // Safety guards: cannot demote or delete the last active owner, or delete self.
      await expectLater(
        auth.updateUser(
          user: owner.copyWith(role: UserRole.staff),
          actingUid: owner.uid,
        ),
        throwsA(isA<AuthFailure>()),
      );
      await expectLater(
        auth.deleteUser(uid: owner.uid, actingUid: staff.uid),
        throwsA(isA<AuthFailure>()),
      );
      await expectLater(
        auth.deleteUser(uid: staff.uid, actingUid: staff.uid),
        throwsA(isA<AuthFailure>()),
      );

      // Enable Google Sign-In for staff, then allow login with Google.
      await auth.updateUser(
        user: staff.copyWith(allowGoogle: true),
        actingUid: owner.uid,
      );
      google.nextAccount = const GoogleAccountProfile(
        id: 'g_pedro',
        email: 'pedro@rinsr.com',
        displayName: 'Pedro',
      );
      final googleStaff = await auth.signInWithGoogle();
      expect(googleStaff?.uid, staff.uid);

      // Disable staff -> blocked from signing in.
      await auth.updateUser(
        user: staff.copyWith(allowGoogle: true, active: false),
        actingUid: owner.uid,
      );
      await expectLater(
        auth.signIn('pedro@rinsr.com', 'password123'),
        throwsA(isA<AuthFailure>()),
      );
    });
  });

  group('UI flows for Customer Order History, Masked Reviews, User Management & Order Edit',
      () {
    testWidgets('LoginScreen displays masked customer reviews with asterisks',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final session = SessionProvider(MockAuthRepository());
      await session.restore();
      final feedback = FeedbackProvider(MockFeedbackRepository(initial: [
        FeedbackEntry(
          id: '1001_09171234561',
          orderNo: '1001',
          customerName: 'Maria Santos',
          rating: 5,
          comment: 'Sparkling clean!',
          createdAt: DateTime.now(),
        ),
      ]));

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider.value(value: feedback),
          ],
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Owner'), findsOneWidget);
      expect(find.text('Customer'), findsOneWidget);

      // Switch to Customer tab to access customer actions & masked reviews without scrolling.
      await tester.tap(find.text('Customer'));
      await tester.pumpAndSettle();

      expect(find.text('Check my order'), findsOneWidget);
      expect(find.text('Book a drop-off or pickup'), findsOneWidget);
      expect(find.text('Customer reviews'), findsOneWidget);
      expect(find.text('M**** S*****'), findsOneWidget);
      expect(find.text('Maria Santos'), findsNothing);
      expect(find.text('Sparkling clean!'), findsOneWidget);

      session.dispose();
    });

    testWidgets(
        'CustomerDetailScreen shows order history and cascades profile edits to orders',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final orderRepo = MockOrderRepository(initial: [
        Order(
          orderNo: '1001',
          customerName: 'Maria Santos',
          mobile: '09171234561',
          service: ServiceType.washFold,
          weightKg: 4,
          pricePerKg: 40,
          rush: false,
          rushFee: 50,
          paymentStatus: PaymentStatus.paidCash,
          status: OrderStatus.pickedUp,
          createdAt: DateTime.now().subtract(const Duration(days: 1)),
          pickupDate: DateTime.now(),
          estimatedReadyDate: DateTime.now(),
        ),
      ]);
      final customerRepo = MockCustomerRepository(
        initial: [
          const Customer(
            name: 'Maria Santos',
            mobile: '09171234561',
            stamps: 4,
          ),
        ],
        ordersRepo: orderRepo,
      );
      final orders = OrdersProvider(orderRepo)..startWatching();
      final customers = CustomersProvider(customerRepo)..startWatching();
      final settings = SettingsProvider(
        MockSettingsRepository(),
        const _FixedWeatherRepo(),
      );
      await settings.startWatching();
      final sms =
          SmsProvider(MockSmsLogRepository(), SimulatedNotificationGateway());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: orders),
            ChangeNotifierProvider.value(value: customers),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: sms),
          ],
          child: MaterialApp(
            home: const Scaffold(body: CustomersScreen()),
            routes: {
              Routes.customerDetail: (_) => const CustomerDetailScreen(),
              Routes.orderStatus: (_) => const OrderStatusScreen(),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Maria Santos'));
      await tester.pumpAndSettle();

      expect(find.text('Order history (1)'), findsOneWidget);
      expect(find.textContaining('#1001'), findsOneWidget);

      // Edit customer name -> verify both Customer header and Orders list update.
      await tester.tap(find.text('Edit customer details'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Maria Reyes');
      await tester.ensureVisible(find.text('Save customer'));
      await tester.tap(find.text('Save customer'));
      await tester.pumpAndSettle();

      expect(find.text('Maria Reyes'), findsWidgets);
      expect(orders.orders.single.customerName, 'Maria Reyes');

      sms.dispose();
      settings.dispose();
      orders.dispose();
      customers.dispose();
    });

    testWidgets('UserManagementScreen creates staff accounts cleanly',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final authRepo = MockAuthRepository();
      final session = SessionProvider(authRepo);
      await session.signIn('owner@rinsr.com', 'owner123');
      final users = UsersProvider(authRepo)..startWatching();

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

      expect(find.textContaining('Shop Owner'), findsOneWidget);
      expect(find.text('Front Desk Staff'), findsOneWidget);

      await tester.tap(find.text('Add staff'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'Carlo Staff');
      await tester.enterText(
          find.byType(TextField).at(1), 'carlo@rinsr.com');
      await tester.enterText(find.byType(TextField).at(2), 'secret123');
      await tester.enterText(find.byType(TextField).at(3), 'secret123');

      await tester.ensureVisible(find.text('Create account'));
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(find.text('Carlo Staff'), findsOneWidget);
      expect(find.text('carlo@rinsr.com'), findsOneWidget);

      users.dispose();
      session.dispose();
    });

    testWidgets('OrderStatusScreen edits active order details and updates total',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final orderRepo = MockOrderRepository(initial: [
        Order(
          orderNo: '1050',
          customerName: 'Juan Cruz',
          mobile: '09170001111',
          service: ServiceType.washFold,
          weightKg: 3,
          pricePerKg: 40,
          rush: false,
          rushFee: 50,
          paymentStatus: PaymentStatus.unpaid,
          status: OrderStatus.washing,
          createdAt: DateTime.now(),
          pickupDate: DateTime.now().add(const Duration(days: 1)),
          estimatedReadyDate: DateTime.now().add(const Duration(days: 1)),
        ),
      ]);
      final orders = OrdersProvider(orderRepo)..startWatching();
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
            onGenerateRoute: (_) => MaterialPageRoute(
              settings: const RouteSettings(arguments: '1050'),
              builder: (_) => const OrderStatusScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('₱120'), findsOneWidget);

      await tester.tap(find.byTooltip('Edit order'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '5');
      await tester.ensureVisible(find.textContaining('Rush service'));
      await tester.tap(find.textContaining('Rush service'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Save order'));
      await tester.tap(find.text('Save order'));
      await tester.pumpAndSettle();

      expect(find.text('₱250'), findsOneWidget);
      expect(orders.orders.single.weightKg, 5);
      expect(orders.orders.single.rush, isTrue);

      sms.dispose();
      customers.dispose();
      orders.dispose();
    });
  });
}
