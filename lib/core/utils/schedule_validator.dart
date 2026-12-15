import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/models/scheduled_activity_model.dart';

class ScheduledActivityDraft {
  final String id;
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

  const ScheduledActivityDraft({
    required this.id,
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
  });

  factory ScheduledActivityDraft.fromModel(ScheduledActivityModel model) {
    return ScheduledActivityDraft(
      id: model.id,
      isBreak: model.isBreak,
      categoryId: model.categoryId,
      categoryName: model.categoryName,
      title: model.title,
      notes: model.notes,
      startMinutes: model.startMinutes,
      endMinutes: model.endMinutes,
      durationMinutes: model.durationMinutes,
      studentIds: List<String>.from(model.studentIds),
      studentNames: Map<String, String>.from(model.studentNames),
      completedStudentIds: List<String>.from(model.completedStudentIds),
      isCompleted: model.isCompleted,
    );
  }

  ScheduledActivityDraft copyWith({
    String? id,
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
  }) {
    return ScheduledActivityDraft(
      id: id ?? this.id,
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
    );
  }
}

class StudentConflict {
  final String studentId;
  final String studentName;
  final String activityTitle;
  final String conflictingActivityTitle;
  final String conflictingSessionTitle;
  final int startMinutes;
  final int endMinutes;

  const StudentConflict({
    required this.studentId,
    required this.studentName,
    required this.activityTitle,
    required this.conflictingActivityTitle,
    required this.conflictingSessionTitle,
    required this.startMinutes,
    required this.endMinutes,
  });

  String get message =>
      '$studentName has an overlapping schedule with "$conflictingActivityTitle" '
      'in "$conflictingSessionTitle" '
      '(${DateTimeUtils.formatTimeRange(startMinutes, endMinutes)}).';
}

class ScheduleValidationResult {
  final List<String> errors;
  final List<StudentConflict> conflicts;

  const ScheduleValidationResult({
    this.errors = const [],
    this.conflicts = const [],
  });

  bool get isValid => errors.isEmpty && conflicts.isEmpty;

  List<String> get allMessages => [
    ...errors,
    ...conflicts.map((c) => c.message),
  ];
}

class ScheduleValidator {
  ScheduleValidator._();

  /// Returns true if [startA, endA) overlaps with [startB, endB).
  static bool intervalsOverlap(int startA, int endA, int startB, int endB) {
    return startA < endB && startB < endA;
  }

  /// Automatically recalculates sequential time slots starting from [sessionStartMinutes].
  static List<ScheduledActivityDraft> recalculateAutomaticSlots({
    required int sessionStartMinutes,
    required List<ScheduledActivityDraft> items,
  }) {
    var cursor = sessionStartMinutes;
    final updated = <ScheduledActivityDraft>[];
    for (final item in items) {
      final duration = item.durationMinutes > 0 ? item.durationMinutes : 5;
      final end = cursor + duration;
      updated.add(
        item.copyWith(
          startMinutes: cursor,
          endMinutes: end,
          durationMinutes: duration,
        ),
      );
      cursor = end;
    }
    return updated;
  }

  /// Calculates the suggested start time for the next activity.
  static int nextSuggestedStartMinutes({
    required int sessionStartMinutes,
    required List<ScheduledActivityDraft> existingItems,
  }) {
    if (existingItems.isEmpty) return sessionStartMinutes;
    var latestEnd = sessionStartMinutes;
    for (final item in existingItems) {
      if (item.endMinutes > latestEnd) {
        latestEnd = item.endMinutes;
      }
    }
    return latestEnd;
  }

  /// Checks whether assigning [studentId] to [startMinutes, endMinutes)
  /// conflicts with any existing activities on the same day or in the current draft.
  static List<StudentConflict> findStudentConflicts({
    required String studentId,
    required String studentName,
    required String activityId,
    required String activityTitle,
    required int startMinutes,
    required int endMinutes,
    required List<ScheduledActivityDraft> currentSessionDrafts,
    required List<ScheduledActivityModel> existingDayActivities,
    required String? editingSessionId,
  }) {
    final conflicts = <StudentConflict>[];

    for (final draft in currentSessionDrafts) {
      if (draft.id == activityId || draft.isBreak) continue;
      if (!draft.studentIds.contains(studentId)) continue;
      if (intervalsOverlap(
        startMinutes,
        endMinutes,
        draft.startMinutes,
        draft.endMinutes,
      )) {
        conflicts.add(
          StudentConflict(
            studentId: studentId,
            studentName: studentName,
            activityTitle: activityTitle,
            conflictingActivityTitle: draft.title,
            conflictingSessionTitle: 'Current Session',
            startMinutes: draft.startMinutes,
            endMinutes: draft.endMinutes,
          ),
        );
      }
    }

    for (final existing in existingDayActivities) {
      if (editingSessionId != null && existing.sessionId == editingSessionId) {
        continue;
      }
      if (existing.isBreak) continue;
      if (!existing.studentIds.contains(studentId)) continue;
      if (intervalsOverlap(
        startMinutes,
        endMinutes,
        existing.startMinutes,
        existing.endMinutes,
      )) {
        conflicts.add(
          StudentConflict(
            studentId: studentId,
            studentName: studentName,
            activityTitle: activityTitle,
            conflictingActivityTitle: existing.title,
            conflictingSessionTitle: existing.sessionTitle.isEmpty
                ? 'Another Session'
                : existing.sessionTitle,
            startMinutes: existing.startMinutes,
            endMinutes: existing.endMinutes,
          ),
        );
      }
    }

    return conflicts;
  }

  /// Runs complete validation for a session and its scheduled activities.
  static ScheduleValidationResult validateSessionSchedule({
    required String sessionTitle,
    required int sessionStartMinutes,
    required int sessionEndMinutes,
    required List<ScheduledActivityDraft> activities,
    required List<ScheduledActivityModel> existingDayActivities,
    required String? editingSessionId,
  }) {
    final errors = <String>[];
    final conflicts = <StudentConflict>[];

    if (sessionTitle.trim().isEmpty) {
      errors.add('Session title is required.');
    }

    if (sessionEndMinutes <= sessionStartMinutes) {
      errors.add('Session end time must be after session start time.');
    }

    if (activities.isEmpty) {
      errors.add('Add at least one activity to save the schedule.');
    }

    for (var i = 0; i < activities.length; i++) {
      final a = activities[i];
      final label = a.title.trim().isEmpty ? 'Activity ${i + 1}' : a.title.trim();

      if (a.title.trim().isEmpty) {
        errors.add('Activity ${i + 1} must have a title.');
      }

      if (a.endMinutes <= a.startMinutes) {
        errors.add('"$label": end time must be after start time.');
      }

      if (a.startMinutes < sessionStartMinutes ||
          a.endMinutes > sessionEndMinutes) {
        errors.add(
          '"$label" (${DateTimeUtils.formatTimeRange(a.startMinutes, a.endMinutes)}) '
          'must stay within session time '
          '(${DateTimeUtils.formatTimeRange(sessionStartMinutes, sessionEndMinutes)}).',
        );
      }

      // Prevent duplicate student IDs inside the same activity
      final uniqueIds = a.studentIds.toSet();
      if (uniqueIds.length != a.studentIds.length) {
        errors.add('"$label" contains duplicate student assignments.');
      }

      // Check overlapping activity time slots within the same session
      for (var j = i + 1; j < activities.length; j++) {
        final b = activities[j];
        final labelB =
            b.title.trim().isEmpty ? 'Activity ${j + 1}' : b.title.trim();
        if (intervalsOverlap(
          a.startMinutes,
          a.endMinutes,
          b.startMinutes,
          b.endMinutes,
        )) {
          errors.add(
            'Time overlap between "$label" '
            '(${DateTimeUtils.formatTimeRange(a.startMinutes, a.endMinutes)}) '
            'and "$labelB" '
            '(${DateTimeUtils.formatTimeRange(b.startMinutes, b.endMinutes)}).',
          );
        }
      }

      // Check student conflicts across same-session & same-day other sessions
      if (!a.isBreak) {
        for (final studentId in uniqueIds) {
          final studentName = a.studentNames[studentId] ?? 'Student';
          final found = findStudentConflicts(
            studentId: studentId,
            studentName: studentName,
            activityId: a.id,
            activityTitle: label,
            startMinutes: a.startMinutes,
            endMinutes: a.endMinutes,
            currentSessionDrafts: activities,
            existingDayActivities: existingDayActivities,
            editingSessionId: editingSessionId,
          );
          for (final conflict in found) {
            final alreadyReported = conflicts.any(
              (c) =>
                  c.studentId == conflict.studentId &&
                  c.conflictingActivityTitle ==
                      conflict.conflictingActivityTitle &&
                  c.startMinutes == conflict.startMinutes,
            );
            if (!alreadyReported) {
              conflicts.add(conflict);
            }
          }
        }
      }
    }

    return ScheduleValidationResult(errors: errors, conflicts: conflicts);
  }
}
