import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository.dart';
import '../../models/app_user.dart';
import '../../models/enums.dart';

class GoogleSignInOutcome {
  const GoogleSignInOutcome({
    required this.signedIn,
    this.cancelled = false,
    this.error,
  });

  final bool signedIn;
  final bool cancelled;
  final String? error;
}

class SessionProvider extends ChangeNotifier {
  SessionProvider(this._repo);

  final AuthRepository _repo;
  AppUser? _user;
  bool _restoring = true;
  bool _hasAnyUser = true;

  AppUser? get user => _user;
  UserRole? get role => _user?.role;
  bool get isRestoring => _restoring;
  bool get isSignedIn => _user != null;
  bool get isOwner => _user?.role == UserRole.owner;
  bool get hasAnyUser => _hasAnyUser;

  /// Called once at start-up to resume a previous sign-in.
  Future<void> restore() async {
    try {
      _hasAnyUser = await _repo.hasAnyUser();
      _user = await _repo.restore();
    } catch (_) {
      _user = null;
    }
    _restoring = false;
    notifyListeners();
  }

  Future<void> refreshSetupState() async {
    try {
      _hasAnyUser = await _repo.hasAnyUser();
      notifyListeners();
    } catch (_) {}
  }

  /// Creates a new owner account (and isolated shop workspace) and signs in.
  Future<String?> createInitialOwner({
    required String name,
    required String email,
    required String password,
    bool allowGoogle = true,
    String shopName = '',
  }) async {
    try {
      _user = await _repo.createInitialOwner(
        name: name,
        email: email,
        password: password,
        allowGoogle: allowGoogle,
        shopName: shopName,
      );
      _hasAnyUser = true;
      notifyListeners();
      return null;
    } on AuthFailure catch (e) {
      return e.message;
    } catch (_) {
      return 'Could not create the owner account. Please try again.';
    }
  }

  /// Returns an error message, or null when sign-in worked.
  Future<String?> signIn(String email, String password) async {
    try {
      _user = await _repo.signIn(email, password);
      _hasAnyUser = true;
      notifyListeners();
      return null;
    } on AuthFailure catch (e) {
      return e.message;
    } catch (_) {
      return 'Could not sign in. Please try again.';
    }
  }

  Future<GoogleSignInOutcome> signInWithGoogle() async {
    try {
      final account = await _repo.signInWithGoogle();
      if (account == null) {
        return const GoogleSignInOutcome(signedIn: false, cancelled: true);
      }
      _user = account;
      _hasAnyUser = true;
      notifyListeners();
      return const GoogleSignInOutcome(signedIn: true);
    } on AuthFailure catch (e) {
      return GoogleSignInOutcome(signedIn: false, error: e.message);
    } catch (_) {
      return const GoogleSignInOutcome(
        signedIn: false,
        error: 'Could not sign in with Google. Please try again.',
      );
    }
  }

  void updateCurrentUser(AppUser updated) {
    if (_user?.uid != updated.uid) return;
    _user = updated;
    notifyListeners();
  }

  /// Returns an error message, or null when the email was sent.
  Future<String?> sendPasswordReset(String email) async {
    try {
      await _repo.sendPasswordReset(email);
      return null;
    } on AuthFailure catch (e) {
      return e.message;
    } catch (_) {
      return 'Could not send the reset email. Please try again.';
    }
  }

  Future<void> signOut() async {
    await _repo.signOut();
    _user = null;
    try {
      _hasAnyUser = await _repo.hasAnyUser();
    } catch (_) {}
    notifyListeners();
  }
}
