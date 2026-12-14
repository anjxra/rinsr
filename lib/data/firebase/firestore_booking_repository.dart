import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/formatters.dart';
import '../../models/booking.dart';
import '../../models/enums.dart';
import '../repositories/repositories.dart';
import '../shop/shop_scope.dart';
import 'firestore_helpers.dart';

/// Multi-tenant `shops/{shopId}/bookings/{id}` plus per-slot counters in
/// `shops/{shopId}/slotCounts/{yyyy-MM-dd_slotIndex}`.
class FirestoreBookingRepository implements BookingRepository {
  FirestoreBookingRepository(this._shopScope, [FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final ShopScope _shopScope;
  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _shopDoc(String shopId) =>
      _db.collection('shops').doc(shopId);

  CollectionReference<Map<String, dynamic>> _bookings(String shopId) =>
      _shopDoc(shopId).collection('bookings');

  CollectionReference<Map<String, dynamic>> _slotCounts(String shopId) =>
      _shopDoc(shopId).collection('slotCounts');

  String _requireShopId({String? emptyMessage}) {
    final id = _shopScope.activeShopId;
    if (id.isEmpty) {
      throw DomainException(
        emptyMessage ?? 'No active shop workspace is connected.',
      );
    }
    return id;
  }

  @override
  Stream<Map<String, int>> watchSlotCounts() => _shopScope.switchStream(
        (shopId) => _slotCounts(shopId).snapshots().map(
              (snap) =>
                  {for (final d in snap.docs) d.id: toInt(d.data()['count'])},
            ),
        emptyValue: const <String, int>{},
      );

  @override
  Stream<List<Booking>> watchAll() => _shopScope.switchStream(
        (shopId) => _bookings(shopId).snapshots().map((snap) {
          final list = snap.docs.map(_fromDoc).toList()
            ..sort((a, b) {
              final byDate = dateOnly(a.date).compareTo(dateOnly(b.date));
              return byDate != 0 ? byDate : a.createdAt.compareTo(b.createdAt);
            });
          return list;
        }),
        emptyValue: const <Booking>[],
      );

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
    final shopId = _shopScope.activeShopId;
    if (shopId.isEmpty || bookingId.trim().isEmpty) return null;
    final doc = await _bookings(shopId).doc(bookingId).get();
    final d = doc.data();
    if (!doc.exists || d == null) return null;
    return _fromData(doc.id, d);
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
    final shopId = _requireShopId(
      emptyMessage:
          'Enter the shop’s Shop Code first so we know which laundry shop to book with.',
    );
    final day = dateOnly(date);
    final index = kTimeSlots.indexOf(slot);
    if (index < 0) throw ArgumentError('Invalid time slot: $slot');
    final key = slotKey(day, index);
    final counterRef = _slotCounts(shopId).doc(key);
    final bookingRef = _bookings(shopId).doc();
    final settingsRef = _shopDoc(shopId).collection('settings').doc('shop');
    final createdAt = DateTime.now();
    final cleanMobile = mobile.replaceAll(RegExp(r'\s'), '');
    final cleanAddress = type == BookingType.pickup ? address.trim() : '';

    await _db.runTransaction((tx) async {
      final counter = await tx.get(counterRef);
      final settings = await tx.get(settingsRef);
      final limit = toInt(settings.data()?['bookingsPerSlot'], 3);
      final count = toInt(counter.data()?['count']);
      if (count >= limit) throw const SlotFullException();

      tx.set(counterRef, {
        'count': count + 1,
        'date': fromDate(day),
        'slot': slot,
      });
      tx.set(bookingRef, {
        'type': type.name,
        'date': fromDate(day),
        'slot': slot,
        'slotKey': key,
        'name': name.trim(),
        'mobile': cleanMobile,
        'address': cleanAddress,
        'status': BookingStatus.scheduled.name,
        'orderNo': '',
        'createdAt': fromDate(createdAt),
      });
    });

    return Booking(
      id: 'BK-${bookingRef.id.substring(0, 6).toUpperCase()}',
      docId: bookingRef.id,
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
  }

  @override
  Future<void> updateStatus(Booking booking, BookingStatus status) async {
    final shopId = _requireShopId();
    final docId = booking.docId;
    if (docId == null || docId.isEmpty) return;
    await _bookings(shopId).doc(docId).update({'status': status.name});
  }

  @override
  Future<void> attachOrder(String bookingId, String orderNo) async {
    final shopId = _requireShopId();
    if (bookingId.trim().isEmpty) return;
    final ref = _bookings(shopId).doc(bookingId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final d = snap.data();
      if (!snap.exists || d == null) return;
      final existing = (d['orderNo'] as String?) ?? '';
      if (existing.isNotEmpty) {
        throw BookingAlreadyOrderedException(existing);
      }
      final type =
          enumByName(BookingType.values, d['type'], BookingType.dropOff);
      final fulfilled = type == BookingType.pickup
          ? BookingStatus.pickedUp
          : BookingStatus.droppedOff;
      final currentStatus = enumByName(
        BookingStatus.values,
        d['status'],
        BookingStatus.scheduled,
      );
      tx.update(ref, {
        'orderNo': orderNo,
        if (currentStatus == BookingStatus.scheduled) 'status': fulfilled.name,
      });
    });
  }

  @override
  Future<void> delete(Booking booking) async {
    final shopId = _requireShopId();
    final docId = booking.docId;
    final key = booking.slotKey.isNotEmpty
        ? booking.slotKey
        : slotKey(booking.date, kTimeSlots.indexOf(booking.slot));
    final counterRef = _slotCounts(shopId).doc(key);

    await _db.runTransaction((tx) async {
      final counter = await tx.get(counterRef);
      if (docId != null && docId.isNotEmpty) {
        tx.delete(_bookings(shopId).doc(docId));
      }
      if (counter.exists) {
        final count = toInt(counter.data()?['count']);
        tx.update(counterRef, {'count': count > 0 ? count - 1 : 0});
      }
    });
  }

  Booking _fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
      _fromData(doc.id, doc.data());

  Booking _fromData(String docId, Map<String, dynamic> d) => Booking(
        id: 'BK-${docId.substring(0, 6).toUpperCase()}',
        docId: docId,
        slotKey: (d['slotKey'] as String?) ?? '',
        type: enumByName(BookingType.values, d['type'], BookingType.dropOff),
        date: toDate(d['date']),
        slot: (d['slot'] as String?) ?? '',
        name: (d['name'] as String?) ?? '',
        mobile: (d['mobile'] as String?) ?? '',
        address: (d['address'] as String?) ?? '',
        status: enumByName(
          BookingStatus.values,
          d['status'],
          BookingStatus.scheduled,
        ),
        orderNo: (d['orderNo'] as String?) ?? '',
        createdAt: toDate(d['createdAt']),
      );
}
