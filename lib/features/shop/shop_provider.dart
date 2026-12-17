import 'package:flutter/foundation.dart';

import '../../data/repositories/repositories.dart';
import '../../data/shop/shop_scope.dart';
import '../../models/shop_profile.dart';

/// UI-facing provider around [ShopScope] and [ShopRepository] so screens can
/// show the active Shop Code, copy it, or connect a customer phone by code.
class ShopProvider extends ChangeNotifier {
  ShopProvider(this._scope, this._repo) {
    _scope.addListener(_onScopeChanged);
  }

  final ShopScope _scope;
  final ShopRepository _repo;

  ShopScope get scope => _scope;
  ShopProfile? get activeShop => _scope.activeShop;
  String get activeShopId => _scope.activeShopId;
  String get activeShopCode => _scope.activeShopCode;
  String get activeShopName => _scope.activeShopName;
  bool get hasShop => _scope.hasShop;

  void _onScopeChanged() => notifyListeners();

  Future<void> restore() => _scope.restore();

  Future<ShopProfile> connectByCode(String rawCode) async {
    final code = ShopScope.normalizeCode(rawCode);
    if (code.length < 4) {
      throw const DomainException('Enter a valid Shop Code.');
    }
    final found = await _repo.findByCode(code);
    if (found == null || !found.isValid) {
      throw DomainException(
        'No laundry shop found with code "$code". Ask the shop for their Shop Code.',
      );
    }
    await _scope.setActiveShop(found);
    return found;
  }

  Future<void> renameShop(String newName) async {
    final current = _scope.activeShop;
    if (current == null || !current.isValid) return;
    final clean = newName.trim().isEmpty ? 'My Laundry Shop' : newName.trim();
    await _repo.updateShopName(
      shopId: current.shopId,
      shopCode: current.shopCode,
      shopName: clean,
    );
    await _scope.updateActiveShopName(clean);
  }

  Future<void> disconnect() => _scope.clear();

  @override
  void dispose() {
    _scope.removeListener(_onScopeChanged);
    super.dispose();
  }
}
