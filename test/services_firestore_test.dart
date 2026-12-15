import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/core/utils/error_handler.dart';
import 'package:mini_project/core/utils/schedule_validator.dart';
import 'package:mini_project/models/session_model.dart';
import 'package:mini_project/services/activity_service.dart';
import 'package:mini_project/services/auth_service.dart';
import 'package:mini_project/services/firestore_service.dart';
import 'package:mini_project/services/session_service.dart';
import 'package:mini_project/services/student_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGoogleSignInClient implements GoogleSignInClient {
  GoogleAuthTokens? tokensToReturn;
  Object? errorToThrow;
  bool signedOutCalled = false;

  _FakeGoogleSignInClient({this.tokensToReturn, this.errorToThrow});

  @override
  Future<GoogleAuthTokens?> signIn() async {
    if (errorToThrow != null) throw errorToThrow!;
    return tokensToReturn;
  }

  @override
  Future<void> signOut() async {
    signedOutCalled = true;
  }
}

void main() {
  late FakeFirebaseFirestore fakeFirestore;
  late FirestoreService firestoreService;
  late StudentService studentService;
  late SessionService sessionService;
  late ActivityService activityService;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeFirestore = FakeFirebaseFirestore();
    firestoreService = FirestoreService(firestore: fakeFirestore);
    studentService = StudentService(firestoreService: firestoreService);
    sessionService = SessionService(firestoreService: firestoreService);
    activityService = ActivityService(firestoreService: firestoreService);
  });

  group('AuthService with MockAuth + FakeFirestore', () {
    test('registers user, creates Firestore profile, logs out and logs in', () async {
      final mockAuth = MockFirebaseAuth();
      final authService = AuthService(
        auth: mockAuth,
        firestoreService: firestoreService,
      );

      final user = await authService.register(
        name: 'Jihan Coordinator',
        email: 'jihan@example.com',
        password: 'password123',
      );

      expect(user.name, 'Jihan Coordinator');
      expect(user.email, 'jihan@example.com');

      final profileDoc = await fakeFirestore
          .collection(AppConstants.usersCollection)
          .doc(user.uid)
          .get();
      expect(profileDoc.exists, isTrue);
      expect(profileDoc.data()!['name'], 'Jihan Coordinator');

      await authService.logout();
      expect(authService.currentUser, isNull);

      final loggedIn = await authService.login(
        email: 'jihan@example.com',
        password: 'password123',
      );
      expect(loggedIn.uid, user.uid);
    });

    test('sendPasswordResetEmail completes without throwing', () async {
      final mockAuth = MockFirebaseAuth();
      final authService = AuthService(
        auth: mockAuth,
        firestoreService: firestoreService,
      );

      await authService.sendPasswordResetEmail('jihan@example.com');
    });

    test('signs in with Google, creates Firestore profile, and signs out', () async {
      final mockUser = MockUser(
        uid: 'google_uid_1',
        email: 'google.user@example.com',
        displayName: 'Google Coordinator',
        photoURL: 'https://example.com/avatar.png',
      );
      final mockAuth = MockFirebaseAuth(mockUser: mockUser);
      final fakeGoogle = _FakeGoogleSignInClient(
        tokensToReturn: const GoogleAuthTokens(
          idToken: 'fake-id-token',
          accessToken: 'fake-access-token',
        ),
      );
      final authService = AuthService(
        auth: mockAuth,
        firestoreService: firestoreService,
        googleSignInClient: fakeGoogle,
      );

      final profile = await authService.signInWithGoogle();
      expect(profile, isNotNull);
      expect(profile!.email, 'google.user@example.com');
      expect(profile.name, 'Google Coordinator');
      expect(profile.photoUrl, 'https://example.com/avatar.png');
      expect(await authService.getRememberedEmail(), 'google.user@example.com');

      final doc = await fakeFirestore
          .collection(AppConstants.usersCollection)
          .doc(profile.uid)
          .get();
      expect(doc.exists, isTrue);

      await authService.logout();
      expect(fakeGoogle.signedOutCalled, isTrue);
      expect(authService.currentUser, isNull);
    });

    test('returns null when Google sign-in is cancelled', () async {
      final mockAuth = MockFirebaseAuth();
      final fakeGoogle = _FakeGoogleSignInClient(tokensToReturn: null);
      final authService = AuthService(
        auth: mockAuth,
        firestoreService: firestoreService,
        googleSignInClient: fakeGoogle,
      );

      final profile = await authService.signInWithGoogle();
      expect(profile, isNull);
      expect(authService.currentUser, isNull);
    });

    test('maps GoogleSignInException to friendly message and rethrows from signInWithGoogle', () async {
      const exception = GoogleSignInException(
        code: GoogleSignInExceptionCode.clientConfigurationError,
        description: 'Missing SHA-1',
      );
      final mockAuth = MockFirebaseAuth();
      final fakeGoogle = _FakeGoogleSignInClient(errorToThrow: exception);
      final authService = AuthService(
        auth: mockAuth,
        firestoreService: firestoreService,
        googleSignInClient: fakeGoogle,
      );

      await expectLater(
        authService.signInWithGoogle(),
        throwsA(isA<GoogleSignInException>()),
      );
      expect(
        ErrorHandler.getMessage(exception),
        contains('Google Sign-In is not configured properly'),
      );
    });
  });

  group('StudentService CRUD & Safe Deletion (25+ students)', () {
    test('adds 26 students, updates, and preserves history on safe delete', () async {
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

      final pendingCount = await studentService.countPendingAssignmentsForStudent(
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
      final pastActDoc = await fakeFirestore
          .collection(AppConstants.activitiesCollection)
          .doc('past_a1')
          .get();
      expect((pastActDoc.data()!['studentIds'] as List), contains(first.id));
      expect(
        (pastActDoc.data()!['studentNames'] as Map)[first.id],
        'Updated Student 01',
      );

      // Upcoming pending activity safely unassigned
      final todayActDoc = await fakeFirestore
          .collection(AppConstants.activitiesCollection)
          .doc('today_a1')
          .get();
      expect((todayActDoc.data()!['studentIds'] as List), isEmpty);
    });
  });

  group('SessionService, ActivityService & User Data Isolation', () {
    test('creates, updates, tracks completion, and deletes sessions atomically', () async {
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
      final act1Snap = await fakeFirestore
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

      var updatedAct1 = await fakeFirestore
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

      updatedAct1 = await fakeFirestore
          .collection(AppConstants.activitiesCollection)
          .doc('act_1')
          .get();
      expect(updatedAct1.data()!['isCompleted'], isTrue);

      final sessDoc = await fakeFirestore
          .collection(AppConstants.sessionsCollection)
          .doc('sess_1')
          .get();
      expect(sessDoc.data()!['completedActivities'], 1);
      expect(sessDoc.data()!['status'], SessionStatus.inProgress.value);

      // Delete session atomically cleans activities, assignments, and completion_records
      await sessionService.deleteSession(userId: uid, sessionId: 'sess_1');
      final remainingActs = await fakeFirestore
          .collection(AppConstants.activitiesCollection)
          .where('sessionId', isEqualTo: 'sess_1')
          .get();
      final remainingAssigns = await fakeFirestore
          .collection(AppConstants.assignmentsCollection)
          .where('sessionId', isEqualTo: 'sess_1')
          .get();
      final remainingComp = await fakeFirestore
          .collection(AppConstants.completionRecordsCollection)
          .where('sessionId', isEqualTo: 'sess_1')
          .get();

      expect(remainingActs.docs, isEmpty);
      expect(remainingAssigns.docs, isEmpty);
      expect(remainingComp.docs, isEmpty);
    });

    test('isolates students and sessions strictly per userId', () async {
      await studentService.addStudent(userId: 'user_a', name: 'Alice');
      await studentService.addStudent(userId: 'user_b', name: 'Bob');

      final aStudents = await studentService.getStudents('user_a');
      final bStudents = await studentService.getStudents('user_b');

      expect(aStudents.map((s) => s.name), ['Alice']);
      expect(bStudents.map((s) => s.name), ['Bob']);
    });
  });
}
