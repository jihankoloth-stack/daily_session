import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/utils/schedule_validator.dart';
import 'package:mini_project/models/assignment_model.dart';
import 'package:mini_project/models/completion_record_model.dart';
import 'package:mini_project/models/scheduled_activity_model.dart';
import 'package:mini_project/models/session_model.dart';
import 'package:mini_project/services/firestore_service.dart';

class SessionService {
  final FirestoreService _firestore;

  SessionService({FirestoreService? firestoreService})
    : _firestore = firestoreService ?? FirestoreService();

  CollectionReference<Map<String, dynamic>> get _sessionsRef =>
      _firestore.collection(AppConstants.sessionsCollection);

  CollectionReference<Map<String, dynamic>> get _activitiesRef =>
      _firestore.collection(AppConstants.activitiesCollection);

  CollectionReference<Map<String, dynamic>> get _assignmentsRef =>
      _firestore.collection(AppConstants.assignmentsCollection);

  CollectionReference<Map<String, dynamic>> get _completionRef =>
      _firestore.collection(AppConstants.completionRecordsCollection);

  String newSessionId() => _firestore.newId(AppConstants.sessionsCollection);

  String newActivityId() => _firestore.newId(AppConstants.activitiesCollection);

  Stream<List<SessionModel>> watchSessions(String userId) {
    return _sessionsRef.where('userId', isEqualTo: userId).snapshots().map((
      snapshot,
    ) {
      final items = snapshot.docs
          .map((doc) => SessionModel.fromMap(doc.data(), doc.id))
          .toList();
      items.sort((a, b) {
        final dateCmp = b.dateKey.compareTo(a.dateKey);
        if (dateCmp != 0) return dateCmp;
        return a.startMinutes.compareTo(b.startMinutes);
      });
      return items;
    });
  }

  Stream<List<ScheduledActivityModel>> watchAllActivities(String userId) {
    return _activitiesRef.where('userId', isEqualTo: userId).snapshots().map((
      snapshot,
    ) {
      final items = snapshot.docs
          .map((doc) => ScheduledActivityModel.fromMap(doc.data(), doc.id))
          .toList();
      items.sort((a, b) {
        final dateCmp = a.dateKey.compareTo(b.dateKey);
        if (dateCmp != 0) return dateCmp;
        final startCmp = a.startMinutes.compareTo(b.startMinutes);
        if (startCmp != 0) return startCmp;
        return a.orderIndex.compareTo(b.orderIndex);
      });
      return items;
    });
  }

  Stream<List<ScheduledActivityModel>> watchSessionActivities(
    String userId,
    String sessionId,
  ) {
    return _activitiesRef
        .where('userId', isEqualTo: userId)
        .where('sessionId', isEqualTo: sessionId)
        .snapshots()
        .map((snapshot) {
          final items = snapshot.docs
              .map((doc) => ScheduledActivityModel.fromMap(doc.data(), doc.id))
              .toList();
          items.sort((a, b) {
            final startCmp = a.startMinutes.compareTo(b.startMinutes);
            if (startCmp != 0) return startCmp;
            return a.orderIndex.compareTo(b.orderIndex);
          });
          return items;
        });
  }

  Future<List<ScheduledActivityModel>> getActivitiesForDate(
    String userId,
    String dateKey,
  ) async {
    final snapshot = await _activitiesRef
        .where('userId', isEqualTo: userId)
        .where('dateKey', isEqualTo: dateKey)
        .get();
    return snapshot.docs
        .map((doc) => ScheduledActivityModel.fromMap(doc.data(), doc.id))
        .toList();
  }

  /// Atomically creates or updates a session together with its scheduled
  /// activities, student assignments, and completion tracking records.
  Future<SessionModel> saveSessionWithSchedule({
    required SessionModel session,
    required List<ScheduledActivityDraft> drafts,
    required bool isEditing,
  }) async {
    final now = DateTime.now();
    final operations = <void Function(WriteBatch)>[];

    // If editing, clean up obsolete activities/assignments/completion records
    if (isEditing) {
      final existingActivitiesSnap = await _activitiesRef
          .where('userId', isEqualTo: session.userId)
          .where('sessionId', isEqualTo: session.id)
          .get();

      final existingAssignmentsSnap = await _assignmentsRef
          .where('userId', isEqualTo: session.userId)
          .where('sessionId', isEqualTo: session.id)
          .get();

      final existingCompletionsSnap = await _completionRef
          .where('userId', isEqualTo: session.userId)
          .where('sessionId', isEqualTo: session.id)
          .get();

      final draftIds = drafts.map((d) => d.id).toSet();

      for (final doc in existingActivitiesSnap.docs) {
        if (!draftIds.contains(doc.id)) {
          operations.add((batch) => batch.delete(doc.reference));
        }
      }

      // Rebuild assignments cleanly so removed students/activities never leave stale docs
      for (final doc in existingAssignmentsSnap.docs) {
        operations.add((batch) => batch.delete(doc.reference));
      }

      // Rebuild completion records cleanly while preserving status from drafts
      for (final doc in existingCompletionsSnap.docs) {
        operations.add((batch) => batch.delete(doc.reference));
      }
    }

    var nonBreakTotal = 0;
    var nonBreakCompleted = 0;

    for (var i = 0; i < drafts.length; i++) {
      final draft = drafts[i];
      final uniqueStudentIds = draft.studentIds.toSet().toList();
      final validCompletedStudentIds = draft.completedStudentIds
          .where((id) => uniqueStudentIds.contains(id))
          .toSet()
          .toList();

      final isCompleted = draft.isBreak
          ? draft.isCompleted
          : (uniqueStudentIds.isNotEmpty
                ? validCompletedStudentIds.length == uniqueStudentIds.length
                : draft.isCompleted);

      if (!draft.isBreak) {
        nonBreakTotal++;
        if (isCompleted) nonBreakCompleted++;
      }

      final activity = ScheduledActivityModel(
        id: draft.id,
        userId: session.userId,
        sessionId: session.id,
        sessionTitle: session.title,
        sessionType: session.sessionType,
        dateKey: session.dateKey,
        orderIndex: i,
        isBreak: draft.isBreak,
        categoryId: draft.categoryId,
        categoryName: draft.categoryName,
        title: draft.title.trim(),
        notes: draft.notes.trim(),
        startMinutes: draft.startMinutes,
        endMinutes: draft.endMinutes,
        durationMinutes: draft.durationMinutes,
        studentIds: uniqueStudentIds,
        studentNames: draft.studentNames,
        completedStudentIds: validCompletedStudentIds,
        isCompleted: isCompleted,
        completedAt: isCompleted ? now : null,
        createdAt: now,
        updatedAt: now,
      );

      operations.add(
        (batch) => batch.set(_activitiesRef.doc(activity.id), activity.toMap()),
      );

      if (!draft.isBreak) {
        if (uniqueStudentIds.isEmpty) {
          final compId = CompletionRecordModel.buildId(activity.id, '');
          final record = CompletionRecordModel(
            id: compId,
            userId: session.userId,
            sessionId: session.id,
            sessionTitle: session.title,
            activityId: activity.id,
            activityTitle: activity.title,
            categoryId: activity.categoryId,
            studentId: '',
            studentName: 'Unassigned',
            dateKey: session.dateKey,
            status: isCompleted ? 'completed' : 'pending',
            completedAt: isCompleted ? now : null,
            updatedAt: now,
          );
          operations.add(
            (batch) => batch.set(_completionRef.doc(compId), record.toMap()),
          );
        } else {
          for (final studentId in uniqueStudentIds) {
            final studentName = draft.studentNames[studentId] ?? 'Student';
            final studentDone = validCompletedStudentIds.contains(studentId);
            final assignId = AssignmentModel.buildId(
              session.id,
              activity.id,
              studentId,
            );
            final assignment = AssignmentModel(
              id: assignId,
              userId: session.userId,
              sessionId: session.id,
              activityId: activity.id,
              studentId: studentId,
              studentName: studentName,
              categoryId: activity.categoryId,
              activityTitle: activity.title,
              dateKey: session.dateKey,
              startMinutes: activity.startMinutes,
              endMinutes: activity.endMinutes,
              status: studentDone ? 'completed' : 'pending',
              completedAt: studentDone ? now : null,
              createdAt: now,
            );
            operations.add(
              (batch) => batch.set(
                _assignmentsRef.doc(assignId),
                assignment.toMap(),
              ),
            );

            final compId = CompletionRecordModel.buildId(activity.id, studentId);
            final record = CompletionRecordModel(
              id: compId,
              userId: session.userId,
              sessionId: session.id,
              sessionTitle: session.title,
              activityId: activity.id,
              activityTitle: activity.title,
              categoryId: activity.categoryId,
              studentId: studentId,
              studentName: studentName,
              dateKey: session.dateKey,
              status: studentDone ? 'completed' : 'pending',
              completedAt: studentDone ? now : null,
              updatedAt: now,
            );
            operations.add(
              (batch) => batch.set(_completionRef.doc(compId), record.toMap()),
            );
          }
        }
      }
    }

    var derivedStatus = session.status;
    if (session.status != SessionStatus.cancelled && nonBreakTotal > 0) {
      if (nonBreakCompleted == nonBreakTotal) {
        derivedStatus = SessionStatus.completed;
      } else if (nonBreakCompleted > 0 &&
          session.status == SessionStatus.scheduled) {
        derivedStatus = SessionStatus.inProgress;
      } else if (nonBreakCompleted == 0 &&
          session.status == SessionStatus.completed) {
        derivedStatus = SessionStatus.scheduled;
      }
    }

    final updatedSession = session.copyWith(
      totalActivities: nonBreakTotal,
      completedActivities: nonBreakCompleted,
      status: derivedStatus,
      updatedAt: now,
    );

    operations.add(
      (batch) => batch.set(
        _sessionsRef.doc(updatedSession.id),
        updatedSession.toMap(),
      ),
    );

    await _firestore.commitOperations(operations);
    return updatedSession;
  }

  /// Atomically deletes a session and all of its activities, assignments,
  /// and completion records.
  Future<void> deleteSession({
    required String userId,
    required String sessionId,
  }) async {
    final operations = <void Function(WriteBatch)>[
      (batch) => batch.delete(_sessionsRef.doc(sessionId)),
    ];

    final activitiesSnap = await _activitiesRef
        .where('userId', isEqualTo: userId)
        .where('sessionId', isEqualTo: sessionId)
        .get();
    for (final doc in activitiesSnap.docs) {
      operations.add((batch) => batch.delete(doc.reference));
    }

    final assignmentsSnap = await _assignmentsRef
        .where('userId', isEqualTo: userId)
        .where('sessionId', isEqualTo: sessionId)
        .get();
    for (final doc in assignmentsSnap.docs) {
      operations.add((batch) => batch.delete(doc.reference));
    }

    final completionsSnap = await _completionRef
        .where('userId', isEqualTo: userId)
        .where('sessionId', isEqualTo: sessionId)
        .get();
    for (final doc in completionsSnap.docs) {
      operations.add((batch) => batch.delete(doc.reference));
    }

    await _firestore.commitOperations(operations);
  }
}
