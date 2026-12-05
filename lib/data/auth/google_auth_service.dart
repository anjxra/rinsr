import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../repositories/auth_repository.dart';

class GoogleAccountProfile {
  const GoogleAccountProfile({
    required this.id,
    required this.email,
    required this.displayName,
    this.idToken,
  });

  final String id;
  final String email;
  final String displayName;
  final String? idToken;
}

abstract class GoogleSignInGateway {
  Future<GoogleAccountProfile?> authenticate();
  Future<void> signOut();
}

class AndroidGoogleSignInGateway implements GoogleSignInGateway {
  AndroidGoogleSignInGateway({this.serverClientId});

  final String? serverClientId;
  Future<void>? _initFuture;

  Future<void> _ensureInitialized() {
    return _initFuture ??= GoogleSignIn.instance.initialize(
      serverClientId: serverClientId,
    );
  }

  @override
  Future<GoogleAccountProfile?> authenticate() async {
    try {
      await _ensureInitialized();
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw const AuthFailure(
          'Google Sign-In is not supported on this platform.',
        );
      }
      final account = await GoogleSignIn.instance.authenticate();
      return GoogleAccountProfile(
        id: account.id,
        email: account.email.trim(),
        displayName: (account.displayName ?? '').trim(),
        idToken: account.authentication.idToken,
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      final desc = e.description ?? '';
      if (e.code == GoogleSignInExceptionCode.clientConfigurationError ||
          e.code == GoogleSignInExceptionCode.providerConfigurationError ||
          desc.contains('serverClientId') ||
          desc.contains('10:')) {
        throw const AuthFailure(
          'Google Sign-In needs the Google provider enabled in Firebase Console (with OAuth client configured).',
        );
      }
      throw AuthFailure(
        desc.isNotEmpty
            ? 'Google Sign-In failed: $desc'
            : 'Could not sign in with Google (${e.code.name}).',
      );
    } on MissingPluginException {
      throw const AuthFailure(
        'Google Sign-In plugin is unavailable on this device.',
      );
    } on PlatformException catch (e) {
      final msg = e.message ?? e.code;
      if (msg.contains('10:') || msg.contains('DEVELOPER_ERROR')) {
        throw const AuthFailure(
          'Google Sign-In configuration error. Ensure SHA-1 and Google provider are enabled in Firebase.',
        );
      }
      throw AuthFailure('Could not sign in with Google: $msg');
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _ensureInitialized();
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Ignore sign-out errors when offline or uninitialized.
    }
  }
}
