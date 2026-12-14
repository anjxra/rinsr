import 'enums.dart';

/// A signed-in owner or staff member (customers have no account).
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.name,
    required this.role,
    this.shopId = '',
    this.shopCode = '',
    this.shopName = '',
    this.allowGoogle = false,
    this.active = true,
    this.hasPassword = true,
    this.pendingInvite = false,
    this.createdAt,
  });

  final String uid;
  final String email;
  final String name;
  final UserRole role;
  final String shopId;
  final String shopCode;
  final String shopName;
  final bool allowGoogle;
  final bool active;
  final bool hasPassword;
  final bool pendingInvite;
  final DateTime? createdAt;

  AppUser copyWith({
    String? email,
    String? name,
    UserRole? role,
    String? shopId,
    String? shopCode,
    String? shopName,
    bool? allowGoogle,
    bool? active,
    bool? hasPassword,
    bool? pendingInvite,
    DateTime? createdAt,
  }) =>
      AppUser(
        uid: uid,
        email: email ?? this.email,
        name: name ?? this.name,
        role: role ?? this.role,
        shopId: shopId ?? this.shopId,
        shopCode: shopCode ?? this.shopCode,
        shopName: shopName ?? this.shopName,
        allowGoogle: allowGoogle ?? this.allowGoogle,
        active: active ?? this.active,
        hasPassword: hasPassword ?? this.hasPassword,
        pendingInvite: pendingInvite ?? this.pendingInvite,
        createdAt: createdAt ?? this.createdAt,
      );
}
