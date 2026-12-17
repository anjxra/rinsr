class ShopSettings {
  const ShopSettings({
    this.shopName = 'My Laundry Shop',
    required this.pricePerKg,
    required this.rushFee,
    required this.bookingsPerSlot,
    required this.stampsForDiscount,
    required this.shopLocation,
    this.normalTurnaroundDays = 1,
  });

  /// Used until the owner saves the settings for the first time.
  static const ShopSettings defaults = ShopSettings(
    shopName: 'My Laundry Shop',
    pricePerKg: 40,
    rushFee: 50,
    bookingsPerSlot: 3,
    stampsForDiscount: 10,
    shopLocation: 'Quezon City',
  );

  final String shopName;
  final double pricePerKg;
  final double rushFee;
  final int bookingsPerSlot;
  final int stampsForDiscount;
  final String shopLocation;
  final int normalTurnaroundDays;

  ShopSettings copyWith({
    String? shopName,
    double? pricePerKg,
    double? rushFee,
    int? bookingsPerSlot,
    int? stampsForDiscount,
    String? shopLocation,
  }) {
    return ShopSettings(
      shopName: shopName ?? this.shopName,
      pricePerKg: pricePerKg ?? this.pricePerKg,
      rushFee: rushFee ?? this.rushFee,
      bookingsPerSlot: bookingsPerSlot ?? this.bookingsPerSlot,
      stampsForDiscount: stampsForDiscount ?? this.stampsForDiscount,
      shopLocation: shopLocation ?? this.shopLocation,
      normalTurnaroundDays: normalTurnaroundDays,
    );
  }
}

