import 'enums.dart';

/// A signed-in owner or staff member (customers have no account).
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.name,
    required this.role,
  });

  final String uid;
  final String email;
  final String name;
  final UserRole role;
}
