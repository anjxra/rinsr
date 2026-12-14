import 'dart:math';

import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/formatters.dart';
import '../../models/booking.dart';
import '../../models/customer.dart';
import '../../models/enums.dart';
import '../../models/feedback_entry.dart';
import '../../models/order.dart';
import '../../models/order_lookup.dart';
import '../../models/shop_settings.dart';
import '../../models/sms_log.dart';
import '../firebase/firestore_helpers.dart';
import '../repositories/repositories.dart';
import 'local_database.dart';

String _cleanMobile(String mobile) => mobile.replaceAll(RegExp(r'\s'), '');

int _ms(DateTime d) => d.millisecondsSinceEpoch;
int? _msOrNull(DateTime? d) => d?.millisecondsSinceEpoch;
DateTime _dt(Object? v) => DateTime.fromMillisecondsSinceEpoch(
      (v as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    );
DateTime? _dtOrNull(Object? v) =>
    v == null ? null : DateTime.fromMillisecondsSinceEpoch((v as num).toInt());

class LocalOrderRepository implements OrderRepository {
  LocalOrderRepository(this._localDb);

  final LocalDatabase _localDb;

  Database get _db => _localDb.db;

  @override
  Stream<List<Order>> watchAll() =>
      _localDb.watchQuery(_localDb.ordersTick, _loadAll);

  Future<List<Order>> _loadAll() async {
    final rows = await _db.query('orders', orderBy: 'created_at DESC');
    return rows.map(_fromRow).toList();
  }

  @override
  Future<Order> create(Order template, {required int customerStamps}) async {
    final created = await _db.transaction((tx) async {
      final counterRows = await tx.query(
        'counters',
        where: 'name = ?',
        whereArgs: ['orders'],
        limit: 1,
      );
      final next = counterRows.isEmpty
          ? 1001
          : ((counterRows.first['next_val'] as num?)?.toInt() ?? 1001);
      final order = template.copyWith(
        orderNo: next.toString().padLeft(4, '0'),
        mobile: _cleanMobile(template.mobile),
        customerName: template.customerName.trim(),
        email: template.email.trim(),
      );

      await tx.insert(
        'counters',
        {'name': 'orders', 'next_val': next + 1},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await tx.insert('orders', _toRow(order));
      await tx.insert(
        'order_lookup',
        _lookupRow(order, stamps: customerStamps),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return order;
    });

    _localDb.notifyOrders();
    return created;
  }

  @override
  Future<void> update(Order order) async {
    final normalized = order.copyWith(
      customerName: order.customerName.trim(),
      mobile: _cleanMobile(order.mobile),
      email: order.email.trim(),
    );
    await _db.transaction((tx) async {
      final existing = await tx.query(
        'orders',
        where: 'order_no = ?',
        whereArgs: [normalized.orderNo],
        limit: 1,
      );
      if (existing.isEmpty) {
        throw const DomainException('That order no longer exists.');
      }
      final existingCustomer = await tx.query(
        'customers',
        columns: ['stamps'],
        where: 'mobile = ?',
        whereArgs: [normalized.mobile],
        limit: 1,
      );
      final stamps = existingCustomer.isEmpty
          ? 0
          : ((existingCustomer.first['stamps'] as num?)?.toInt() ?? 0);

      await tx.update(
        'orders',
        _toRow(normalized),
        where: 'order_no = ?',
        whereArgs: [normalized.orderNo],
      );
      await tx.delete(
        'order_lookup',
        where: 'order_no = ?',
        whereArgs: [normalized.orderNo],
      );
      await tx.insert(
        'order_lookup',
        _lookupRow(normalized, stamps: stamps),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    _localDb.notifyOrders();
  }

  @override
  Future<void> delete(Order order) async {
    await _db.transaction((tx) async {
      await tx.delete(
        'orders',
        where: 'order_no = ?',
        whereArgs: [order.orderNo],
      );
      await tx.delete(
        'order_lookup',
        where: 'order_no = ?',
        whereArgs: [order.orderNo],
      );
      await tx.update(
        'bookings',
        {'order_no': '', 'status': BookingStatus.scheduled.name},
        where: 'order_no = ?',
        whereArgs: [order.orderNo],
      );
    });
    _localDb.notifyOrders();
    _localDb.notifyBookings();
  }

  @override
  Future<OrderLookup?> lookup(String orderNo, String mobile) async {
    final id = OrderLookup.key(orderNo, mobile);
    if (id.startsWith('_') || id.endsWith('_')) return null;
    final rows = await _db.query(
      'order_lookup',
      where: 'lookup_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return OrderLookup(
      orderNo: (r['order_no'] as String?) ?? '',
      customerName: (r['customer_name'] as String?) ?? '',
      mobile: (r['mobile'] as String?) ?? '',
      service:
          enumByName(ServiceType.values, r['service'], ServiceType.washFold),
      weightKg: (r['weight_kg'] as num?)?.toDouble() ?? 0,
      status: enumByName(OrderStatus.values, r['status'], OrderStatus.received),
      estimatedReadyDate: _dt(r['estimated_ready_date']),
      stamps: (r['stamps'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<void> syncStamps(String mobile, int stamps) async {
    await _db.update(
      'order_lookup',
      {'stamps': stamps},
      where: 'mobile = ?',
      whereArgs: [_cleanMobile(mobile)],
    );
  }

  Map<String, Object?> _toRow(Order o) => {
        'order_no': o.orderNo,
        'customer_name': o.customerName,
        'mobile': _cleanMobile(o.mobile),
        'email': o.email,
        'service': o.service.name,
        'weight_kg': o.weightKg,
        'price_per_kg': o.pricePerKg,
        'rush': o.rush ? 1 : 0,
        'rush_fee': o.rushFee,
        'payment_status': o.paymentStatus.name,
        'status': o.status.name,
        'created_at': _ms(o.createdAt),
        'pickup_date': _ms(o.pickupDate),
        'estimated_ready_date': _ms(o.estimatedReadyDate),
        'ready_at': _msOrNull(o.readyAt),
        'receipt_issued': o.receiptIssued ? 1 : 0,
        'receipt_issued_at': _msOrNull(o.receiptIssuedAt),
      };

  Map<String, Object?> _lookupRow(Order o, {required int stamps}) => {
        'lookup_id': OrderLookup.key(o.orderNo, o.mobile),
        'order_no': o.orderNo,
        'customer_name': o.customerName,
        'mobile': _cleanMobile(o.mobile),
        'service': o.service.name,
        'weight_kg': o.weightKg,
        'status': o.status.name,
        'estimated_ready_date': _ms(o.estimatedReadyDate),
        'stamps': stamps,
      };

  Order _fromRow(Map<String, Object?> r) => Order(
        orderNo: (r['order_no'] as String?) ?? '',
        customerName: (r['customer_name'] as String?) ?? '',
        mobile: (r['mobile'] as String?) ?? '',
        email: (r['email'] as String?) ?? '',
        service:
            enumByName(ServiceType.values, r['service'], ServiceType.washFold),
        weightKg: (r['weight_kg'] as num?)?.toDouble() ?? 0,
        pricePerKg: (r['price_per_kg'] as num?)?.toDouble() ?? 0,
        rush: (r['rush'] as num?)?.toInt() == 1,
        rushFee: (r['rush_fee'] as num?)?.toDouble() ?? 0,
        paymentStatus: enumByName(
            PaymentStatus.values, r['payment_status'], PaymentStatus.unpaid),
        status: enumByName(OrderStatus.values, r['status'], OrderStatus.received),
        createdAt: _dt(r['created_at']),
        pickupDate: _dt(r['pickup_date']),
        estimatedReadyDate: _dt(r['estimated_ready_date']),
        readyAt: _dtOrNull(r['ready_at']),
        receiptIssued: (r['receipt_issued'] as num?)?.toInt() == 1,
        receiptIssuedAt: _dtOrNull(r['receipt_issued_at']),
      );
}

class LocalCustomerRepository implements CustomerRepository {
  LocalCustomerRepository(this._localDb);

  final LocalDatabase _localDb;

  Database get _db => _localDb.db;

  @override
  Stream<List<Customer>> watchAll() =>
      _localDb.watchQuery(_localDb.customersTick, _loadAll);

  Future<List<Customer>> _loadAll() async {
    final rows = await _db.query(
      'customers',
      orderBy: 'LOWER(name) ASC',
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<bool> exists(String mobile) async {
    final rows = await _db.query(
      'customers',
      columns: ['mobile'],
      where: 'mobile = ?',
      whereArgs: [_cleanMobile(mobile)],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  @override
  Future<int> ensure(Customer customer) async {
    final clean = _cleanMobile(customer.mobile);
    final stamps = await _db.transaction((tx) async {
      final rows = await tx.query(
        'customers',
        where: 'mobile = ?',
        whereArgs: [clean],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final existing = _fromRow(rows.first);
        final nextEmail = existing.email.isEmpty && customer.email.trim().isNotEmpty
            ? customer.email.trim()
            : existing.email;
        final nextName = existing.name.isEmpty && customer.name.trim().isNotEmpty
            ? customer.name.trim()
            : existing.name;
        if (existing.archived ||
            nextEmail != existing.email ||
            nextName != existing.name) {
          await tx.update(
            'customers',
            {
              'name': nextName,
              'email': nextEmail,
              'archived': 0,
              'archived_at': null,
            },
            where: 'mobile = ?',
            whereArgs: [clean],
          );
        }
        return existing.stamps;
      }
      await tx.insert('customers', {
        'mobile': clean,
        'name': customer.name.trim(),
        'email': customer.email.trim(),
        'stamps': customer.stamps,
        'archived': 0,
        'archived_at': null,
      });
      return customer.stamps;
    });
    _localDb.notifyCustomers();
    return stamps;
  }

  @override
  Future<void> save(Customer customer) async {
    final clean = _cleanMobile(customer.mobile);
    await _db.insert(
      'customers',
      {
        'mobile': clean,
        'name': customer.name.trim(),
        'email': customer.email.trim(),
        'stamps': customer.stamps,
        'archived': customer.archived ? 1 : 0,
        'archived_at': _msOrNull(customer.archivedAt),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _localDb.notifyCustomers();
  }

  @override
  Future<void> updateProfile(String previousMobile, Customer updated) async {
    final oldMobile = _cleanMobile(previousMobile);
    final newMobile = _cleanMobile(updated.mobile);
    final newName = updated.name.trim();
    final newEmail = updated.email.trim();
    if (newName.isEmpty) {
      throw const DomainException('Please enter the customer’s name.');
    }
    if (newMobile.isEmpty) {
      throw const DomainException('Enter a valid 11-digit mobile number.');
    }

    await _db.transaction((tx) async {
      final currentRows = await tx.query(
        'customers',
        where: 'mobile = ?',
        whereArgs: [oldMobile],
        limit: 1,
      );
      if (currentRows.isEmpty) {
        throw const DomainException('That customer record no longer exists.');
      }
      final current = _fromRow(currentRows.first);

      if (oldMobile != newMobile) {
        final conflict = await tx.query(
          'customers',
          columns: ['mobile'],
          where: 'mobile = ?',
          whereArgs: [newMobile],
          limit: 1,
        );
        if (conflict.isNotEmpty) {
          throw const DomainException(
            'Another customer already uses this mobile number.',
          );
        }
        await tx.delete('customers', where: 'mobile = ?', whereArgs: [oldMobile]);
        await tx.insert('customers', {
          'mobile': newMobile,
          'name': newName,
          'email': newEmail,
          'stamps': current.stamps,
          'archived': current.archived ? 1 : 0,
          'archived_at': _msOrNull(current.archivedAt),
        });
      } else {
        await tx.update(
          'customers',
          {'name': newName, 'email': newEmail},
          where: 'mobile = ?',
          whereArgs: [oldMobile],
        );
      }

      // Cascade customer profile changes to every linked record on this device.
      await tx.update(
        'orders',
        {
          'customer_name': newName,
          'mobile': newMobile,
          'email': newEmail,
        },
        where: 'mobile = ?',
        whereArgs: [oldMobile],
      );

      final lookupRows = await tx.query(
        'order_lookup',
        where: 'mobile = ?',
        whereArgs: [oldMobile],
      );
      for (final row in lookupRows) {
        final oldId = row['lookup_id'] as String;
        final orderNo = row['order_no'] as String;
        final newId = OrderLookup.key(orderNo, newMobile);
        if (oldId != newId) {
          await tx.delete(
            'order_lookup',
            where: 'lookup_id = ?',
            whereArgs: [oldId],
          );
          await tx.insert(
            'order_lookup',
            {
              ...row,
              'lookup_id': newId,
              'customer_name': newName,
              'mobile': newMobile,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        } else {
          await tx.update(
            'order_lookup',
            {'customer_name': newName, 'mobile': newMobile},
            where: 'lookup_id = ?',
            whereArgs: [oldId],
          );
        }
      }

      await tx.update(
        'bookings',
        {'name': newName, 'mobile': newMobile},
        where: 'mobile = ?',
        whereArgs: [oldMobile],
      );

      final fbRows = await tx.query(
        'feedback',
        where: 'mobile = ? OR id LIKE ?',
        whereArgs: [oldMobile, '%_$oldMobile'],
      );
      for (final fb in fbRows) {
        final oldId = fb['id'] as String;
        final orderNo = fb['order_no'] as String;
        final newId = OrderLookup.key(orderNo, newMobile);
        if (oldId != newId) {
          await tx.delete('feedback', where: 'id = ?', whereArgs: [oldId]);
          await tx.insert(
            'feedback',
            {
              ...fb,
              'id': newId,
              'customer_name': newName,
              'mobile': newMobile,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        } else {
          await tx.update(
            'feedback',
            {'customer_name': newName, 'mobile': newMobile},
            where: 'id = ?',
            whereArgs: [oldId],
          );
        }
      }
    });

    _localDb.notifyCustomers();
    _localDb.notifyOrders();
    _localDb.notifyBookings();
    _localDb.notifyFeedback();
  }

  @override
  Future<void> setArchived(String mobile, {required bool archived}) async {
    final clean = _cleanMobile(mobile);
    await _db.update(
      'customers',
      {
        'archived': archived ? 1 : 0,
        'archived_at': archived ? _ms(DateTime.now()) : null,
      },
      where: 'mobile = ?',
      whereArgs: [clean],
    );
    _localDb.notifyCustomers();
  }

  @override
  Future<int> addStamp(String mobile) async {
    final clean = _cleanMobile(mobile);
    final nextStamps = await _db.transaction((tx) async {
      final rows = await tx.query(
        'customers',
        columns: ['stamps'],
        where: 'mobile = ?',
        whereArgs: [clean],
        limit: 1,
      );
      final current =
          rows.isEmpty ? 0 : ((rows.first['stamps'] as num?)?.toInt() ?? 0);
      final next = current + 1;
      if (rows.isEmpty) {
        await tx.insert('customers', {
          'mobile': clean,
          'name': 'Customer',
          'email': '',
          'stamps': next,
          'archived': 0,
          'archived_at': null,
        });
      } else {
        await tx.update(
          'customers',
          {'stamps': next},
          where: 'mobile = ?',
          whereArgs: [clean],
        );
      }
      return next;
    });
    _localDb.notifyCustomers();
    return nextStamps;
  }

  Customer _fromRow(Map<String, Object?> r) => Customer(
        name: (r['name'] as String?) ?? '',
        mobile: (r['mobile'] as String?) ?? '',
        email: (r['email'] as String?) ?? '',
        stamps: (r['stamps'] as num?)?.toInt() ?? 0,
        archived: (r['archived'] as num?)?.toInt() == 1,
        archivedAt: _dtOrNull(r['archived_at']),
      );
}

class LocalBookingRepository implements BookingRepository {
  LocalBookingRepository(this._localDb);

  final LocalDatabase _localDb;
  final Random _rng = Random.secure();

  Database get _db => _localDb.db;

  @override
  Stream<Map<String, int>> watchSlotCounts() =>
      _localDb.watchQuery(_localDb.bookingsTick, () async {
        final rows = await _db.query('slot_counts');
        return {
          for (final r in rows)
            (r['slot_key'] as String): (r['count'] as num?)?.toInt() ?? 0,
        };
      });

  @override
  Stream<List<Booking>> watchAll() =>
      _localDb.watchQuery(_localDb.bookingsTick, _loadAll);

  Future<List<Booking>> _loadAll() async {
    final rows = await _db.query('bookings', orderBy: 'date ASC, created_at ASC');
    return rows.map(_fromRow).toList();
  }

  @override
  Stream<List<Booking>> watchForDate(DateTime date) {
    final targetPrefix = '${DateFormat('yyyy-MM-dd').format(dateOnly(date))}_';
    return watchAll().map(
      (all) => all
          .where((b) =>
              (b.slotKey.isNotEmpty && b.slotKey.startsWith(targetPrefix)) ||
              sameDay(b.date, date))
          .toList(),
    );
  }

  @override
  Future<Booking?> byId(String bookingId) async {
    if (bookingId.trim().isEmpty) return null;
    final rows = await _db.query(
      'bookings',
      where: 'id = ?',
      whereArgs: [bookingId],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<Booking> book({
    required BookingType type,
    required DateTime date,
    required String slot,
    required String name,
    required String mobile,
    required String address,
  }) async {
    final day = dateOnly(date);
    final index = kTimeSlots.indexOf(slot);
    if (index < 0) throw ArgumentError('Invalid time slot: $slot');
    final key = slotKey(day, index);
    final createdAt = DateTime.now();
    final cleanMobile = _cleanMobile(mobile);
    final cleanAddress = type == BookingType.pickup ? address.trim() : '';
    final idNum = _rng.nextInt(900000) + 100000;
    final bookingId = 'BK-$idNum';

    final booking = await _db.transaction((tx) async {
      final settingsRows = await tx.query(
        'settings',
        columns: ['bookings_per_slot'],
        where: 'id = ?',
        whereArgs: ['shop'],
        limit: 1,
      );
      final limit = settingsRows.isEmpty
          ? 3
          : ((settingsRows.first['bookings_per_slot'] as num?)?.toInt() ?? 3);

      final countRows = await tx.query(
        'slot_counts',
        columns: ['count'],
        where: 'slot_key = ?',
        whereArgs: [key],
        limit: 1,
      );
      final count = countRows.isEmpty
          ? 0
          : ((countRows.first['count'] as num?)?.toInt() ?? 0);
      if (count >= limit) throw const SlotFullException();

      await tx.insert(
        'slot_counts',
        {'slot_key': key, 'count': count + 1},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      final b = Booking(
        id: bookingId,
        docId: bookingId,
        slotKey: key,
        type: type,
        date: day,
        slot: slot,
        name: name.trim(),
        mobile: cleanMobile,
        address: cleanAddress,
        status: BookingStatus.scheduled,
        orderNo: '',
        createdAt: createdAt,
      );
      await tx.insert('bookings', {
        'id': bookingId,
        'slot_key': key,
        'type': type.name,
        'date': _ms(day),
        'slot': slot,
        'name': b.name,
        'mobile': b.mobile,
        'address': b.address,
        'status': b.status.name,
        'order_no': '',
        'created_at': _ms(createdAt),
      });
      return b;
    });

    _localDb.notifyBookings();
    return booking;
  }

  @override
  Future<void> updateStatus(Booking booking, BookingStatus status) async {
    final targetId = booking.docId ?? booking.id;
    await _db.update(
      'bookings',
      {'status': status.name},
      where: 'id = ?',
      whereArgs: [targetId],
    );
    _localDb.notifyBookings();
  }

  @override
  Future<void> attachOrder(String bookingId, String orderNo) async {
    if (bookingId.trim().isEmpty) return;
    await _db.transaction((tx) async {
      final rows = await tx.query(
        'bookings',
        where: 'id = ?',
        whereArgs: [bookingId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final row = rows.first;
      final existing = (row['order_no'] as String?) ?? '';
      if (existing.isNotEmpty) {
        throw BookingAlreadyOrderedException(existing);
      }
      final currentStatus = enumByName(
        BookingStatus.values,
        row['status'],
        BookingStatus.scheduled,
      );
      final type = enumByName(
        BookingType.values,
        row['type'],
        BookingType.dropOff,
      );
      final fulfilled = type == BookingType.pickup
          ? BookingStatus.pickedUp
          : BookingStatus.droppedOff;
      final nextStatus =
          currentStatus == BookingStatus.scheduled ? fulfilled : currentStatus;
      await tx.update(
        'bookings',
        {'order_no': orderNo, 'status': nextStatus.name},
        where: 'id = ?',
        whereArgs: [bookingId],
      );
    });
    _localDb.notifyBookings();
  }

  @override
  Future<void> delete(Booking booking) async {
    final targetId = booking.docId ?? booking.id;
    final key = booking.slotKey.isNotEmpty
        ? booking.slotKey
        : slotKey(booking.date, kTimeSlots.indexOf(booking.slot));
    await _db.transaction((tx) async {
      await tx.delete('bookings', where: 'id = ?', whereArgs: [targetId]);
      final countRows = await tx.query(
        'slot_counts',
        columns: ['count'],
        where: 'slot_key = ?',
        whereArgs: [key],
        limit: 1,
      );
      if (countRows.isNotEmpty) {
        final c = (countRows.first['count'] as num?)?.toInt() ?? 0;
        await tx.update(
          'slot_counts',
          {'count': c > 0 ? c - 1 : 0},
          where: 'slot_key = ?',
          whereArgs: [key],
        );
      }
    });
    _localDb.notifyBookings();
  }

  Booking _fromRow(Map<String, Object?> r) {
    final id = (r['id'] as String?) ?? '';
    return Booking(
      id: id,
      docId: id,
      slotKey: (r['slot_key'] as String?) ?? '',
      type: enumByName(BookingType.values, r['type'], BookingType.dropOff),
      date: _dt(r['date']),
      slot: (r['slot'] as String?) ?? '',
      name: (r['name'] as String?) ?? '',
      mobile: (r['mobile'] as String?) ?? '',
      address: (r['address'] as String?) ?? '',
      status: enumByName(
          BookingStatus.values, r['status'], BookingStatus.scheduled),
      orderNo: (r['order_no'] as String?) ?? '',
      createdAt: _dt(r['created_at']),
    );
  }
}

class LocalFeedbackRepository implements FeedbackRepository {
  LocalFeedbackRepository(this._localDb);

  final LocalDatabase _localDb;

  Database get _db => _localDb.db;

  @override
  Stream<List<FeedbackEntry>> watchAll() =>
      _localDb.watchQuery(_localDb.feedbackTick, () async {
        final rows = await _db.query(
          'feedback',
          orderBy: 'created_at DESC',
        );
        return rows
            .map((r) => FeedbackEntry(
                  id: (r['id'] as String?) ?? '',
                  orderNo: (r['order_no'] as String?) ?? '',
                  customerName: (r['customer_name'] as String?) ?? '',
                  rating: (r['rating'] as num?)?.toInt() ?? 0,
                  comment: (r['comment'] as String?) ?? '',
                  createdAt: _dt(r['created_at']),
                ))
            .toList();
      });

  @override
  Stream<List<FeedbackEntry>> watchPublicReviews() => watchAll();

  @override
  Future<void> submit(FeedbackEntry entry, String mobile) async {
    final clean = _cleanMobile(mobile);
    final id = OrderLookup.key(entry.orderNo, clean);
    final exists = await _db.query(
      'order_lookup',
      columns: ['lookup_id'],
      where: 'lookup_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (exists.isEmpty) {
      throw const DomainException(
        'We could not verify that order number and mobile number.',
      );
    }
    await _db.insert(
      'feedback',
      {
        'id': id,
        'order_no': entry.orderNo,
        'customer_name': entry.customerName.trim(),
        'mobile': clean,
        'rating': entry.rating,
        'comment': entry.comment.trim(),
        'created_at': _ms(entry.createdAt),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _localDb.notifyFeedback();
  }

  @override
  Future<void> delete(String id) async {
    await _db.delete('feedback', where: 'id = ?', whereArgs: [id]);
    _localDb.notifyFeedback();
  }
}

class LocalSettingsRepository implements SettingsRepository {
  LocalSettingsRepository(this._localDb);

  final LocalDatabase _localDb;

  Database get _db => _localDb.db;

  @override
  Stream<ShopSettings> watch() =>
      _localDb.watchQuery(_localDb.settingsTick, () async {
        final rows = await _db.query(
          'settings',
          where: 'id = ?',
          whereArgs: ['shop'],
          limit: 1,
        );
        if (rows.isEmpty) return ShopSettings.defaults;
        final r = rows.first;
        return ShopSettings(
          pricePerKg: (r['price_per_kg'] as num?)?.toDouble() ??
              ShopSettings.defaults.pricePerKg,
          rushFee: (r['rush_fee'] as num?)?.toDouble() ??
              ShopSettings.defaults.rushFee,
          bookingsPerSlot: (r['bookings_per_slot'] as num?)?.toInt() ??
              ShopSettings.defaults.bookingsPerSlot,
          stampsForDiscount: (r['stamps_for_discount'] as num?)?.toInt() ??
              ShopSettings.defaults.stampsForDiscount,
          shopLocation: (r['shop_location'] as String?) ??
              ShopSettings.defaults.shopLocation,
          normalTurnaroundDays:
              (r['normal_turnaround_days'] as num?)?.toInt() ??
                  ShopSettings.defaults.normalTurnaroundDays,
        );
      });

  @override
  Future<void> save(ShopSettings settings) async {
    await _db.insert(
      'settings',
      {
        'id': 'shop',
        'price_per_kg': settings.pricePerKg,
        'rush_fee': settings.rushFee,
        'bookings_per_slot': settings.bookingsPerSlot,
        'stamps_for_discount': settings.stampsForDiscount,
        'shop_location': settings.shopLocation.trim(),
        'normal_turnaround_days': settings.normalTurnaroundDays,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _localDb.notifySettings();
  }
}

class LocalSmsLogRepository implements SmsLogRepository {
  LocalSmsLogRepository(this._localDb);

  final LocalDatabase _localDb;
  final Random _rng = Random.secure();

  Database get _db => _localDb.db;

  @override
  Stream<List<SmsLog>> watchAll() =>
      _localDb.watchQuery(_localDb.smsTick, () async {
        final rows = await _db.query('sms_logs', orderBy: 'created_at DESC');
        return rows.map(_fromRow).toList();
      });

  @override
  Future<SmsLog> add(SmsLog log) async {
    final id = log.id.isNotEmpty
        ? log.id
        : 'sms_${DateTime.now().microsecondsSinceEpoch}_${_rng.nextInt(9999)}';
    final stored = log.copyWith(id: id);
    await _db.insert(
      'sms_logs',
      _toRow(stored),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _localDb.notifySms();
    return stored;
  }

  @override
  Future<void> update(SmsLog log) async {
    if (log.id.isEmpty) {
      await add(log);
      return;
    }
    await _db.insert(
      'sms_logs',
      _toRow(log),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _localDb.notifySms();
  }

  @override
  Future<bool> hasUnclaimedLog(String orderNo) async {
    final rows = await _db.query(
      'sms_logs',
      columns: ['id'],
      where: 'order_no = ? AND type = ?',
      whereArgs: [orderNo, NotificationType.unclaimedSms.name],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Map<String, Object?> _toRow(SmsLog log) => {
        'id': log.id,
        'order_no': log.orderNo,
        'booking_id': log.bookingId,
        'mobile': _cleanMobile(log.mobile),
        'email': log.email,
        'type': log.type.name,
        'message': log.message,
        'success': log.success ? 1 : 0,
        'provider': log.provider,
        'error': log.error,
        'created_at': _ms(log.createdAt),
      };

  SmsLog _fromRow(Map<String, Object?> r) => SmsLog(
        id: (r['id'] as String?) ?? '',
        orderNo: (r['order_no'] as String?) ?? '',
        bookingId: (r['booking_id'] as String?) ?? '',
        mobile: (r['mobile'] as String?) ?? '',
        email: (r['email'] as String?) ?? '',
        type: enumByName(
            NotificationType.values, r['type'], NotificationType.readySms),
        message: (r['message'] as String?) ?? '',
        success: (r['success'] as num?)?.toInt() == 1,
        provider: (r['provider'] as String?) ?? '',
        error: (r['error'] as String?) ?? '',
        createdAt: _dt(r['created_at']),
      );
}
