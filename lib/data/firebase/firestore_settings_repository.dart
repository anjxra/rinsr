import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/shop_settings.dart';
import '../repositories/repositories.dart';
import 'firestore_helpers.dart';

/// `settings/shop`. Anyone can read it (customers need the slot limit);
/// only the owner can change it.
class FirestoreSettingsRepository implements SettingsRepository {
  FirestoreSettingsRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> get _doc =>
      _db.collection('settings').doc('shop');

  @override
  Stream<ShopSettings> watch() => _doc.snapshots().map((snap) {
        final d = snap.data();
        if (d == null) return ShopSettings.defaults;
        const f = ShopSettings.defaults;
        return ShopSettings(
          pricePerKg: toDouble(d['pricePerKg'], f.pricePerKg),
          rushFee: toDouble(d['rushFee'], f.rushFee),
          bookingsPerSlot: toInt(d['bookingsPerSlot'], f.bookingsPerSlot),
          stampsForDiscount: toInt(d['stampsForDiscount'], f.stampsForDiscount),
          shopLocation: (d['shopLocation'] as String?) ?? f.shopLocation,
          normalTurnaroundDays:
              toInt(d['normalTurnaroundDays'], f.normalTurnaroundDays),
        );
      });

  @override
  Future<void> save(ShopSettings s) => _doc.set({
        'pricePerKg': s.pricePerKg,
        'rushFee': s.rushFee,
        'bookingsPerSlot': s.bookingsPerSlot,
        'stampsForDiscount': s.stampsForDiscount,
        'shopLocation': s.shopLocation,
        'normalTurnaroundDays': s.normalTurnaroundDays,
      });
}
