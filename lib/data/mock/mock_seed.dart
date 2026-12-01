import '../../core/utils/formatters.dart';
import '../../models/booking.dart';
import '../../models/customer.dart';
import '../../models/enums.dart';
import '../../models/feedback_entry.dart';
import '../../models/order.dart';
import '../../models/shop_settings.dart';

const ShopSettings mockSettings = ShopSettings(
  pricePerKg: 40,
  rushFee: 50,
  bookingsPerSlot: 3,
  stampsForDiscount: 10,
  shopLocation: 'Quezon City',
);

List<Customer> seedCustomers() => const [
      Customer(name: 'Maria Santos', mobile: '09171234561', stamps: 7),
      Customer(name: 'J. Dela Cruz', mobile: '09171234562', stamps: 3),
      Customer(name: 'R. Lim', mobile: '09171234563', stamps: 5),
      Customer(name: 'A. Bautista', mobile: '09171234564', stamps: 8),
      Customer(name: 'L. Garcia', mobile: '09171234565', stamps: 2),
      Customer(name: 'K. Mendoza', mobile: '09171234566', stamps: 9),
    ];

List<Order> seedOrders() {
  final today = dateOnly(DateTime.now());
  DateTime day(int offset) => today.add(Duration(days: offset));

  Order make({
    required String no,
    required String name,
    required String mobile,
    String email = '',
    required ServiceType service,
    required double kg,
    bool rush = false,
    required PaymentStatus pay,
    required OrderStatus status,
    required int created,
    required int pickup,
    DateTime? readyAt,
  }) {
    return Order(
      orderNo: no,
      customerName: name,
      mobile: mobile,
      email: email,
      service: service,
      weightKg: kg,
      pricePerKg: mockSettings.pricePerKg,
      rush: rush,
      rushFee: mockSettings.rushFee,
      paymentStatus: pay,
      status: status,
      createdAt: day(created).add(const Duration(hours: 9)),
      pickupDate: day(pickup),
      estimatedReadyDate: day(created + 2),
      readyAt: readyAt,
    );
  }

  return [
    make(
      no: '1001',
      name: 'J. Dela Cruz',
      mobile: '09171234562',
      service: ServiceType.washDryFold,
      kg: 6,
      pay: PaymentStatus.paidCash,
      status: OrderStatus.ready,
      created: -6,
      pickup: -3,
      readyAt: DateTime.now().subtract(const Duration(days: 4)),
    ),
    make(
      no: '1002',
      name: 'Maria Santos',
      mobile: '09171234561',
      email: 'maria@example.com',
      service: ServiceType.washFold,
      kg: 3.5,
      pay: PaymentStatus.unpaid,
      status: OrderStatus.washing,
      created: 0,
      pickup: 0,
    ),
    make(
      no: '1003',
      name: 'R. Lim',
      mobile: '09171234563',
      service: ServiceType.washFold,
      kg: 2,
      rush: true,
      pay: PaymentStatus.paidGcash,
      status: OrderStatus.received,
      created: 0,
      pickup: 1,
    ),
    make(
      no: '1004',
      name: 'A. Bautista',
      mobile: '09171234564',
      service: ServiceType.washFold,
      kg: 4,
      pay: PaymentStatus.unpaid,
      status: OrderStatus.drying,
      created: -1,
      pickup: 2,
    ),
    make(
      no: '1005',
      name: 'K. Mendoza',
      mobile: '09171234566',
      service: ServiceType.dryOnly,
      kg: 3,
      pay: PaymentStatus.paidCash,
      status: OrderStatus.ready,
      created: -2,
      pickup: 3,
      readyAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    make(
      no: '1006',
      name: 'L. Garcia',
      mobile: '09171234565',
      service: ServiceType.washDryFold,
      kg: 5,
      pay: PaymentStatus.unpaid,
      status: OrderStatus.received,
      created: -1,
      pickup: 4,
    ),
    make(
      no: '1000',
      name: 'Maria Santos',
      mobile: '09171234561',
      service: ServiceType.washFold,
      kg: 5,
      pay: PaymentStatus.paidCash,
      status: OrderStatus.pickedUp,
      created: -3,
      pickup: -2,
    ),
    make(
      no: '0999',
      name: 'R. Lim',
      mobile: '09171234563',
      service: ServiceType.washDryFold,
      kg: 4,
      pay: PaymentStatus.paidGcash,
      status: OrderStatus.pickedUp,
      created: -4,
      pickup: -3,
    ),
    make(
      no: '0998',
      name: 'L. Garcia',
      mobile: '09171234565',
      service: ServiceType.washFold,
      kg: 6,
      rush: true,
      pay: PaymentStatus.paidCash,
      status: OrderStatus.pickedUp,
      created: -5,
      pickup: -4,
    ),
    make(
      no: '0997',
      name: 'A. Bautista',
      mobile: '09171234564',
      service: ServiceType.washFold,
      kg: 3,
      pay: PaymentStatus.paidCash,
      status: OrderStatus.pickedUp,
      created: -6,
      pickup: -5,
    ),
  ];
}

List<Booking> seedBookings() {
  final today = dateOnly(DateTime.now());
  var n = 0;
  Booking b(int offset, String slot, String name, BookingType type,
      [String address = '']) {
    n++;
    return Booking(
      id: 'BK-${1000 + n}',
      type: type,
      date: today.add(Duration(days: offset)),
      slot: slot,
      name: name,
      mobile: '0917123450$n',
      address: address,
      createdAt: DateTime.now(),
    );
  }

  return [
    for (final offset in [0, 1]) ...[
      b(offset, '8–10 AM', 'Maria Santos', BookingType.dropOff),
      b(offset, '10 AM–12 PM', 'J. Dela Cruz', BookingType.pickup,
          '12 Mabini St., Brgy. San Roque'),
      b(offset, '10 AM–12 PM', 'R. Lim', BookingType.dropOff),
      b(offset, '1–3 PM', 'A. Bautista', BookingType.dropOff),
      b(offset, '1–3 PM', 'L. Garcia', BookingType.pickup,
          '45 Rizal Ave., Brgy. Poblacion'),
      b(offset, '1–3 PM', 'K. Mendoza', BookingType.dropOff),
    ],
  ];
}

List<FeedbackEntry> seedFeedback() {
  final now = DateTime.now();
  FeedbackEntry f(String no, String name, int stars, String text, int ago) =>
      FeedbackEntry(
        orderNo: no,
        customerName: name,
        rating: stars,
        comment: text,
        createdAt: now.subtract(Duration(days: ago)),
      );
  return [
    f('1000', 'Maria S.', 4,
        'Fast service, but one shirt still felt damp when I picked it up.', 0),
    f('0999', 'J. Dela Cruz', 5,
        'Very clean and well folded. The SMS was helpful.', 1),
    f('0998', 'R. Lim', 3,
        'Please send the SMS earlier when the laundry is ready.', 3),
    f('0997', 'A. Bautista', 5,
        'Booking online was easy and pickup was on time.', 4),
    f('0996', 'L. Garcia', 4, 'Good price and the receipt was clear.', 6),
  ];
}

