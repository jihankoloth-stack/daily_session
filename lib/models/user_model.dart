enum UserRole {
  admin,
  advisor,
  user;

  String get label => switch (this) {
    admin => 'Admin',
    advisor => 'Advisor',
    user => 'User',
  };

  bool get isAuthorizedDashboardRole => true;
}

enum AccountStatus {
  active,
  inactive;

  String get label => switch (this) {
    active => 'Active',
    inactive => 'Inactive',
  };

  static AccountStatus fromValue(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    return normalized == 'active'
        ? AccountStatus.active
        : AccountStatus.inactive;
  }
}

class AdvisorOption {
  const AdvisorOption({required this.id, required this.name});

  final String id;
  final String name;

  factory AdvisorOption.fromMap(Map<String, dynamic> row) {
    final fullName = ((row['full_name'] as String?) ?? '').trim();
    return AdvisorOption(
      id: row['id'] as String,
      name: fullName.isNotEmpty ? fullName : 'Advisor',
    );
  }
}

class UserModel {
  const UserModel({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.status,
    required this.createdAt,
    this.phone,
    this.advisorId,
    this.photoUrl,
  });

  final String uid;
  final String name;
  final String email;
  final UserRole role;
  final AccountStatus status;
  final DateTime createdAt;
  final String? phone;
  final String? advisorId;
  final String? photoUrl;

  bool get isActive => status == AccountStatus.active;

  factory UserModel.fromMap(Map<String, dynamic> row) => UserModel(
    uid: row['id'] as String,
    name: (row['full_name'] as String?) ?? '',
    email: (row['email'] as String?) ?? '',
    role: UserRole.values.byName((row['role'] as String).trim().toLowerCase()),
    status: AccountStatus.fromValue(row['status'] as String?),
    createdAt: DateTime.parse(row['created_at'] as String),
    phone: row['phone'] as String?,
    advisorId: row['advisor_id'] as String?,
    photoUrl: row['photo_url'] as String?,
  );
}
