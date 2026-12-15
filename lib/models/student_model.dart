import 'package:cloud_firestore/cloud_firestore.dart';

class StudentModel {
  final String id;
  final String userId;
  final String name;
  final String? email;
  final String? phone;
  final String? photoUrl;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  const StudentModel({
    required this.id,
    required this.userId,
    required this.name,
    this.email,
    this.phone,
    this.photoUrl,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  factory StudentModel.fromMap(Map<String, dynamic> map, String id) {
    return StudentModel(
      id: id,
      userId: (map['userId'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      email: map['email'] as String?,
      phone: map['phone'] as String?,
      photoUrl: map['photoUrl'] as String?,
      isActive: (map['isActive'] as bool?) ?? true,
      createdAt: _parseDate(map['createdAt']),
      updatedAt: _parseDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'name': name,
      'nameLower': name.trim().toLowerCase(),
      'email': (email != null && email!.trim().isNotEmpty)
          ? email!.trim()
          : null,
      'phone': (phone != null && phone!.trim().isNotEmpty)
          ? phone!.trim()
          : null,
      'photoUrl': photoUrl,
      'isActive': isActive,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  StudentModel copyWith({
    String? name,
    String? email,
    String? phone,
    String? photoUrl,
    bool clearPhotoUrl = false,
    bool? isActive,
    DateTime? updatedAt,
  }) {
    return StudentModel(
      id: id,
      userId: userId,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      photoUrl: clearPhotoUrl ? null : (photoUrl ?? this.photoUrl),
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static DateTime _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
