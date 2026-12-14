import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../home/main_shell.dart';
import 'login_screen.dart';
import 'session_provider.dart';

/// Decides what to show: nothing yet while restoring, the Login screen when
/// signed out, or the app. The role (owner or staff) decides which tabs and
/// links are visible inside the app.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    if (session.isRestoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return session.isSignedIn
        ? MainShell(key: ValueKey(session.user?.uid ?? 'signed_in'))
        : const LoginScreen();
  }
}
