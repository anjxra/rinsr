import 'dart:async';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../models/shop_settings.dart';

/// Per-device local SQLite database (`rinsr_local.db`).
/// Each installed APK owns its own isolated database file on that device.
class LocalDatabase {
  LocalDatabase._(this.db);

  final Database db;

  final _usersTick = StreamController<void>.broadcast();
  final _customersTick = StreamController<void>.broadcast();
  final _ordersTick = StreamController<void>.broadcast();
  final _bookingsTick = StreamController<void>.broadcast();
  final _feedbackTick = StreamController<void>.broadcast();
  final _settingsTick = StreamController<void>.broadcast();
  final _smsTick = StreamController<void>.broadcast();

  Stream<void> get usersTick => _usersTick.stream;
  Stream<void> get customersTick => _customersTick.stream;
  Stream<void> get ordersTick => _ordersTick.stream;
  Stream<void> get bookingsTick => _bookingsTick.stream;
  Stream<void> get feedbackTick => _feedbackTick.stream;
  Stream<void> get settingsTick => _settingsTick.stream;
  Stream<void> get smsTick => _smsTick.stream;

  void notifyUsers() {
    if (!_usersTick.isClosed) _usersTick.add(null);
  }

  void notifyCustomers() {
    if (!_customersTick.isClosed) _customersTick.add(null);
  }

  void notifyOrders() {
    if (!_ordersTick.isClosed) _ordersTick.add(null);
  }

  void notifyBookings() {
    if (!_bookingsTick.isClosed) _bookingsTick.add(null);
  }

  void notifyFeedback() {
    if (!_feedbackTick.isClosed) _feedbackTick.add(null);
  }

  void notifySettings() {
    if (!_settingsTick.isClosed) _settingsTick.add(null);
  }

  void notifySms() {
    if (!_smsTick.isClosed) _smsTick.add(null);
  }

  Stream<T> watchQuery<T>(
    Stream<void> tick,
    Future<T> Function() loader,
  ) async* {
    if (!db.isOpen) return;
    yield await loader();
    await for (final _ in tick) {
      if (!db.isOpen) break;
      yield await loader();
    }
  }

  static Future<LocalDatabase> open({
    DatabaseFactory? factoryOverride,
    String? pathOverride,
  }) async {
    final factory = factoryOverride ?? databaseFactory;
    final dbPath =
        pathOverride ?? p.join(await getDatabasesPath(), 'rinsr_local.db');
    final db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE users (
              uid TEXT PRIMARY KEY,
              email TEXT NOT NULL UNIQUE,
              name TEXT NOT NULL,
              role TEXT NOT NULL,
              password_hash TEXT NOT NULL DEFAULT '',
              password_salt TEXT NOT NULL DEFAULT '',
              allow_google INTEGER NOT NULL DEFAULT 0,
              active INTEGER NOT NULL DEFAULT 1,
              created_at INTEGER NOT NULL
            )
          ''');
          await db.execute('CREATE INDEX idx_users_email ON users(email)');

          await db.execute('''
            CREATE TABLE app_state (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');

          await db.execute('''
            CREATE TABLE customers (
              mobile TEXT PRIMARY KEY,
              name TEXT NOT NULL,
              email TEXT NOT NULL DEFAULT '',
              stamps INTEGER NOT NULL DEFAULT 0,
              archived INTEGER NOT NULL DEFAULT 0,
              archived_at INTEGER
            )
          ''');

          await db.execute('''
            CREATE TABLE orders (
              order_no TEXT PRIMARY KEY,
              customer_name TEXT NOT NULL,
              mobile TEXT NOT NULL,
              email TEXT NOT NULL DEFAULT '',
              service TEXT NOT NULL,
              weight_kg REAL NOT NULL,
              price_per_kg REAL NOT NULL,
              rush INTEGER NOT NULL DEFAULT 0,
              rush_fee REAL NOT NULL DEFAULT 0,
              payment_status TEXT NOT NULL,
              status TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              pickup_date INTEGER NOT NULL,
              estimated_ready_date INTEGER NOT NULL,
              ready_at INTEGER,
              receipt_issued INTEGER NOT NULL DEFAULT 0,
              receipt_issued_at INTEGER
            )
          ''');
          await db.execute('CREATE INDEX idx_orders_mobile ON orders(mobile)');
          await db.execute(
              'CREATE INDEX idx_orders_created_at ON orders(created_at DESC)');

          await db.execute('''
            CREATE TABLE order_lookup (
              lookup_id TEXT PRIMARY KEY,
              order_no TEXT NOT NULL,
              customer_name TEXT NOT NULL,
              mobile TEXT NOT NULL,
              service TEXT NOT NULL,
              weight_kg REAL NOT NULL,
              status TEXT NOT NULL,
              estimated_ready_date INTEGER NOT NULL,
              stamps INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute(
              'CREATE INDEX idx_order_lookup_mobile ON order_lookup(mobile)');

          await db.execute('''
            CREATE TABLE bookings (
              id TEXT PRIMARY KEY,
              slot_key TEXT NOT NULL,
              type TEXT NOT NULL,
              date INTEGER NOT NULL,
              slot TEXT NOT NULL,
              name TEXT NOT NULL,
              mobile TEXT NOT NULL,
              address TEXT NOT NULL DEFAULT '',
              status TEXT NOT NULL,
              order_no TEXT NOT NULL DEFAULT '',
              created_at INTEGER NOT NULL
            )
          ''');
          await db
              .execute('CREATE INDEX idx_bookings_mobile ON bookings(mobile)');
          await db.execute(
              'CREATE INDEX idx_bookings_slot_key ON bookings(slot_key)');

          await db.execute('''
            CREATE TABLE slot_counts (
              slot_key TEXT PRIMARY KEY,
              count INTEGER NOT NULL
            )
          ''');

          await db.execute('''
            CREATE TABLE feedback (
              id TEXT PRIMARY KEY,
              order_no TEXT NOT NULL,
              customer_name TEXT NOT NULL,
              mobile TEXT NOT NULL DEFAULT '',
              rating INTEGER NOT NULL,
              comment TEXT NOT NULL DEFAULT '',
              created_at INTEGER NOT NULL
            )
          ''');
          await db.execute(
              'CREATE INDEX idx_feedback_created_at ON feedback(created_at DESC)');

          await db.execute('''
            CREATE TABLE settings (
              id TEXT PRIMARY KEY,
              price_per_kg REAL NOT NULL,
              rush_fee REAL NOT NULL,
              bookings_per_slot INTEGER NOT NULL,
              stamps_for_discount INTEGER NOT NULL,
              shop_location TEXT NOT NULL,
              normal_turnaround_days INTEGER NOT NULL
            )
          ''');

          await db.execute('''
            CREATE TABLE sms_logs (
              id TEXT PRIMARY KEY,
              order_no TEXT NOT NULL DEFAULT '',
              booking_id TEXT NOT NULL DEFAULT '',
              mobile TEXT NOT NULL DEFAULT '',
              email TEXT NOT NULL DEFAULT '',
              type TEXT NOT NULL,
              message TEXT NOT NULL,
              success INTEGER NOT NULL,
              provider TEXT NOT NULL,
              error TEXT NOT NULL DEFAULT '',
              created_at INTEGER NOT NULL
            )
          ''');
          await db.execute(
              'CREATE INDEX idx_sms_created_at ON sms_logs(created_at DESC)');

          await db.execute('''
            CREATE TABLE counters (
              name TEXT PRIMARY KEY,
              next_val INTEGER NOT NULL
            )
          ''');

          await db.insert(
            'settings',
            {
              'id': 'shop',
              'price_per_kg': ShopSettings.defaults.pricePerKg,
              'rush_fee': ShopSettings.defaults.rushFee,
              'bookings_per_slot': ShopSettings.defaults.bookingsPerSlot,
              'stamps_for_discount': ShopSettings.defaults.stampsForDiscount,
              'shop_location': ShopSettings.defaults.shopLocation,
              'normal_turnaround_days':
                  ShopSettings.defaults.normalTurnaroundDays,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          await db.insert(
            'counters',
            {'name': 'orders', 'next_val': 1001},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        },
      ),
    );
    return LocalDatabase._(db);
  }

  Future<void> close() async {
    await _usersTick.close();
    await _customersTick.close();
    await _ordersTick.close();
    await _bookingsTick.close();
    await _feedbackTick.close();
    await _settingsTick.close();
    await _smsTick.close();
    if (db.isOpen) {
      await db.close();
    }
  }
}
