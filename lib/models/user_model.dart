enum UserRole {
  admin,
  advisor,
  user;

  String get label => switch (this) {
    admin => 'Admin',
    advisor => 'Advisor',
    user => 'User',
  };
}

class UserModel {
  const UserModel({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.createdAt,
    this.photoUrl,
  });

  final String uid;
  final String name;
  final String email;
  final UserRole role;
  final DateTime createdAt;
  final String? photoUrl;

  factory UserModel.fromMap(Map<String, dynamic> row) => UserModel(
    uid: row['id'] as String,
    name: (row['full_name'] as String?) ?? '',
    email: (row['email'] as String?) ?? '',
    role: UserRole.values.byName(row['role'] as String),
    createdAt: DateTime.parse(row['created_at'] as String),
    photoUrl: row['photo_url'] as String?,
  );
}
