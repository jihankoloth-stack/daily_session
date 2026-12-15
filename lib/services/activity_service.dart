import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/models/assignment_model.dart';
import 'package:mini_project/models/completion_record_model.dart';
import 'package:mini_project/models/scheduled_activity_model.dart';
import 'package:mini_project/models/session_model.dart';
import 'package:mini_project/models/student_model.dart';
import 'package:mini_project/services/firestore_service.dart';

class ActivityService {
  final FirestoreService _firestore;

  ActivityService({FirestoreService? firestoreService})
    : _firestore = firestoreService ?? FirestoreService();

  CollectionReference<Map<String, dynamic>> get _sessionsRef =>
      _firestore.collection(AppConstants.sessionsCollection);

  CollectionReference<Map<String, dynamic>> get _activitiesRef =>
      _firestore.collection(AppConstants.activitiesCollection);

  CollectionReference<Map<String, dynamic>> get _assignmentsRef =>
      _firestore.collection(AppConstants.assignmentsCollection);

  CollectionReference<Map<String, dynamic>> get _completionRef =>
      _firestore.collection(AppConstants.completionRecordsCollection);

  Stream<List<ScheduledActivityModel>> watchCategoryActivities(
    String userId,
    String categoryId,
  ) {
    return _activitiesRef
        .where('userId', isEqualTo: userId)
        .where('categoryId', isEqualTo: categoryId)
        .snapshots()
        .map((snapshot) {
          final items = snapshot.docs
              .map((doc) => ScheduledActivityModel.fromMap(doc.data(), doc.id))
              .toList();
          items.sort((a, b) {
            final dateCmp = b.dateKey.compareTo(a.dateKey);
            if (dateCmp != 0) return dateCmp;
            return a.startMinutes.compareTo(b.startMinutes);
          });
          return items;
        });
  }

  /// Toggles completion for a single student inside an activity, updating
  /// `activities`, `assignments`, `completion_records`, and parent `sessions` count.
  Future<void> toggleStudentCompletion({
    required ScheduledActivityModel activity,
    required String studentId,
    required bool isCompleted,
  }) async {
    final now = DateTime.now();
    final updatedCompletedIds = Set<String>.from(activity.completedStudentIds);
    if (isCompleted) {
      updatedCompletedIds.add(studentId);
    } else {
      updatedCompletedIds.remove(studentId);
    }

    final allStudentsDone = activity.studentIds.isNotEmpty &&
        updatedCompletedIds.length >= activity.studentIds.length;

    final operations = <void Function(WriteBatch)>[
      (batch) => batch.update(_activitiesRef.doc(activity.id), {
        'completedStudentIds': updatedCompletedIds.toList(),
        'isCompleted': allStudentsDone,
        'completedAt': allStudentsDone ? Timestamp.fromDate(now) : null,
        'updatedAt': Timestamp.fromDate(now),
      }),
    ];

    final assignId = AssignmentModel.buildId(
      activity.sessionId,
      activity.id,
      studentId,
    );
    operations.add(
      (batch) => batch.set(
        _assignmentsRef.doc(assignId),
        {
          'id': assignId,
          'userId': activity.userId,
          'sessionId': activity.sessionId,
          'activityId': activity.id,
          'studentId': studentId,
          'studentName': activity.studentNames[studentId] ?? 'Student',
          'categoryId': activity.categoryId,
          'activityTitle': activity.title,
          'dateKey': activity.dateKey,
          'startMinutes': activity.startMinutes,
          'endMinutes': activity.endMinutes,
          'status': isCompleted ? 'completed' : 'pending',
          'completedAt': isCompleted ? Timestamp.fromDate(now) : null,
          'createdAt': Timestamp.fromDate(now),
        },
        SetOptions(merge: true),
      ),
    );

    final compId = CompletionRecordModel.buildId(activity.id, studentId);
    operations.add(
      (batch) => batch.set(
        _completionRef.doc(compId),
        CompletionRecordModel(
          id: compId,
          userId: activity.userId,
          sessionId: activity.sessionId,
          sessionTitle: activity.sessionTitle,
          activityId: activity.id,
          activityTitle: activity.title,
          categoryId: activity.categoryId,
          studentId: studentId,
          studentName: activity.studentNames[studentId] ?? 'Student',
          dateKey: activity.dateKey,
          status: isCompleted ? 'completed' : 'pending',
          completedAt: isCompleted ? now : null,
          updatedAt: now,
        ).toMap(),
      ),
    );

    await _firestore.commitOperations(operations);
    await _recalculateSessionCompletion(activity.userId, activity.sessionId);
  }

  /// Toggles an entire activity (all assigned students or unassigned activity).
  Future<void> toggleActivityCompletion({
    required ScheduledActivityModel activity,
    required bool isCompleted,
  }) async {
    final now = DateTime.now();
    final completedIds = isCompleted
        ? List<String>.from(activity.studentIds)
        : <String>[];

    final operations = <void Function(WriteBatch)>[
      (batch) => batch.update(_activitiesRef.doc(activity.id), {
        'completedStudentIds': completedIds,
        'isCompleted': isCompleted,
        'completedAt': isCompleted ? Timestamp.fromDate(now) : null,
        'updatedAt': Timestamp.fromDate(now),
      }),
    ];

    if (activity.studentIds.isEmpty) {
      final compId = CompletionRecordModel.buildId(activity.id, '');
      operations.add(
        (batch) => batch.set(
          _completionRef.doc(compId),
          CompletionRecordModel(
            id: compId,
            userId: activity.userId,
            sessionId: activity.sessionId,
            sessionTitle: activity.sessionTitle,
            activityId: activity.id,
            activityTitle: activity.title,
            categoryId: activity.categoryId,
            studentId: '',
            studentName: 'Unassigned',
            dateKey: activity.dateKey,
            status: isCompleted ? 'completed' : 'pending',
            completedAt: isCompleted ? now : null,
            updatedAt: now,
          ).toMap(),
        ),
      );
    } else {
      for (final studentId in activity.studentIds) {
        final assignId = AssignmentModel.buildId(
          activity.sessionId,
          activity.id,
          studentId,
        );
        operations.add(
          (batch) => batch.set(
            _assignmentsRef.doc(assignId),
            {
              'status': isCompleted ? 'completed' : 'pending',
              'completedAt': isCompleted ? Timestamp.fromDate(now) : null,
            },
            SetOptions(merge: true),
          ),
        );
        final compId = CompletionRecordModel.buildId(activity.id, studentId);
        operations.add(
          (batch) => batch.set(
            _completionRef.doc(compId),
            CompletionRecordModel(
              id: compId,
              userId: activity.userId,
              sessionId: activity.sessionId,
              sessionTitle: activity.sessionTitle,
              activityId: activity.id,
              activityTitle: activity.title,
              categoryId: activity.categoryId,
              studentId: studentId,
              studentName: activity.studentNames[studentId] ?? 'Student',
              dateKey: activity.dateKey,
              status: isCompleted ? 'completed' : 'pending',
              completedAt: isCompleted ? now : null,
              updatedAt: now,
            ).toMap(),
          ),
        );
      }
    }

    await _firestore.commitOperations(operations);
    await _recalculateSessionCompletion(activity.userId, activity.sessionId);
  }

  /// Creates an activity from a Category screen, attaching it to an existing
  /// session on [date] or creating a new session for that date.
  Future<void> createCategoryActivity({
    required String userId,
    required String categoryId,
    required String title,
    required DateTime date,
    required int startMinutes,
    required int durationMinutes,
    required List<StudentModel> students,
    String notes = '',
    SessionModel? targetSession,
  }) async {
    final now = DateTime.now();
    final dateKey = DateTimeUtils.toDateKey(date);
    final endMinutes = startMinutes + durationMinutes;
    final categoryInfo = ActivityCategories.byId(categoryId);

    late SessionModel session;
    if (targetSession != null) {
      session = targetSession.copyWith(
        startMinutes: startMinutes < targetSession.startMinutes
            ? startMinutes
            : targetSession.startMinutes,
        endMinutes: endMinutes > targetSession.endMinutes
            ? endMinutes
            : targetSession.endMinutes,
        totalActivities: targetSession.totalActivities + 1,
        updatedAt: now,
      );
    } else {
      final sessionId = _firestore.newId(AppConstants.sessionsCollection);
      session = SessionModel(
        id: sessionId,
        userId: userId,
        title: '${categoryInfo.name} Session',
        sessionType: SessionType.custom,
        dateKey: dateKey,
        date: date,
        startMinutes: startMinutes,
        endMinutes: endMinutes,
        description: 'Created from ${categoryInfo.name}',
        status: SessionStatus.scheduled,
        schedulingMode: SchedulingMode.manual,
        totalActivities: 1,
        completedActivities: 0,
        createdAt: now,
        updatedAt: now,
      );
    }

    final activityId = _firestore.newId(AppConstants.activitiesCollection);
    final studentIds = students.map((s) => s.id).toList();
    final studentNames = {for (final s in students) s.id: s.name};

    final activity = ScheduledActivityModel(
      id: activityId,
      userId: userId,
      sessionId: session.id,
      sessionTitle: session.title,
      sessionType: session.sessionType,
      dateKey: dateKey,
      orderIndex: session.totalActivities,
      isBreak: false,
      categoryId: categoryId,
      categoryName: categoryInfo.name,
      title: title.trim(),
      notes: notes.trim(),
      startMinutes: startMinutes,
      endMinutes: endMinutes,
      durationMinutes: durationMinutes,
      studentIds: studentIds,
      studentNames: studentNames,
      completedStudentIds: const [],
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
    );

    final operations = <void Function(WriteBatch)>[
      (batch) => batch.set(_sessionsRef.doc(session.id), session.toMap()),
      (batch) => batch.set(_activitiesRef.doc(activity.id), activity.toMap()),
    ];

    for (final student in students) {
      final assignId = AssignmentModel.buildId(
        session.id,
        activity.id,
        student.id,
      );
      operations.add(
        (batch) => batch.set(
          _assignmentsRef.doc(assignId),
          AssignmentModel(
            id: assignId,
            userId: userId,
            sessionId: session.id,
            activityId: activity.id,
            studentId: student.id,
            studentName: student.name,
            categoryId: categoryId,
            activityTitle: activity.title,
            dateKey: dateKey,
            startMinutes: startMinutes,
            endMinutes: endMinutes,
            status: 'pending',
            createdAt: now,
          ).toMap(),
        ),
      );
      final compId = CompletionRecordModel.buildId(activity.id, student.id);
      operations.add(
        (batch) => batch.set(
          _completionRef.doc(compId),
          CompletionRecordModel(
            id: compId,
            userId: userId,
            sessionId: session.id,
            sessionTitle: session.title,
            activityId: activity.id,
            activityTitle: activity.title,
            categoryId: categoryId,
            studentId: student.id,
            studentName: student.name,
            dateKey: dateKey,
            status: 'pending',
            updatedAt: now,
          ).toMap(),
        ),
      );
    }

    await _firestore.commitOperations(operations);
  }

  /// Updates an activity's title, notes, time, or assigned students.
  Future<void> updateActivityDetails({
    required ScheduledActivityModel activity,
    required String title,
    required String notes,
    required int startMinutes,
    required int durationMinutes,
    required List<StudentModel> students,
  }) async {
    final now = DateTime.now();
    final endMinutes = startMinutes + durationMinutes;
    final studentIds = students.map((s) => s.id).toList();
    final studentNames = {for (final s in students) s.id: s.name};
    final keptCompleted = activity.completedStudentIds
        .where((id) => studentIds.contains(id))
        .toList();
    final isCompleted =
        studentIds.isNotEmpty && keptCompleted.length == studentIds.length;

    final updated = activity.copyWith(
      title: title.trim(),
      notes: notes.trim(),
      startMinutes: startMinutes,
      endMinutes: endMinutes,
      durationMinutes: durationMinutes,
      studentIds: studentIds,
      studentNames: studentNames,
      completedStudentIds: keptCompleted,
      isCompleted: isCompleted,
      updatedAt: now,
    );

    final operations = <void Function(WriteBatch)>[
      (batch) => batch.set(_activitiesRef.doc(updated.id), updated.toMap()),
    ];

    final oldAssigns = await _assignmentsRef
        .where('userId', isEqualTo: activity.userId)
        .where('activityId', isEqualTo: activity.id)
        .get();
    for (final doc in oldAssigns.docs) {
      operations.add((batch) => batch.delete(doc.reference));
    }

    final oldCompletions = await _completionRef
        .where('userId', isEqualTo: activity.userId)
        .where('activityId', isEqualTo: activity.id)
        .get();
    for (final doc in oldCompletions.docs) {
      operations.add((batch) => batch.delete(doc.reference));
    }

    for (final student in students) {
      final done = keptCompleted.contains(student.id);
      final assignId = AssignmentModel.buildId(
        activity.sessionId,
        activity.id,
        student.id,
      );
      operations.add(
        (batch) => batch.set(
          _assignmentsRef.doc(assignId),
          AssignmentModel(
            id: assignId,
            userId: activity.userId,
            sessionId: activity.sessionId,
            activityId: activity.id,
            studentId: student.id,
            studentName: student.name,
            categoryId: activity.categoryId,
            activityTitle: updated.title,
            dateKey: activity.dateKey,
            startMinutes: startMinutes,
            endMinutes: endMinutes,
            status: done ? 'completed' : 'pending',
            completedAt: done ? now : null,
            createdAt: now,
          ).toMap(),
        ),
      );
      final compId = CompletionRecordModel.buildId(activity.id, student.id);
      operations.add(
        (batch) => batch.set(
          _completionRef.doc(compId),
          CompletionRecordModel(
            id: compId,
            userId: activity.userId,
            sessionId: activity.sessionId,
            sessionTitle: activity.sessionTitle,
            activityId: activity.id,
            activityTitle: updated.title,
            categoryId: activity.categoryId,
            studentId: student.id,
            studentName: student.name,
            dateKey: activity.dateKey,
            status: done ? 'completed' : 'pending',
            completedAt: done ? now : null,
            updatedAt: now,
          ).toMap(),
        ),
      );
    }

    await _firestore.commitOperations(operations);
    await _recalculateSessionCompletion(activity.userId, activity.sessionId);
  }

  /// Deletes a single activity and its related assignments/completion records.
  Future<void> deleteActivity(ScheduledActivityModel activity) async {
    final operations = <void Function(WriteBatch)>[
      (batch) => batch.delete(_activitiesRef.doc(activity.id)),
    ];

    final oldAssigns = await _assignmentsRef
        .where('userId', isEqualTo: activity.userId)
        .where('activityId', isEqualTo: activity.id)
        .get();
    for (final doc in oldAssigns.docs) {
      operations.add((batch) => batch.delete(doc.reference));
    }

    final oldCompletions = await _completionRef
        .where('userId', isEqualTo: activity.userId)
        .where('activityId', isEqualTo: activity.id)
        .get();
    for (final doc in oldCompletions.docs) {
      operations.add((batch) => batch.delete(doc.reference));
    }

    await _firestore.commitOperations(operations);
    await _recalculateSessionCompletion(activity.userId, activity.sessionId);
  }

  Future<void> _recalculateSessionCompletion(
    String userId,
    String sessionId,
  ) async {
    if (sessionId.isEmpty) return;
    final sessionDoc = await _sessionsRef.doc(sessionId).get();
    if (!sessionDoc.exists || sessionDoc.data() == null) return;

    final activitiesSnap = await _activitiesRef
        .where('userId', isEqualTo: userId)
        .where('sessionId', isEqualTo: sessionId)
        .get();

    var total = 0;
    var completed = 0;
    for (final doc in activitiesSnap.docs) {
      final data = doc.data();
      final isBreak = (data['isBreak'] as bool?) ?? false;
      if (isBreak) continue;
      total++;
      if ((data['isCompleted'] as bool?) ?? false) {
        completed++;
      }
    }

    final currentStatus = SessionStatus.fromValue(
      sessionDoc.data()!['status'] as String?,
    );
    var nextStatus = currentStatus;
    if (currentStatus != SessionStatus.cancelled) {
      if (total > 0 && completed == total) {
        nextStatus = SessionStatus.completed;
      } else if (completed > 0) {
        nextStatus = SessionStatus.inProgress;
      } else {
        nextStatus = SessionStatus.scheduled;
      }
    }

    await _sessionsRef.doc(sessionId).update({
      'totalActivities': total,
      'completedActivities': completed,
      'status': nextStatus.value,
      'updatedAt': Timestamp.now(),
    });
  }
}
