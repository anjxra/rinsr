import '../../models/app_user.dart';

/// A sign-in problem with a message that is safe to show on screen.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class AuthRepository {
  /// The user who is still signed in from last time, or null.
  Future<AppUser?> restore();

  /// Throws [AuthFailure] with a readable message when it fails.
  Future<AppUser> signIn(String email, String password);

  Future<void> sendPasswordReset(String email);

  Future<void> signOut();
}
