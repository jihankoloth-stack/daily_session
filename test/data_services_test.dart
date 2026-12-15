import 'package:flutter_test/flutter_test.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/core/utils/schedule_validator.dart';
import 'package:mini_project/models/session_model.dart';
import 'package:mini_project/services/activity_service.dart';
import 'package:mini_project/services/data_store.dart';
import 'package:mini_project/services/session_service.dart';
import 'package:mini_project/services/student_service.dart';

void main() {
  late _MemoryStore store;
  late StudentService studentService;
  late SessionService sessionService;
  late ActivityService activityService;

  setUp(() {
    store = _MemoryStore();
    studentService = StudentService(dataStore: store);
    sessionService = SessionService(dataStore: store);
    activityService = ActivityService(dataStore: store);
  });

  group('StudentService CRUD & Safe Deletion (25+ students)', () {
    test(
      'adds 26 students, updates, and preserves history on safe delete',
      () async {
        const uid = 'user_1';
        for (var i = 1; i <= 26; i++) {
          await studentService.addStudent(
            userId: uid,
            name: 'Student ${i.toString().padLeft(2, '0')}',
            email: 'student$i@example.com',
            phone: '90000000$i',
          );
        }

        var list = await studentService.getStudents(uid);
        expect(list.length, 26);

        final first = list.first;
        final updated = await studentService.updateStudent(
          first.copyWith(name: 'Updated Student 01', isActive: false),
        );
        expect(updated.name, 'Updated Student 01');
        expect(updated.isActive, isFalse);

        // Create a completed historical session yesterday with this student
        final yesterday = DateTime.now().subtract(const Duration(days: 1));
        final yesterdayKey = DateTimeUtils.toDateKey(yesterday);
        final pastSession = SessionModel(
          id: 'past_s1',
          userId: uid,
          title: 'Yesterday Morning',
          sessionType: SessionType.morning,
          dateKey: yesterdayKey,
          date: yesterday,
          startMinutes: 540,
          endMinutes: 560,
          createdAt: yesterday,
          updatedAt: yesterday,
        );
        await sessionService.saveSessionWithSchedule(
          session: pastSession,
          drafts: [
            ScheduledActivityDraft(
              id: 'past_a1',
              categoryId: ActivityCategories.morningQuote,
              categoryName: 'Morning Quote',
              title: 'Morning Quote',
              startMinutes: 540,
              endMinutes: 550,
              durationMinutes: 10,
              studentIds: [first.id],
              studentNames: {first.id: 'Updated Student 01'},
              completedStudentIds: [first.id],
              isCompleted: true,
            ),
          ],
          isEditing: false,
        );

        // Create an upcoming pending session today with this student
        final today = DateTime.now();
        final todayKey = DateTimeUtils.toDateKey(today);
        final todaySession = SessionModel(
          id: 'today_s1',
          userId: uid,
          title: 'Today Morning',
          sessionType: SessionType.morning,
          dateKey: todayKey,
          date: today,
          startMinutes: 540,
          endMinutes: 560,
          createdAt: today,
          updatedAt: today,
        );
        await sessionService.saveSessionWithSchedule(
          session: todaySession,
          drafts: [
            ScheduledActivityDraft(
              id: 'today_a1',
              categoryId: ActivityCategories.topicPresentation,
              categoryName: 'Topic Presentation',
              title: 'Topic Presentation',
              startMinutes: 540,
              endMinutes: 555,
              durationMinutes: 15,
              studentIds: [first.id],
              studentNames: {first.id: 'Updated Student 01'},
            ),
          ],
          isEditing: false,
        );

        final pendingCount = await studentService
            .countPendingAssignmentsForStudent(
              userId: uid,
              studentId: first.id,
            );
        expect(pendingCount, 1);

        await studentService.deleteStudentSafely(
          userId: uid,
          studentId: first.id,
        );

        list = await studentService.getStudents(uid);
        expect(list.length, 25);

        // Historical activity preserved with snapshot name!
        final pastActDoc = await store
            .collection(AppConstants.activitiesCollection)
            .doc('past_a1')
            .get();
        expect((pastActDoc.data()!['studentIds'] as List), contains(first.id));
        expect(
          (pastActDoc.data()!['studentNames'] as Map)[first.id],
          'Updated Student 01',
        );

        // Upcoming pending activity safely unassigned
        final todayActDoc = await store
            .collection(AppConstants.activitiesCollection)
            .doc('today_a1')
            .get();
        expect((todayActDoc.data()!['studentIds'] as List), isEmpty);
      },
    );
  });

  group('Session and activity services', () {
    test(
      'creates, updates, tracks completion, and deletes sessions atomically',
      () async {
        const uid = 'user_a';
        final today = DateTime.now();
        final dateKey = DateTimeUtils.toDateKey(today);

        final session = SessionModel(
          id: 'sess_1',
          userId: uid,
          title: 'Morning Session',
          sessionType: SessionType.morning,
          dateKey: dateKey,
          date: today,
          startMinutes: 540,
          endMinutes: 600,
          createdAt: today,
          updatedAt: today,
        );

        final drafts = [
          const ScheduledActivityDraft(
            id: 'act_1',
            categoryId: ActivityCategories.morningQuote,
            categoryName: 'Morning Quote',
            title: 'Morning Quote',
            startMinutes: 540,
            endMinutes: 550,
            durationMinutes: 10,
            studentIds: ['s1', 's2'],
            studentNames: {'s1': 'Jihan', 's2': 'Raju'},
          ),
          const ScheduledActivityDraft(
            id: 'act_2',
            categoryId: ActivityCategories.wordOfTheDay,
            categoryName: 'Word of the Day',
            title: 'Word of the Day',
            startMinutes: 550,
            endMinutes: 560,
            durationMinutes: 10,
            studentIds: ['s3'],
            studentNames: {'s3': 'Diya'},
          ),
        ];

        final saved = await sessionService.saveSessionWithSchedule(
          session: session,
          drafts: drafts,
          isEditing: false,
        );
        expect(saved.totalActivities, 2);
        expect(saved.completedActivities, 0);

        // Toggle s1 done on act_1 (partial completion)
        final act1Snap = await store
            .collection(AppConstants.activitiesCollection)
            .doc('act_1')
            .get();
        final act1 = await sessionService
            .watchSessionActivities(uid, 'sess_1')
            .first
            .then((list) => list.first);
        expect(act1Snap.exists, isTrue);

        await activityService.toggleStudentCompletion(
          activity: act1,
          studentId: 's1',
          isCompleted: true,
        );

        var updatedAct1 = await store
            .collection(AppConstants.activitiesCollection)
            .doc('act_1')
            .get();
        expect(updatedAct1.data()!['completedStudentIds'], ['s1']);
        expect(updatedAct1.data()!['isCompleted'], isFalse);

        // Toggle s2 done on act_1 -> completes act_1 and updates session progress
        final refreshedAct1 = await sessionService
            .watchSessionActivities(uid, 'sess_1')
            .first
            .then((list) => list.first);
        await activityService.toggleStudentCompletion(
          activity: refreshedAct1,
          studentId: 's2',
          isCompleted: true,
        );

        updatedAct1 = await store
            .collection(AppConstants.activitiesCollection)
            .doc('act_1')
            .get();
        expect(updatedAct1.data()!['isCompleted'], isTrue);

        final sessDoc = await store
            .collection(AppConstants.sessionsCollection)
            .doc('sess_1')
            .get();
        expect(sessDoc.data()!['completedActivities'], 1);
        expect(sessDoc.data()!['status'], SessionStatus.inProgress.value);

        // Delete session atomically cleans activities, assignments, and completion_records
        await sessionService.deleteSession(userId: uid, sessionId: 'sess_1');
        final remainingActs = await store
            .collection(AppConstants.activitiesCollection)
            .where('sessionId', isEqualTo: 'sess_1')
            .get();
        final remainingAssigns = await store
            .collection(AppConstants.assignmentsCollection)
            .where('sessionId', isEqualTo: 'sess_1')
            .get();
        final remainingComp = await store
            .collection(AppConstants.completionRecordsCollection)
            .where('sessionId', isEqualTo: 'sess_1')
            .get();

        expect(remainingActs.docs, isEmpty);
        expect(remainingAssigns.docs, isEmpty);
        expect(remainingComp.docs, isEmpty);
      },
    );

    test('filters students by owner', () async {
      await studentService.addStudent(userId: 'user_a', name: 'Alice');
      await studentService.addStudent(userId: 'user_b', name: 'Bob');

      final aStudents = await studentService.getStudents('user_a');
      final bStudents = await studentService.getStudents('user_b');

      expect(aStudents.map((s) => s.name), ['Alice']);
      expect(bStudents.map((s) => s.name), ['Bob']);
    });
  });
}

class _MemoryStore extends DataStore {
  final records = <String, Map<String, Map<String, dynamic>>>{};

  @override
  Collection collection(String kind) => _MemoryCollection(this, kind);

  @override
  Future<void> commitOperations(
    List<void Function(DataBatch)> operations,
  ) async {
    final batch = DataBatch();
    for (final operation in operations) {
      operation(batch);
    }
    for (final change in batch.changes) {
      final set = records.putIfAbsent(change['kind'] as String, () => {});
      final id = change['id'] as String;
      switch (change['action']) {
        case 'delete':
          set.remove(id);
        case 'set':
          set[id] = Map<String, dynamic>.from(change['payload'] as Map);
        case 'merge':
        case 'update':
          set[id] = {...?set[id], ...change['payload'] as Map<String, dynamic>};
      }
    }
  }
}

class _MemoryCollection extends Collection {
  _MemoryCollection(
    this.memory,
    String kind, [
    Map<String, Object> filters = const {},
  ]) : super(memory, kind, filters);

  final _MemoryStore memory;

  @override
  Collection where(String field, {Object? isEqualTo, Object? arrayContains}) {
    final next = super.where(
      field,
      isEqualTo: isEqualTo,
      arrayContains: arrayContains,
    );
    return _MemoryCollection(memory, kind, next.filters);
  }

  @override
  DataRecord doc(String id) => _MemoryRecord(this, id);

  @override
  Future<Snapshot> get() async {
    final all = memory.records[kind] ?? {};
    return Snapshot([
      for (final entry in all.entries)
        if (filters.entries.every((filter) {
          final value = entry.value[filter.key];
          final expected = filter.value;
          return expected is List
              ? value is List && expected.every(value.contains)
              : value == expected;
        }))
          DataRecord(this, entry.key, Map.of(entry.value)),
    ]);
  }

  @override
  Stream<Snapshot> snapshots() => Stream.fromFuture(get());
}

class _MemoryRecord extends DataRecord {
  _MemoryRecord(this.parent, String id) : super(parent, id);
  final _MemoryCollection parent;

  @override
  Future<DataRecord> get() async {
    final row = parent.memory.records[parent.kind]?[id];
    return DataRecord(parent, id, row == null ? null : Map.of(row));
  }
}
