import 'enums.dart';

class Booking {
  const Booking({
    required this.id,
    this.docId,
    this.slotKey = '',
    required this.type,
    required this.date,
    required this.slot,
    required this.name,
    required this.mobile,
    this.address = '',
    this.status = BookingStatus.scheduled,
    this.orderNo = '',
    required this.createdAt,
  });

  final String id;
  final String? docId;
  final String slotKey;
  final BookingType type;
  final DateTime date;
  final String slot;
  final String name;
  final String mobile;
  final String address;
  final BookingStatus status;
  final String orderNo;
  final DateTime createdAt;

  bool get hasOrder => orderNo.isNotEmpty;

  BookingStatus get fulfilledStatus => type == BookingType.pickup
      ? BookingStatus.pickedUp
      : BookingStatus.droppedOff;

  String get statusLabel => switch (status) {
        BookingStatus.scheduled => type == BookingType.pickup
            ? 'Pending pickup'
            : 'Pending drop-off',
        BookingStatus.droppedOff => BookingStatus.droppedOff.label,
        BookingStatus.pickedUp => BookingStatus.pickedUp.label,
      };

  Booking copyWith({
    String? name,
    String? mobile,
    BookingStatus? status,
    String? orderNo,
  }) =>
      Booking(
        id: id,
        docId: docId,
        slotKey: slotKey,
        type: type,
        date: date,
        slot: slot,
        name: name ?? this.name,
        mobile: mobile ?? this.mobile,
        address: address,
        status: status ?? this.status,
        orderNo: orderNo ?? this.orderNo,
        createdAt: createdAt,
      );
}
