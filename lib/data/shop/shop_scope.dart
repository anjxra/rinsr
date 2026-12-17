import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../models/shop_profile.dart';
import '../local/local_database.dart';

/// Persists the device's currently selected/connected shop metadata locally so
/// accountless customer flows (Check my order, Book, Login reviews) automatically
/// remember which shop this device belongs to.
abstract class ShopPrefsStore {
  Future<ShopProfile?> read();
  Future<void> write(ShopProfile profile);
  Future<void> clear();
}

class InMemoryShopPrefsStore implements ShopPrefsStore {
  InMemoryShopPrefsStore([this._profile]);

  ShopProfile? _profile;

  @override
  Future<ShopProfile?> read() async => _profile;

  @override
  Future<void> write(ShopProfile profile) async {
    _profile = profile;
  }

  @override
  Future<void> clear() async {
    _profile = null;
  }
}

class SqfliteShopPrefsStore implements ShopPrefsStore {
  SqfliteShopPrefsStore(this._localDb);

  static const _kShopId = 'active_shop_id';
  static const _kShopCode = 'active_shop_code';
  static const _kShopName = 'active_shop_name';
  static const _kOwnerUid = 'active_shop_owner_uid';

  final LocalDatabase _localDb;

  @override
  Future<ShopProfile?> read() async {
    final rows = await _localDb.db.query(
      'app_state',
      where: 'key IN (?, ?, ?, ?)',
      whereArgs: [_kShopId, _kShopCode, _kShopName, _kOwnerUid],
    );
    final map = {
      for (final r in rows) (r['key'] as String): (r['value'] as String),
    };
    final shopId = map[_kShopId] ?? '';
    final shopCode = map[_kShopCode] ?? '';
    if (shopId.isEmpty || shopCode.isEmpty) return null;
    return ShopProfile(
      shopId: shopId,
      shopCode: shopCode,
      shopName: map[_kShopName]?.isNotEmpty == true
          ? map[_kShopName]!
          : 'My Laundry Shop',
      ownerUid: map[_kOwnerUid] ?? '',
    );
  }

  @override
  Future<void> write(ShopProfile profile) async {
    await _localDb.db.transaction((tx) async {
      final entries = <String, String>{
        _kShopId: profile.shopId,
        _kShopCode: profile.shopCode,
        _kShopName: profile.shopName,
        _kOwnerUid: profile.ownerUid,
      };
      for (final e in entries.entries) {
        await tx.insert(
          'app_state',
          {'key': e.key, 'value': e.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<void> clear() async {
    await _localDb.db.delete(
      'app_state',
      where: 'key IN (?, ?, ?, ?)',
      whereArgs: [_kShopId, _kShopCode, _kShopName, _kOwnerUid],
    );
  }
}

/// Holds the active multi-tenant shop (`shops/{shopId}`) for the current device
/// and lets every scoped repository reactively switch Firestore streams when
/// switching accounts or changing the connected customer Shop Code.
class ShopScope extends ChangeNotifier {
  ShopScope({ShopPrefsStore? store, ShopProfile? initial})
      : _store = store ?? InMemoryShopPrefsStore(initial),
        _activeShop = initial;

  static const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  final ShopPrefsStore _store;
  ShopProfile? _activeShop;

  ShopProfile? get activeShop => _activeShop;
  String get activeShopId => _activeShop?.shopId ?? '';
  String get activeShopCode => _activeShop?.shopCode ?? '';
  String get activeShopName => _activeShop?.shopName ?? 'My Laundry Shop';
  bool get hasShop => _activeShop?.isValid ?? false;

  static String normalizeCode(String raw) =>
      raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static String generateCode([Random? random]) {
    final rng = random ?? Random.secure();
    final chars = List<String>.generate(
      6,
      (_) => _codeAlphabet[rng.nextInt(_codeAlphabet.length)],
    );
    return chars.join();
  }

  Future<void> restore() async {
    try {
      final saved = await _store.read();
      if (saved != null && saved.isValid) {
        _activeShop = saved;
        notifyListeners();
      }
    } catch (_) {
      // Ignore corrupt local state; device starts disconnected until login/code.
    }
  }

  Future<void> setActiveShop(ShopProfile profile) async {
    final normalized = profile.copyWith(
      shopCode: normalizeCode(profile.shopCode),
      shopName: profile.shopName.trim().isEmpty
          ? 'My Laundry Shop'
          : profile.shopName.trim(),
    );
    if (_activeShop == normalized) return;
    _activeShop = normalized;
    try {
      await _store.write(normalized);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> updateActiveShopName(String shopName) async {
    final current = _activeShop;
    if (current == null) return;
    final clean = shopName.trim().isEmpty ? 'My Laundry Shop' : shopName.trim();
    if (current.shopName == clean) return;
    await setActiveShop(current.copyWith(shopName: clean));
  }

  Future<void> clear() async {
    if (_activeShop == null) return;
    _activeShop = null;
    try {
      await _store.clear();
    } catch (_) {}
    notifyListeners();
  }

  /// Creates a reactive stream that subscribes to `builder(activeShopId)` and
  /// cleanly switches to a new inner stream whenever [activeShopId] changes.
  Stream<T> switchStream<T>(
    Stream<T> Function(String shopId) builder, {
    required T emptyValue,
  }) {
    late final StreamController<T> controller;
    StreamSubscription<T>? innerSub;
    String? boundShopId;

    void bind() {
      if (controller.isClosed) return;
      final currentId = activeShopId;
      if (boundShopId == currentId && (innerSub != null || currentId.isEmpty)) {
        return;
      }
      boundShopId = currentId;
      innerSub?.cancel();
      innerSub = null;

      if (currentId.isEmpty) {
        controller.add(emptyValue);
        return;
      }

      innerSub = builder(currentId).listen(
        (value) {
          if (!controller.isClosed) controller.add(value);
        },
        onError: (Object error, StackTrace stack) {
          if (!controller.isClosed) controller.addError(error, stack);
        },
      );
    }

    controller = StreamController<T>(
      onListen: () {
        addListener(bind);
        bind();
      },
      onCancel: () async {
        removeListener(bind);
        await innerSub?.cancel();
        innerSub = null;
      },
    );

    return controller.stream;
  }
}
