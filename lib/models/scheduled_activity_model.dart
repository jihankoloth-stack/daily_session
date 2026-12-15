import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';

class ScheduledActivityModel {
  final String id;
  final String userId;
  final String sessionId;
  final String sessionTitle;
  final SessionType sessionType;
  final String dateKey;
  final int orderIndex;
  final bool isBreak;
  final String categoryId;
  final String categoryName;
  final String title;
  final String notes;
  final int startMinutes;
  final int endMinutes;
  final int durationMinutes;
  final List<String> studentIds;
  final Map<String, String> studentNames;
  final List<String> completedStudentIds;
  final bool isCompleted;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ScheduledActivityModel({
    required this.id,
    required this.userId,
    required this.sessionId,
    required this.sessionTitle,
    required this.sessionType,
    required this.dateKey,
    required this.orderIndex,
    this.isBreak = false,
    required this.categoryId,
    required this.categoryName,
    required this.title,
    this.notes = '',
    required this.startMinutes,
    required this.endMinutes,
    required this.durationMinutes,
    this.studentIds = const [],
    this.studentNames = const {},
    this.completedStudentIds = const [],
    this.isCompleted = false,
    this.completedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  List<String> get assignedStudentDisplayNames {
    return studentIds.map((id) => studentNames[id] ?? 'Student').toList();
  }

  String get studentsSummary {
    if (isBreak) return 'Break';
    if (studentIds.isEmpty) return 'No student assigned';
    return assignedStudentDisplayNames.join(', ');
  }

  List<String> get remainingStudentIds =>
      studentIds.where((id) => !completedStudentIds.contains(id)).toList();

  double get completionRatio {
    if (isBreak) return isCompleted ? 1.0 : 0.0;
    if (studentIds.isEmpty) return isCompleted ? 1.0 : 0.0;
    return (completedStudentIds.length / studentIds.length).clamp(0.0, 1.0);
  }

  factory ScheduledActivityModel.fromMap(Map<String, dynamic> map, String id) {
    final rawStudentIds = (map['studentIds'] as List<dynamic>?) ?? const [];
    final rawCompletedIds =
        (map['completedStudentIds'] as List<dynamic>?) ?? const [];
    final rawStudentNames =
        (map['studentNames'] as Map<String, dynamic>?) ?? const {};
    final categoryId =
        (map['categoryId'] as String?) ?? ActivityCategories.custom;

    return ScheduledActivityModel(
      id: id,
      userId: (map['userId'] as String?) ?? '',
      sessionId: (map['sessionId'] as String?) ?? '',
      sessionTitle: (map['sessionTitle'] as String?) ?? '',
      sessionType: SessionType.fromValue(map['sessionType'] as String?),
      dateKey: (map['dateKey'] as String?) ?? DateTimeUtils.todayDateKey(),
      orderIndex: (map['orderIndex'] as num?)?.toInt() ?? 0,
      isBreak: (map['isBreak'] as bool?) ?? false,
      categoryId: categoryId,
      categoryName:
          (map['categoryName'] as String?) ??
          ActivityCategories.byId(categoryId).name,
      title: (map['title'] as String?) ?? '',
      notes: (map['notes'] as String?) ?? '',
      startMinutes: (map['startMinutes'] as num?)?.toInt() ?? 540,
      endMinutes: (map['endMinutes'] as num?)?.toInt() ?? 550,
      durationMinutes: (map['durationMinutes'] as num?)?.toInt() ?? 10,
      studentIds: rawStudentIds.map((e) => e.toString()).toList(),
      studentNames: rawStudentNames.map(
        (key, value) => MapEntry(key, value.toString()),
      ),
      completedStudentIds: rawCompletedIds.map((e) => e.toString()).toList(),
      isCompleted: (map['isCompleted'] as bool?) ?? false,
      completedAt: _parseOptionalDate(map['completedAt']),
      createdAt: _parseDate(map['createdAt']),
      updatedAt: _parseDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'sessionId': sessionId,
      'sessionTitle': sessionTitle,
      'sessionType': sessionType.value,
      'dateKey': dateKey,
      'orderIndex': orderIndex,
      'isBreak': isBreak,
      'categoryId': categoryId,
      'categoryName': categoryName,
      'title': title,
      'notes': notes,
      'startMinutes': startMinutes,
      'endMinutes': endMinutes,
      'durationMinutes': durationMinutes,
      'studentIds': studentIds,
      'studentNames': studentNames,
      'completedStudentIds': completedStudentIds,
      'isCompleted': isCompleted,
      'completedAt': completedAt != null
          ? Timestamp.fromDate(completedAt!)
          : null,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  ScheduledActivityModel copyWith({
    String? sessionId,
    String? sessionTitle,
    SessionType? sessionType,
    String? dateKey,
    int? orderIndex,
    bool? isBreak,
    String? categoryId,
    String? categoryName,
    String? title,
    String? notes,
    int? startMinutes,
    int? endMinutes,
    int? durationMinutes,
    List<String>? studentIds,
    Map<String, String>? studentNames,
    List<String>? completedStudentIds,
    bool? isCompleted,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? updatedAt,
  }) {
    return ScheduledActivityModel(
      id: id,
      userId: userId,
      sessionId: sessionId ?? this.sessionId,
      sessionTitle: sessionTitle ?? this.sessionTitle,
      sessionType: sessionType ?? this.sessionType,
      dateKey: dateKey ?? this.dateKey,
      orderIndex: orderIndex ?? this.orderIndex,
      isBreak: isBreak ?? this.isBreak,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      studentIds: studentIds ?? this.studentIds,
      studentNames: studentNames ?? this.studentNames,
      completedStudentIds: completedStudentIds ?? this.completedStudentIds,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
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

  static DateTime? _parseOptionalDate(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }
}
