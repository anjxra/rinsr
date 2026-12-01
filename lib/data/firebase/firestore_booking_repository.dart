import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/formatters.dart';
import '../../models/booking.dart';
import '../../models/enums.dart';
import '../repositories/repositories.dart';
import 'firestore_helpers.dart';

/// `bookings/{id}` plus one counter document per date and slot in
/// `slotCounts/{yyyy-MM-dd_slotIndex}`. The counter is checked and raised
/// inside a transaction, so a slot cannot go over its limit.
class FirestoreBookingRepository implements BookingRepository {
  FirestoreBookingRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _bookings =>
      _db.collection('bookings');
  CollectionReference<Map<String, dynamic>> get _slotCounts =>
      _db.collection('slotCounts');

  @override
  Stream<Map<String, int>> watchSlotCounts() => _slotCounts.snapshots().map(
        (snap) => {for (final d in snap.docs) d.id: toInt(d.data()['count'])},
      );

  @override
  Stream<List<Booking>> watchAll() => _bookings.snapshots().map((snap) {
        final list = snap.docs.map(_fromDoc).toList()
          ..sort((a, b) {
            final byDate = dateOnly(a.date).compareTo(dateOnly(b.date));
            return byDate != 0 ? byDate : a.createdAt.compareTo(b.createdAt);
          });
        return list;
      });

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
    final doc = await _bookings.doc(bookingId).get();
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
    final day = dateOnly(date);
    final index = kTimeSlots.indexOf(slot);
    if (index < 0) throw ArgumentError('Invalid time slot: $slot');
    final key = slotKey(day, index);
    final counterRef = _slotCounts.doc(key);
    final bookingRef = _bookings.doc();
    final settingsRef = _db.collection('settings').doc('shop');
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
    final docId = booking.docId;
    if (docId == null || docId.isEmpty) return;
    await _bookings.doc(docId).update({'status': status.name});
  }

  @override
  Future<void> attachOrder(String bookingId, String orderNo) async {
    if (bookingId.trim().isEmpty) return;
    final ref = _bookings.doc(bookingId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final d = snap.data();
      if (!snap.exists || d == null) return;
      final existing = (d['orderNo'] as String?) ?? '';
      if (existing.isNotEmpty) {
        throw BookingAlreadyOrderedException(existing);
      }
      final type = enumByName(BookingType.values, d['type'], BookingType.dropOff);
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
    final docId = booking.docId;
    final key = booking.slotKey.isNotEmpty
        ? booking.slotKey
        : slotKey(booking.date, kTimeSlots.indexOf(booking.slot));
    final counterRef = _slotCounts.doc(key);

    await _db.runTransaction((tx) async {
      final counter = await tx.get(counterRef);
      if (docId != null && docId.isNotEmpty) {
        tx.delete(_bookings.doc(docId));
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
