class Customer {
  const Customer({
    required this.name,
    required this.mobile,
    this.email = '',
    this.stamps = 0,
    this.archived = false,
    this.archivedAt,
  });

  final String name;
  final String mobile;
  final String email;
  final int stamps;
  final bool archived;
  final DateTime? archivedAt;

  Customer copyWith({
    String? name,
    String? mobile,
    String? email,
    int? stamps,
    bool? archived,
    DateTime? archivedAt,
    bool clearArchivedAt = false,
  }) =>
      Customer(
        name: name ?? this.name,
        mobile: mobile ?? this.mobile,
        email: email ?? this.email,
        stamps: stamps ?? this.stamps,
        archived: archived ?? this.archived,
        archivedAt: clearArchivedAt ? null : (archivedAt ?? this.archivedAt),
      );
}
