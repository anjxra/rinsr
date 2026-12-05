import 'enums.dart';

/// A signed-in owner or staff member (customers have no account).
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.name,
    required this.role,
    this.allowGoogle = false,
    this.active = true,
    this.hasPassword = true,
    this.createdAt,
  });

  final String uid;
  final String email;
  final String name;
  final UserRole role;
  final bool allowGoogle;
  final bool active;
  final bool hasPassword;
  final DateTime? createdAt;

  AppUser copyWith({
    String? email,
    String? name,
    UserRole? role,
    bool? allowGoogle,
    bool? active,
    bool? hasPassword,
    DateTime? createdAt,
  }) =>
      AppUser(
        uid: uid,
        email: email ?? this.email,
        name: name ?? this.name,
        role: role ?? this.role,
        allowGoogle: allowGoogle ?? this.allowGoogle,
        active: active ?? this.active,
        hasPassword: hasPassword ?? this.hasPassword,
        createdAt: createdAt ?? this.createdAt,
      );
}
