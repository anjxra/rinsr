import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/shop_settings.dart';
import '../repositories/repositories.dart';
import '../shop/shop_scope.dart';
import 'firestore_helpers.dart';

/// Multi-tenant `shops/{shopId}/settings/shop`.
/// Anyone connected to the shop can read it (customers need the slot limit and
/// shop location); only the shop's owner can change it.
class FirestoreSettingsRepository implements SettingsRepository {
  FirestoreSettingsRepository(this._shopScope, [FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final ShopScope _shopScope;
  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _doc(String shopId) =>
      _db.collection('shops').doc(shopId).collection('settings').doc('shop');

  @override
  Stream<ShopSettings> watch() => _shopScope.switchStream(
        (shopId) => _doc(shopId).snapshots().map((snap) {
          final d = snap.data();
          const f = ShopSettings.defaults;
          if (d == null) {
            return f.copyWith(shopName: _shopScope.activeShopName);
          }
          final rawName = (d['shopName'] as String?)?.trim() ?? '';
          return ShopSettings(
            shopName:
                rawName.isNotEmpty ? rawName : _shopScope.activeShopName,
            pricePerKg: toDouble(d['pricePerKg'], f.pricePerKg),
            rushFee: toDouble(d['rushFee'], f.rushFee),
            bookingsPerSlot: toInt(d['bookingsPerSlot'], f.bookingsPerSlot),
            stampsForDiscount:
                toInt(d['stampsForDiscount'], f.stampsForDiscount),
            shopLocation: (d['shopLocation'] as String?) ?? f.shopLocation,
            normalTurnaroundDays:
                toInt(d['normalTurnaroundDays'], f.normalTurnaroundDays),
          );
        }),
        emptyValue: ShopSettings.defaults,
      );

  @override
  Future<void> save(ShopSettings s) async {
    final shopId = _shopScope.activeShopId;
    if (shopId.isEmpty) {
      throw const DomainException('No active shop workspace is connected.');
    }
    final cleanName =
        s.shopName.trim().isEmpty ? 'My Laundry Shop' : s.shopName.trim();
    await _doc(shopId).set({
      'shopName': cleanName,
      'pricePerKg': s.pricePerKg,
      'rushFee': s.rushFee,
      'bookingsPerSlot': s.bookingsPerSlot,
      'stampsForDiscount': s.stampsForDiscount,
      'shopLocation': s.shopLocation.trim(),
      'normalTurnaroundDays': s.normalTurnaroundDays,
    });
  }
}
