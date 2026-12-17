import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../firebase_options.dart';
import '../../models/app_user.dart';
import '../../models/enums.dart';
import '../../models/shop_profile.dart';
import '../../models/shop_settings.dart';
import '../auth/google_auth_service.dart';
import '../repositories/auth_repository.dart';
import '../repositories/repositories.dart';
import '../shop/shop_scope.dart';
import 'firestore_helpers.dart';

/// Option 3 (Per-Owner / Per-Shop Cloud Workspace) authentication, user
/// management, and shop directory repository.
///
/// - Each Owner has an isolated workspace at `shops/{shopId}/...`.
/// - Staff accounts created under Owner User Management work on any device via
///   Email/Password (provisioned through a temporary secondary FirebaseApp so
///   the Owner stays signed in) or Google Sign-In (`pendingInvites/{email}`).
/// - Unrelated owners who install the APK never share data.
class FirebaseAuthRepository
    implements AuthRepository, UserRepository, ShopRepository {
  FirebaseAuthRepository({
    required this.shopScope,
    required this.googleGateway,
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance;

  final ShopScope shopScope;
  final GoogleSignInGateway googleGateway;
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  static String _normEmail(String email) => email.trim().toLowerCase();

  static String _inviteDocId(String normalizedEmail) {
    final encoded = base64UrlEncode(utf8.encode(normalizedEmail))
        .replaceAll('=', '');
    return 'invite_$encoded';
  }

  CollectionReference<Map<String, dynamic>> _members(String shopId) =>
      _db.collection('shops').doc(shopId).collection('members');

  @override
  bool get supportsDirectPasswordChange => false;

  @override
  bool get supportsEmailEdit => false;

  @override
  Future<bool> hasAnyUser() async => true;

  @override
  Future<AppUser?> restore() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      return await _loadOrProvisionProfile(
        user,
        viaGoogle: false,
        allowAutoCreateOwner: false,
      );
    } on AuthFailure {
      await signOut();
      return null;
    }
  }

  @override
  Future<AppUser> createInitialOwner({
    required String name,
    required String email,
    required String password,
    bool allowGoogle = true,
    String shopName = '',
  }) async {
    final cleanName = name.trim();
    final cleanEmail = _normEmail(email);
    if (cleanName.isEmpty) {
      throw const AuthFailure('Please enter the owner’s name.');
    }
    if (cleanEmail.isEmpty) {
      throw const AuthFailure('Please enter an email address.');
    }
    if (password.length < 6) {
      throw const AuthFailure('Password must be at least 6 characters.');
    }

    final UserCredential cred;
    try {
      cred = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e, creatingAccount: true));
    }

    try {
      await cred.user!.updateDisplayName(cleanName);
    } catch (_) {}

    try {
      return await _provisionNewOwnerShop(
        cred.user!,
        name: cleanName,
        allowGoogle: allowGoogle,
        hasPassword: true,
        shopName: shopName,
      );
    } catch (e) {
      await _auth.signOut();
      if (e is AuthFailure) rethrow;
      throw const AuthFailure(
        'Your account was created, but shop setup failed. Please check your internet and try signing in.',
      );
    }
  }

  @override
  Future<AppUser> signIn(String email, String password) async {
    final cleanEmail = _normEmail(email);
    final UserCredential credential;
    try {
      credential = await _auth.signInWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e));
    }

    try {
      return await _loadOrProvisionProfile(
        credential.user!,
        viaGoogle: false,
        allowAutoCreateOwner: false,
      );
    } on AuthFailure {
      await _auth.signOut();
      rethrow;
    }
  }

  @override
  Future<AppUser?> signInWithGoogle() async {
    final googleAccount = await googleGateway.authenticate();
    if (googleAccount == null) return null;

    final idToken = googleAccount.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const AuthFailure(
        'Google Sign-In did not return an ID token. Please check Firebase OAuth configuration.',
      );
    }

    final UserCredential credential;
    try {
      credential = await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
    } on FirebaseAuthException catch (e) {
      await googleGateway.signOut();
      throw AuthFailure(_messageFor(e));
    }

    try {
      return await _loadOrProvisionProfile(
        credential.user!,
        viaGoogle: true,
        allowAutoCreateOwner: true,
        fallbackDisplayName: googleAccount.displayName,
      );
    } on AuthFailure {
      await signOut();
      rethrow;
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: _normEmail(email));
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e));
    }
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    await googleGateway.signOut();
  }

  // ---- UserRepository (Owner User Management scoped to active shop) ----

  @override
  Stream<List<AppUser>> watchAll() => shopScope.switchStream(
        (shopId) => _members(shopId).snapshots().map((snap) {
          final users = snap.docs
              .map((doc) => _userFromMap(doc.id, doc.data()))
              .toList()
            ..sort((a, b) {
              if (a.role != b.role) {
                return a.role == UserRole.owner ? -1 : 1;
              }
              return a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });
          return users;
        }),
        emptyValue: const <AppUser>[],
      );

  @override
  Future<List<AppUser>> listAll() async {
    final shopId = _requireShopId();
    final snap = await _members(shopId).get();
    final users = snap.docs
        .map((doc) => _userFromMap(doc.id, doc.data()))
        .toList()
      ..sort((a, b) {
        if (a.role != b.role) {
          return a.role == UserRole.owner ? -1 : 1;
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return users;
  }

  @override
  Future<AppUser?> findByUid(String uid) async {
    final shopId = shopScope.activeShopId;
    if (shopId.isEmpty) return null;
    final doc = await _members(shopId).doc(uid).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return _userFromMap(doc.id, data);
  }

  @override
  Future<AppUser> createUser({
    required String name,
    required String email,
    required UserRole role,
    String password = '',
    bool allowGoogle = false,
  }) async {
    final activeShop = shopScope.activeShop;
    if (activeShop == null || !activeShop.isValid) {
      throw const AuthFailure('No active shop workspace found.');
    }

    final cleanName = name.trim();
    final cleanEmail = _normEmail(email);
    if (cleanName.isEmpty) {
      throw const AuthFailure('Please enter a full name.');
    }
    if (cleanEmail.isEmpty) {
      throw const AuthFailure('Please enter an email address.');
    }
    if (password.isEmpty && !allowGoogle) {
      throw const AuthFailure(
        'Enter a password of at least 6 characters, or enable Google Sign-In.',
      );
    }
    if (password.isNotEmpty && password.length < 6) {
      throw const AuthFailure('Password must be at least 6 characters.');
    }

    final existingMembers = await listAll();
    if (existingMembers.any((u) => _normEmail(u.email) == cleanEmail)) {
      throw const AuthFailure(
        'A user with this email already exists in your shop.',
      );
    }

    final now = DateTime.now();

    // Case 1: Password-enabled account -> provision in Firebase Auth using a
    // temporary secondary FirebaseApp so the currently signed-in Owner stays logged in.
    if (password.isNotEmpty) {
      final newUid = await _provisionAuthAccountWithoutSigningOutOwner(
        email: cleanEmail,
        password: password,
      );

      final userData = {
        'uid': newUid,
        'email': cleanEmail,
        'name': cleanName,
        'role': role.name,
        'shopId': activeShop.shopId,
        'shopCode': activeShop.shopCode,
        'shopName': activeShop.shopName,
        'allowGoogle': allowGoogle,
        'active': true,
        'hasPassword': true,
        'pendingInvite': false,
        'createdAt': fromDate(now),
      };

      final batch = _db.batch();
      batch.set(_db.collection('users').doc(newUid), userData);
      batch.set(_members(activeShop.shopId).doc(newUid), userData);
      await batch.commit();

      return AppUser(
        uid: newUid,
        email: cleanEmail,
        name: cleanName,
        role: role,
        shopId: activeShop.shopId,
        shopCode: activeShop.shopCode,
        shopName: activeShop.shopName,
        allowGoogle: allowGoogle,
        active: true,
        hasPassword: true,
        pendingInvite: false,
        createdAt: now,
      );
    }

    // Case 2: Google-only Staff invite -> staff claims this automatically the
    // first time they tap "Continue with Google" on any device.
    try {
      final existingInvite =
          await _db.collection('pendingInvites').doc(cleanEmail).get();
      if (existingInvite.exists) {
        final inviteShopId = existingInvite.data()?['shopId'] as String? ?? '';
        if (inviteShopId != activeShop.shopId) {
          throw const AuthFailure(
            'This Gmail already has a pending invite with another shop.',
          );
        }
      }
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const AuthFailure(
          'This Gmail already has a pending invite with another shop.',
        );
      }
      rethrow;
    }

    final memberDocId = _inviteDocId(cleanEmail);
    final memberData = {
      'uid': memberDocId,
      'email': cleanEmail,
      'name': cleanName,
      'role': role.name,
      'shopId': activeShop.shopId,
      'shopCode': activeShop.shopCode,
      'shopName': activeShop.shopName,
      'allowGoogle': true,
      'active': true,
      'hasPassword': false,
      'pendingInvite': true,
      'memberDocId': memberDocId,
      'createdAt': fromDate(now),
    };

    final batch = _db.batch();
    batch.set(_db.collection('pendingInvites').doc(cleanEmail), memberData);
    batch.set(_members(activeShop.shopId).doc(memberDocId), memberData);
    await batch.commit();

    return AppUser(
      uid: memberDocId,
      email: cleanEmail,
      name: cleanName,
      role: role,
      shopId: activeShop.shopId,
      shopCode: activeShop.shopCode,
      shopName: activeShop.shopName,
      allowGoogle: true,
      active: true,
      hasPassword: false,
      pendingInvite: true,
      createdAt: now,
    );
  }

  @override
  Future<AppUser> updateUser({
    required AppUser user,
    String? newPassword,
    String? actingUid,
  }) async {
    final shopId = _requireShopId();
    final existing = await findByUid(user.uid);
    if (existing == null) {
      throw const AuthFailure(
        'That account was updated or removed. Please reopen the list and try again.',
      );
    }

    final cleanName = user.name.trim();
    if (cleanName.isEmpty) {
      throw const AuthFailure('Please enter a full name.');
    }
    if (actingUid != null && actingUid == user.uid && !user.active) {
      throw const AuthFailure('You cannot disable the account currently signed in.');
    }
    if (!existing.hasPassword && !user.allowGoogle) {
      throw const AuthFailure(
        'Keep Google Sign-In enabled for accounts without a password.',
      );
    }

    if (existing.role == UserRole.owner &&
        existing.active &&
        (user.role != UserRole.owner || !user.active)) {
      final all = await listAll();
      final otherActiveOwners = all
          .where((u) =>
              u.uid != user.uid && u.role == UserRole.owner && u.active)
          .length;
      if (otherActiveOwners == 0) {
        throw const AuthFailure(
          'At least one active owner account is required.',
        );
      }
    }

    final updates = <String, dynamic>{
      'name': cleanName,
      'role': user.role.name,
      'allowGoogle': user.allowGoogle,
      'active': user.active,
    };

    final batch = _db.batch();
    batch.update(_members(shopId).doc(existing.uid), updates);
    if (existing.pendingInvite) {
      batch.update(
        _db.collection('pendingInvites').doc(_normEmail(existing.email)),
        updates,
      );
    } else {
      batch.update(_db.collection('users').doc(existing.uid), updates);
    }
    await batch.commit();

    return existing.copyWith(
      name: cleanName,
      role: user.role,
      allowGoogle: user.allowGoogle,
      active: user.active,
    );
  }

  @override
  Future<void> deleteUser({
    required String uid,
    required String actingUid,
  }) async {
    final shopId = _requireShopId();
    if (uid == actingUid) {
      throw const AuthFailure('You cannot delete the account currently signed in.');
    }
    final target = await findByUid(uid);
    if (target == null) return;

    if (target.role == UserRole.owner && target.active) {
      final all = await listAll();
      final otherActiveOwners = all
          .where((u) => u.uid != uid && u.role == UserRole.owner && u.active)
          .length;
      if (otherActiveOwners == 0) {
        throw const AuthFailure(
          'At least one active owner account is required.',
        );
      }
    }

    final batch = _db.batch();
    batch.delete(_members(shopId).doc(uid));
    if (target.pendingInvite) {
      batch.delete(
        _db.collection('pendingInvites').doc(_normEmail(target.email)),
      );
    } else {
      batch.delete(_db.collection('users').doc(uid));
    }
    await batch.commit();
  }

  // ---- ShopRepository ----

  @override
  Future<ShopProfile?> findByCode(String shopCode) async {
    final code = ShopScope.normalizeCode(shopCode);
    if (code.isEmpty) return null;
    final doc = await _db.collection('shopCodes').doc(code).get();
    final d = doc.data();
    if (!doc.exists || d == null) return null;
    final shopId = (d['shopId'] as String?) ?? '';
    if (shopId.isEmpty) return null;
    return ShopProfile(
      shopId: shopId,
      shopCode: (d['shopCode'] as String?) ?? code,
      shopName: (d['shopName'] as String?) ?? 'My Laundry Shop',
      ownerUid: (d['ownerUid'] as String?) ?? '',
    );
  }

  @override
  Future<void> updateShopName({
    required String shopId,
    required String shopCode,
    required String shopName,
  }) async {
    final cleanName =
        shopName.trim().isEmpty ? 'My Laundry Shop' : shopName.trim();
    final cleanCode = ShopScope.normalizeCode(shopCode);
    final batch = _db.batch();
    batch.set(
      _db.collection('shops').doc(shopId),
      {'shopName': cleanName},
      SetOptions(merge: true),
    );
    if (cleanCode.isNotEmpty) {
      batch.set(
        _db.collection('shopCodes').doc(cleanCode),
        {'shopName': cleanName},
        SetOptions(merge: true),
      );
    }
    final uid = _auth.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      batch.set(
        _db.collection('users').doc(uid),
        {'shopName': cleanName},
        SetOptions(merge: true),
      );
    }
    await batch.commit();
  }

  // ---- Internal helpers ----

  String _requireShopId() {
    final id = shopScope.activeShopId;
    if (id.isEmpty) {
      throw const AuthFailure('No active shop workspace found.');
    }
    return id;
  }

  Future<String> _provisionAuthAccountWithoutSigningOutOwner({
    required String email,
    required String password,
  }) async {
    final appName = 'rinsr_staff_${DateTime.now().microsecondsSinceEpoch}';
    FirebaseApp? secondaryApp;
    try {
      secondaryApp = await Firebase.initializeApp(
        name: appName,
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final cred = await secondaryAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user!.uid;
      await secondaryAuth.signOut();
      return uid;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw const AuthFailure(
          'That email already has a Firebase login. Use a different staff email, or leave the password blank and enable Google Sign-In.',
        );
      }
      throw AuthFailure(_messageFor(e, creatingAccount: true));
    } finally {
      try {
        await secondaryApp?.delete();
      } catch (_) {}
    }
  }

  Future<AppUser> _loadOrProvisionProfile(
    User user, {
    required bool viaGoogle,
    required bool allowAutoCreateOwner,
    String fallbackDisplayName = '',
  }) async {
    final cleanEmail = _normEmail(user.email ?? '');

    final DocumentSnapshot<Map<String, dynamic>> doc;
    try {
      doc = await _db.collection('users').doc(user.uid).get();
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable') {
        throw const AuthFailure(
          'No internet connection. Please check it and try again.',
        );
      }
      throw const AuthFailure(
        'Could not read your account details. Please try again.',
      );
    }

    final data = doc.data();
    if (doc.exists && data != null) {
      final active = (data['active'] as bool?) ?? true;
      if (!active) {
        throw const AuthFailure(
          'This account has been disabled by the shop owner.',
        );
      }
      final allowGoogle = (data['allowGoogle'] as bool?) ?? true;
      if (viaGoogle && !allowGoogle) {
        throw const AuthFailure(
          'Google Sign-In is disabled for this account. Sign in with email and password or ask the shop owner.',
        );
      }
      final role = _parseRole(data['role']);
      if (role == null) {
        throw const AuthFailure(
          'Your account has no role yet. Please ask the shop owner to set it up.',
        );
      }

      var shopId = (data['shopId'] as String?) ?? '';
      var shopCode = (data['shopCode'] as String?) ?? '';
      var shopName = (data['shopName'] as String?) ?? '';

      // Graceful upgrade for legacy pre-Option-3 owner accounts (e.g. owner@rinsr.com).
      if (shopId.isEmpty) {
        if (role == UserRole.owner) {
          return _provisionNewOwnerShop(
            user,
            name: (data['name'] as String?) ?? fallbackDisplayName,
            allowGoogle: allowGoogle,
            hasPassword: (data['hasPassword'] as bool?) ?? true,
            shopName: shopName,
          );
        }
        throw const AuthFailure(
          'Your account is not linked to a shop yet. Ask the shop owner to add you under User management.',
        );
      }

      // Refresh latest shop metadata if online (safe fallback to cached user fields).
      try {
        final shopDoc = await _db.collection('shops').doc(shopId).get();
        final sData = shopDoc.data();
        if (sData != null) {
          final fetchedCode = (sData['shopCode'] as String?) ?? '';
          final fetchedName = (sData['shopName'] as String?) ?? '';
          if (fetchedCode.isNotEmpty) shopCode = fetchedCode;
          if (fetchedName.isNotEmpty) shopName = fetchedName;
        }
      } catch (_) {}

      final resolvedName = shopName.isEmpty ? 'My Laundry Shop' : shopName;
      await shopScope.setActiveShop(
        ShopProfile(
          shopId: shopId,
          shopCode: shopCode,
          shopName: resolvedName,
          ownerUid: role == UserRole.owner ? user.uid : '',
        ),
      );

      return AppUser(
        uid: user.uid,
        email: cleanEmail.isNotEmpty
            ? cleanEmail
            : ((data['email'] as String?) ?? ''),
        name: _fallbackName(
          (data['name'] as String?) ?? '',
          fallbackDisplayName,
          cleanEmail,
        ),
        role: role,
        shopId: shopId,
        shopCode: shopCode,
        shopName: resolvedName,
        allowGoogle: allowGoogle,
        active: active,
        hasPassword: (data['hasPassword'] as bool?) ?? !viaGoogle,
        pendingInvite: false,
        createdAt: toDateOrNull(data['createdAt']),
      );
    }

    // No `users/{uid}` yet: check if an Owner invited this email!
    if (cleanEmail.isNotEmpty) {
      Map<String, dynamic>? inviteData;
      try {
        final inviteDoc =
            await _db.collection('pendingInvites').doc(cleanEmail).get();
        if (inviteDoc.exists) {
          inviteData = inviteDoc.data();
        }
      } on FirebaseException catch (e) {
        if (e.code == 'unavailable') {
          throw const AuthFailure(
            'No internet connection. Please check it and try again.',
          );
        }
      }
      if (inviteData != null) {
        return _claimPendingInvite(
          user,
          inviteData,
          viaGoogle: viaGoogle,
          fallbackDisplayName: fallbackDisplayName,
        );
      }
    }

    // First-time Google user with no pending invite -> automatically gets their
    // own private shop workspace!
    if (allowAutoCreateOwner) {
      final displayName = _fallbackName(
        user.displayName ?? '',
        fallbackDisplayName,
        cleanEmail,
      );
      return _provisionNewOwnerShop(
        user,
        name: displayName,
        allowGoogle: true,
        hasPassword: false,
      );
    }

    throw const AuthFailure(
      'This account is not linked to a shop. Ask the owner to add you, or create a new owner account.',
    );
  }

  Future<AppUser> _claimPendingInvite(
    User user,
    Map<String, dynamic> invite, {
    required bool viaGoogle,
    String fallbackDisplayName = '',
  }) async {
    final active = (invite['active'] as bool?) ?? true;
    if (!active) {
      throw const AuthFailure(
        'This account has been disabled by the shop owner.',
      );
    }
    final allowGoogle = (invite['allowGoogle'] as bool?) ?? true;
    if (viaGoogle && !allowGoogle) {
      throw const AuthFailure(
        'Google Sign-In is disabled for this account. Please ask the shop owner to enable it.',
      );
    }
    final role = _parseRole(invite['role']) ?? UserRole.staff;
    final shopId = (invite['shopId'] as String?) ?? '';
    final shopCode = (invite['shopCode'] as String?) ?? '';
    final shopName = (invite['shopName'] as String?) ?? 'My Laundry Shop';
    final cleanEmail = _normEmail(user.email ?? (invite['email'] as String?) ?? '');
    final name = _fallbackName(
      (invite['name'] as String?) ?? '',
      fallbackDisplayName,
      cleanEmail,
    );
    final memberDocId = (invite['memberDocId'] as String?) ?? '';
    final hasPassword = (invite['hasPassword'] as bool?) ?? false;
    final createdAt = toDateOrNull(invite['createdAt']) ?? DateTime.now();

    if (shopId.isEmpty) {
      throw const AuthFailure(
        'Invite is incomplete. Ask the shop owner to re-add your account.',
      );
    }

    final userData = {
      'uid': user.uid,
      'email': cleanEmail,
      'name': name,
      'role': role.name,
      'shopId': shopId,
      'shopCode': shopCode,
      'shopName': shopName,
      'allowGoogle': allowGoogle,
      'active': true,
      'hasPassword': hasPassword,
      'pendingInvite': false,
      'createdAt': fromDate(createdAt),
    };

    // Step 1: Write `users/{uid}` first (verified against `pendingInvites/{email}` by rules).
    await _db.collection('users').doc(user.uid).set(userData);

    // Step 2: Move placeholder member doc to `members/{uid}` and remove invite.
    final batch = _db.batch();
    batch.set(_members(shopId).doc(user.uid), userData);
    if (memberDocId.isNotEmpty && memberDocId != user.uid) {
      batch.delete(_members(shopId).doc(memberDocId));
    }
    batch.delete(_db.collection('pendingInvites').doc(cleanEmail));
    await batch.commit();

    await shopScope.setActiveShop(
      ShopProfile(
        shopId: shopId,
        shopCode: shopCode,
        shopName: shopName,
      ),
    );

    return AppUser(
      uid: user.uid,
      email: cleanEmail,
      name: name,
      role: role,
      shopId: shopId,
      shopCode: shopCode,
      shopName: shopName,
      allowGoogle: allowGoogle,
      active: true,
      hasPassword: hasPassword,
      pendingInvite: false,
      createdAt: createdAt,
    );
  }

  Future<AppUser> _provisionNewOwnerShop(
    User user, {
    required String name,
    required bool allowGoogle,
    required bool hasPassword,
    String shopName = '',
  }) async {
    final cleanEmail = _normEmail(user.email ?? '');
    final resolvedOwnerName = _fallbackName(name, user.displayName ?? '', cleanEmail);
    final shopId = 'shop_${user.uid}';
    final now = DateTime.now();

    final firstName = resolvedOwnerName.split(RegExp(r'\s+')).first;
    var resolvedShopName = shopName.trim().isNotEmpty
        ? shopName.trim()
        : (firstName.isNotEmpty ? '$firstName’s Laundry' : 'My Laundry Shop');

    // Reuse existing shop metadata if this owner is recovering/upgrading.
    String shopCode = '';
    try {
      final existingShop = await _db.collection('shops').doc(shopId).get();
      final sData = existingShop.data();
      if (existingShop.exists && sData != null) {
        shopCode = (sData['shopCode'] as String?) ?? '';
        final existingName = (sData['shopName'] as String?) ?? '';
        if (existingName.isNotEmpty) resolvedShopName = existingName;
      }
    } catch (_) {}

    if (shopCode.isEmpty) {
      shopCode = await _generateUniqueShopCode();
    }

    // Step 1: Create `shops/{shopId}` (rule checks shopId == 'shop_' + auth.uid).
    await _db.collection('shops').doc(shopId).set({
      'ownerUid': user.uid,
      'shopCode': shopCode,
      'shopName': resolvedShopName,
      'createdAt': fromDate(now),
    }, SetOptions(merge: true));

    // Step 2: Create/update `users/{uid}` pointing to `shop_{uid}` as Owner.
    final userData = {
      'uid': user.uid,
      'email': cleanEmail,
      'name': resolvedOwnerName,
      'role': UserRole.owner.name,
      'shopId': shopId,
      'shopCode': shopCode,
      'shopName': resolvedShopName,
      'allowGoogle': allowGoogle,
      'active': true,
      'hasPassword': hasPassword,
      'pendingInvite': false,
      'createdAt': fromDate(now),
    };
    await _db.collection('users').doc(user.uid).set(userData, SetOptions(merge: true));

    // Step 3: Populate shopCode index, owner member doc, default settings & counter.
    final batch = _db.batch();
    batch.set(
      _db.collection('shopCodes').doc(shopCode),
      {
        'shopId': shopId,
        'shopCode': shopCode,
        'shopName': resolvedShopName,
        'ownerUid': user.uid,
        'createdAt': fromDate(now),
      },
      SetOptions(merge: true),
    );
    batch.set(
      _members(shopId).doc(user.uid),
      userData,
      SetOptions(merge: true),
    );
    const defaults = ShopSettings.defaults;
    batch.set(
      _db.collection('shops').doc(shopId).collection('settings').doc('shop'),
      {
        'shopName': resolvedShopName,
        'pricePerKg': defaults.pricePerKg,
        'rushFee': defaults.rushFee,
        'bookingsPerSlot': defaults.bookingsPerSlot,
        'stampsForDiscount': defaults.stampsForDiscount,
        'shopLocation': defaults.shopLocation,
        'normalTurnaroundDays': defaults.normalTurnaroundDays,
      },
      SetOptions(merge: true),
    );
    batch.set(
      _db.collection('shops').doc(shopId).collection('counters').doc('orders'),
      {'next': 1001},
      SetOptions(merge: true),
    );
    await batch.commit();

    await shopScope.setActiveShop(
      ShopProfile(
        shopId: shopId,
        shopCode: shopCode,
        shopName: resolvedShopName,
        ownerUid: user.uid,
      ),
    );

    return AppUser(
      uid: user.uid,
      email: cleanEmail,
      name: resolvedOwnerName,
      role: UserRole.owner,
      shopId: shopId,
      shopCode: shopCode,
      shopName: resolvedShopName,
      allowGoogle: allowGoogle,
      active: true,
      hasPassword: hasPassword,
      pendingInvite: false,
      createdAt: now,
    );
  }

  Future<String> _generateUniqueShopCode() async {
    for (var i = 0; i < 8; i++) {
      final candidate = ShopScope.generateCode();
      final doc = await _db.collection('shopCodes').doc(candidate).get();
      if (!doc.exists) return candidate;
    }
    return ShopScope.generateCode();
  }

  static UserRole? _parseRole(Object? value) => switch (value) {
        'owner' => UserRole.owner,
        'staff' => UserRole.staff,
        _ => null,
      };

  static String _fallbackName(String primary, String secondary, String email) {
    if (primary.trim().isNotEmpty) return primary.trim();
    if (secondary.trim().isNotEmpty) return secondary.trim();
    if (email.contains('@')) return email.split('@').first;
    return 'Shop Owner';
  }

  static AppUser _userFromMap(String docId, Map<String, dynamic> d) => AppUser(
        uid: (d['uid'] as String?)?.isNotEmpty == true
            ? (d['uid'] as String)
            : docId,
        email: (d['email'] as String?) ?? '',
        name: (d['name'] as String?) ?? '',
        role: _parseRole(d['role']) ?? UserRole.staff,
        shopId: (d['shopId'] as String?) ?? '',
        shopCode: (d['shopCode'] as String?) ?? '',
        shopName: (d['shopName'] as String?) ?? '',
        allowGoogle: (d['allowGoogle'] as bool?) ?? false,
        active: (d['active'] as bool?) ?? true,
        hasPassword: (d['hasPassword'] as bool?) ?? true,
        pendingInvite: (d['pendingInvite'] as bool?) ?? false,
        createdAt: toDateOrNull(d['createdAt']),
      );

  String _messageFor(FirebaseAuthException e, {bool creatingAccount = false}) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Wrong email or password. Please try again.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'email-already-in-use':
        return 'An account with this email already exists. Try signing in instead.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'No internet connection. Please check it and try again.';
      case 'account-exists-with-different-credential':
        return 'This email already uses another sign-in method. Sign in with email and password instead.';
      default:
        return creatingAccount
            ? 'Could not create the account. Please try again.'
            : 'Could not sign in. Please try again.';
    }
  }
}
