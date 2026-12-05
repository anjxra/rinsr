import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../models/app_user.dart';
import '../../models/enums.dart';
import '../repositories/auth_repository.dart';

/// Firebase Auth for the sign-in, Firestore `users/{uid}` for the role.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  @override
  Future<AppUser?> restore() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      return await _loadProfile(user);
    } on AuthFailure {
      await _auth.signOut();
      return null;
    }
  }

  @override
  Future<AppUser> signIn(String email, String password) async {
    final UserCredential credential;
    try {
      credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e));
    }
    try {
      return await _loadProfile(credential.user!);
    } on AuthFailure {
      await _auth.signOut();
      rethrow;
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e));
    }
  }

  @override
  Future<bool> hasAnyUser() async => true;

  @override
  Future<AppUser> createInitialOwner({
    required String name,
    required String email,
    required String password,
    bool allowGoogle = true,
  }) {
    throw const AuthFailure('Account creation is managed in Firebase Console.');
  }

  @override
  Future<AppUser?> signInWithGoogle() {
    throw const AuthFailure(
      'Use local mode or configure Firebase Google Sign-In first.',
    );
  }

  @override
  Future<void> signOut() => _auth.signOut();

  Future<AppUser> _loadProfile(User user) async {
    final DocumentSnapshot<Map<String, dynamic>> doc;
    try {
      doc = await _db.collection('users').doc(user.uid).get();
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable') {
        throw const AuthFailure(
            'No internet connection. Please check it and try again.');
      }
      throw const AuthFailure(
          'Could not read your account details. Please try again.');
    }
    final data = doc.data();
    final role = switch (data?['role']) {
      'owner' => UserRole.owner,
      'staff' => UserRole.staff,
      _ => null,
    };
    if (role == null) {
      throw const AuthFailure(
          'Your account has no role yet. Please ask the owner to set it up.');
    }
    return AppUser(
      uid: user.uid,
      email: user.email ?? '',
      name: (data?['name'] as String?) ?? '',
      role: role,
    );
  }

  String _messageFor(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
      case 'invalid-email':
        return 'Wrong email or password. Please try again.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'No internet connection. Please check it and try again.';
      default:
        return 'Could not sign in. Please try again.';
    }
  }
}
