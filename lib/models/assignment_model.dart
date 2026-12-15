import 'package:cloud_firestore/cloud_firestore.dart';

class AssignmentModel {
  final String id;
  final String userId;
  final String sessionId;
  final String activityId;
  final String studentId;
  final String studentName;
  final String categoryId;
  final String activityTitle;
  final String dateKey;
  final int startMinutes;
  final int endMinutes;
  final String status; // 'pending' | 'completed'
  final DateTime? completedAt;
  final DateTime createdAt;

  const AssignmentModel({
    required this.id,
    required this.userId,
    required this.sessionId,
    required this.activityId,
    required this.studentId,
    required this.studentName,
    required this.categoryId,
    required this.activityTitle,
    required this.dateKey,
    required this.startMinutes,
    required this.endMinutes,
    this.status = 'pending',
    this.completedAt,
    required this.createdAt,
  });

  bool get isCompleted => status == 'completed';

  static String buildId(String sessionId, String activityId, String studentId) {
    return '${sessionId}_${activityId}_$studentId';
  }

  factory AssignmentModel.fromMap(Map<String, dynamic> map, String id) {
    return AssignmentModel(
      id: id,
      userId: (map['userId'] as String?) ?? '',
      sessionId: (map['sessionId'] as String?) ?? '',
      activityId: (map['activityId'] as String?) ?? '',
      studentId: (map['studentId'] as String?) ?? '',
      studentName: (map['studentName'] as String?) ?? '',
      categoryId: (map['categoryId'] as String?) ?? '',
      activityTitle: (map['activityTitle'] as String?) ?? '',
      dateKey: (map['dateKey'] as String?) ?? '',
      startMinutes: (map['startMinutes'] as num?)?.toInt() ?? 0,
      endMinutes: (map['endMinutes'] as num?)?.toInt() ?? 0,
      status: (map['status'] as String?) ?? 'pending',
      completedAt: _parseOptionalDate(map['completedAt']),
      createdAt: _parseDate(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'sessionId': sessionId,
      'activityId': activityId,
      'studentId': studentId,
      'studentName': studentName,
      'categoryId': categoryId,
      'activityTitle': activityTitle,
      'dateKey': dateKey,
      'startMinutes': startMinutes,
      'endMinutes': endMinutes,
      'status': status,
      'completedAt': completedAt != null
          ? Timestamp.fromDate(completedAt!)
          : null,
      'createdAt': Timestamp.fromDate(createdAt),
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
