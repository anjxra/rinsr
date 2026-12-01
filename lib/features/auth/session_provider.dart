import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository.dart';
import '../../models/app_user.dart';
import '../../models/enums.dart';

class SessionProvider extends ChangeNotifier {
  SessionProvider(this._repo);

  final AuthRepository _repo;
  AppUser? _user;
  bool _restoring = true;

  AppUser? get user => _user;
  UserRole? get role => _user?.role;
  bool get isRestoring => _restoring;
  bool get isSignedIn => _user != null;
  bool get isOwner => _user?.role == UserRole.owner;

  /// Called once at start-up to resume a previous sign-in.
  Future<void> restore() async {
    try {
      _user = await _repo.restore();
    } catch (_) {
      _user = null;
    }
    _restoring = false;
    notifyListeners();
  }

  /// Returns an error message, or null when sign-in worked.
  Future<String?> signIn(String email, String password) async {
    try {
      _user = await _repo.signIn(email, password);
      notifyListeners();
      return null;
    } on AuthFailure catch (e) {
      return e.message;
    } catch (_) {
      return 'Could not sign in. Please try again.';
    }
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
    notifyListeners();
  }
}
