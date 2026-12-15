import 'package:cloud_firestore/cloud_firestore.dart';

class CompletionRecordModel {
  final String id;
  final String userId;
  final String sessionId;
  final String sessionTitle;
  final String activityId;
  final String activityTitle;
  final String categoryId;
  final String studentId;
  final String studentName;
  final String dateKey;
  final String status; // 'completed' | 'pending'
  final DateTime? completedAt;
  final DateTime updatedAt;

  const CompletionRecordModel({
    required this.id,
    required this.userId,
    required this.sessionId,
    required this.sessionTitle,
    required this.activityId,
    required this.activityTitle,
    required this.categoryId,
    required this.studentId,
    required this.studentName,
    required this.dateKey,
    this.status = 'pending',
    this.completedAt,
    required this.updatedAt,
  });

  static String buildId(String activityId, String studentId) {
    return '${activityId}_${studentId.isEmpty ? 'general' : studentId}';
  }

  factory CompletionRecordModel.fromMap(Map<String, dynamic> map, String id) {
    return CompletionRecordModel(
      id: id,
      userId: (map['userId'] as String?) ?? '',
      sessionId: (map['sessionId'] as String?) ?? '',
      sessionTitle: (map['sessionTitle'] as String?) ?? '',
      activityId: (map['activityId'] as String?) ?? '',
      activityTitle: (map['activityTitle'] as String?) ?? '',
      categoryId: (map['categoryId'] as String?) ?? '',
      studentId: (map['studentId'] as String?) ?? '',
      studentName: (map['studentName'] as String?) ?? '',
      dateKey: (map['dateKey'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'pending',
      completedAt: _parseOptionalDate(map['completedAt']),
      updatedAt: _parseDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'sessionId': sessionId,
      'sessionTitle': sessionTitle,
      'activityId': activityId,
      'activityTitle': activityTitle,
      'categoryId': categoryId,
      'studentId': studentId,
      'studentName': studentName,
      'dateKey': dateKey,
      'status': status,
      'completedAt': completedAt != null
          ? Timestamp.fromDate(completedAt!)
          : null,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  static DateTime _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.now();
  }

  static DateTime? _parseOptionalDate(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}
