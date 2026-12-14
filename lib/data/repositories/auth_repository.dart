import '../../models/app_user.dart';
import '../../models/enums.dart';

/// A sign-in or account management problem safe to show on screen.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class AuthRepository {
  /// The user who is still signed in from last time, or null.
  Future<AppUser?> restore();

  /// Whether at least one local account exists on this device.
  Future<bool> hasAnyUser();

  /// Creates a new owner account (and isolated shop workspace) and signs in.
  Future<AppUser> createInitialOwner({
    required String name,
    required String email,
    required String password,
    bool allowGoogle = true,
    String shopName = '',
  });

  /// Throws [AuthFailure] with a readable message when it fails.
  Future<AppUser> signIn(String email, String password);

  /// Signs in with a Google account. Returns null if the user cancelled.
  Future<AppUser?> signInWithGoogle();

  Future<void> sendPasswordReset(String email);

  Future<void> signOut();
}

abstract class UserRepository {
  /// True when the owner can directly overwrite another user's password locally.
  /// False in Firebase Auth mode, where password reset emails are sent instead.
  bool get supportsDirectPasswordChange => true;

  /// True when the owner can edit an existing account's email address.
  bool get supportsEmailEdit => true;

  Stream<List<AppUser>> watchAll();
  Future<List<AppUser>> listAll();
  Future<AppUser?> findByUid(String uid);
  Future<AppUser> createUser({
    required String name,
    required String email,
    required UserRole role,
    String password = '',
    bool allowGoogle = false,
  });
  Future<AppUser> updateUser({
    required AppUser user,
    String? newPassword,
    String? actingUid,
  });
  Future<void> deleteUser({required String uid, required String actingUid});
}
