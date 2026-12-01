enum UserRole { owner, staff }

enum OrderStatus {
  received('Received'),
  washing('Washing'),
  drying('Drying'),
  ready('Ready'),
  pickedUp('Picked up');

  const OrderStatus(this.label);
  final String label;

  OrderStatus? get next {
    final i = index + 1;
    return i < OrderStatus.values.length ? OrderStatus.values[i] : null;
  }
}

enum ServiceType {
  washFold('Wash & fold'),
  washDryFold('Wash, dry & fold'),
  washOnly('Wash only'),
  dryOnly('Dry only');

  const ServiceType(this.label);
  final String label;
}

enum PaymentStatus {
  unpaid('Unpaid', 'Not paid yet'),
  paidGcash('Paid · GCash', 'GCash'),
  paidBankTransfer('Paid · Bank transfer', 'Bank transfer'),
  paidCash('Paid · Cash', 'Cash');

  const PaymentStatus(this.label, this.method);
  final String label;
  final String method;

  bool get isPaid => this != PaymentStatus.unpaid;

  static const List<PaymentStatus> paidOptions = [
    PaymentStatus.paidGcash,
    PaymentStatus.paidBankTransfer,
    PaymentStatus.paidCash,
  ];
}

enum BookingType {
  dropOff('Drop-off at shop', 'Drop-off'),
  pickup('Doorstep pickup', 'Doorstep pickup');

  const BookingType(this.label, this.shortLabel);
  final String label;
  final String shortLabel;
}

enum BookingStatus {
  scheduled('Scheduled'),
  droppedOff('Dropped off'),
  pickedUp('Picked up');

  const BookingStatus(this.label);
  final String label;

  bool get isCompleted => this != BookingStatus.scheduled;
}
