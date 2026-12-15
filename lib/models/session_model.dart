import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';

class SessionModel {
  final String id;
  final String userId;
  final String title;
  final SessionType sessionType;
  final String dateKey;
  final DateTime date;
  final int startMinutes;
  final int endMinutes;
  final String description;
  final String? discussionTopic;
  final SessionStatus status;
  final SchedulingMode schedulingMode;
  final int totalActivities;
  final int completedActivities;
  final DateTime createdAt;
  final DateTime updatedAt;

  const SessionModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.sessionType,
    required this.dateKey,
    required this.date,
    required this.startMinutes,
    required this.endMinutes,
    this.description = '',
    this.discussionTopic,
    this.status = SessionStatus.scheduled,
    this.schedulingMode = SchedulingMode.automatic,
    this.totalActivities = 0,
    this.completedActivities = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  double get completionRatio =>
      totalActivities == 0 ? 0.0 : (completedActivities / totalActivities).clamp(0.0, 1.0);

  int get completionPercentage => (completionRatio * 100).round();

  factory SessionModel.fromMap(Map<String, dynamic> map, String id) {
    final dateKey = (map['dateKey'] as String?) ?? DateTimeUtils.todayDateKey();
    return SessionModel(
      id: id,
      userId: (map['userId'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      sessionType: SessionType.fromValue(map['sessionType'] as String?),
      dateKey: dateKey,
      date: _parseDate(map['date'], dateKey),
      startMinutes: (map['startMinutes'] as num?)?.toInt() ?? 540,
      endMinutes: (map['endMinutes'] as num?)?.toInt() ?? 630,
      description: (map['description'] as String?) ?? '',
      discussionTopic: map['discussionTopic'] as String?,
      status: SessionStatus.fromValue(map['status'] as String?),
      schedulingMode: SchedulingMode.fromValue(
        map['schedulingMode'] as String?,
      ),
      totalActivities: (map['totalActivities'] as num?)?.toInt() ?? 0,
      completedActivities: (map['completedActivities'] as num?)?.toInt() ?? 0,
      createdAt: _parseDate(map['createdAt'], dateKey),
      updatedAt: _parseDate(map['updatedAt'], dateKey),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'title': title,
      'sessionType': sessionType.value,
      'dateKey': dateKey,
      'date': Timestamp.fromDate(DateTime(date.year, date.month, date.day)),
      'startMinutes': startMinutes,
      'endMinutes': endMinutes,
      'description': description,
      'discussionTopic': discussionTopic,
      'status': status.value,
      'schedulingMode': schedulingMode.value,
      'totalActivities': totalActivities,
      'completedActivities': completedActivities,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  SessionModel copyWith({
    String? title,
    SessionType? sessionType,
    String? dateKey,
    DateTime? date,
    int? startMinutes,
    int? endMinutes,
    String? description,
    String? discussionTopic,
    SessionStatus? status,
    SchedulingMode? schedulingMode,
    int? totalActivities,
    int? completedActivities,
    DateTime? updatedAt,
  }) {
    return SessionModel(
      id: id,
      userId: userId,
      title: title ?? this.title,
      sessionType: sessionType ?? this.sessionType,
      dateKey: dateKey ?? this.dateKey,
      date: date ?? this.date,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      description: description ?? this.description,
      discussionTopic: discussionTopic ?? this.discussionTopic,
      status: status ?? this.status,
      schedulingMode: schedulingMode ?? this.schedulingMode,
      totalActivities: totalActivities ?? this.totalActivities,
      completedActivities: completedActivities ?? this.completedActivities,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static DateTime _parseDate(dynamic value, String fallbackDateKey) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) {
      return DateTime.tryParse(value) ??
          DateTimeUtils.fromDateKey(fallbackDateKey);
    }
    return DateTimeUtils.fromDateKey(fallbackDateKey);
  }
}
