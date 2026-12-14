/// Metadata for an isolated laundry shop workspace (`shops/{shopId}`).
class ShopProfile {
  const ShopProfile({
    required this.shopId,
    required this.shopCode,
    required this.shopName,
    this.ownerUid = '',
  });

  final String shopId;
  final String shopCode;
  final String shopName;
  final String ownerUid;

  bool get isValid => shopId.trim().isNotEmpty && shopCode.trim().isNotEmpty;

  ShopProfile copyWith({
    String? shopId,
    String? shopCode,
    String? shopName,
    String? ownerUid,
  }) =>
      ShopProfile(
        shopId: shopId ?? this.shopId,
        shopCode: shopCode ?? this.shopCode,
        shopName: shopName ?? this.shopName,
        ownerUid: ownerUid ?? this.ownerUid,
      );

  @override
  bool operator ==(Object other) =>
      other is ShopProfile &&
      other.shopId == shopId &&
      other.shopCode == shopCode &&
      other.shopName == shopName &&
      other.ownerUid == ownerUid;

  @override
  int get hashCode => Object.hash(shopId, shopCode, shopName, ownerUid);
}
