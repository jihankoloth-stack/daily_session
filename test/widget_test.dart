import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/providers/student_provider.dart';
import 'package:mini_project/screens/auth/forgot_password_screen.dart';
import 'package:mini_project/screens/auth/login_screen.dart';
import 'package:mini_project/screens/auth/signup_screen.dart';
import 'package:mini_project/screens/categories/category_activities_screen.dart';
import 'package:mini_project/screens/home/home_screen.dart';
import 'package:mini_project/screens/schedule/schedule_screen.dart';
import 'package:mini_project/screens/schedule/session_builder_screen.dart';
import 'package:mini_project/screens/students/students_screen.dart';
import 'package:mini_project/services/activity_service.dart';
import 'package:mini_project/services/auth_service.dart';
import 'package:mini_project/services/firestore_service.dart';
import 'package:mini_project/services/session_service.dart';
import 'package:mini_project/services/student_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrapWithProviders(
  Widget child, {
  AppAuthProvider? authProvider,
  StudentProvider? studentProvider,
  SessionProvider? sessionProvider,
}) {
  final fakeFirestore = FakeFirebaseFirestore();
  final fsService = FirestoreService(firestore: fakeFirestore);
  final mockAuth = MockFirebaseAuth();

  return MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) =>
            authProvider ??
            AppAuthProvider(
              authService: AuthService(
                auth: mockAuth,
                firestoreService: fsService,
              ),
            ),
      ),
      ChangeNotifierProvider(
        create: (_) =>
            studentProvider ??
            StudentProvider(
              studentService: StudentService(firestoreService: fsService),
            ),
      ),
      ChangeNotifierProvider(
        create: (_) =>
            sessionProvider ??
            SessionProvider(
              sessionService: SessionService(firestoreService: fsService),
              activityService: ActivityService(firestoreService: fsService),
            ),
      ),
    ],
    child: MaterialApp(theme: AppTheme.lightTheme, home: child),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('LoginScreen validates empty email and password', (tester) async {
    await tester.pumpWidget(_wrapWithProviders(const LoginScreen()));
    await tester.pump();

    expect(find.text('Welcome Back!'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);

    await tester.tap(find.text('Login'));
    await tester.pump();

    expect(find.text('Please enter your email'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);
  });

  testWidgets('SignupScreen validates matching passwords', (tester) async {
    await tester.pumpWidget(_wrapWithProviders(const SignupScreen()));
    await tester.pump();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Full Name'),
      'Jihan',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      'jihan@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'secret123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm Password'),
      'different',
    );

    await tester.ensureVisible(find.text('Create Account').last);
    await tester.tap(find.text('Create Account').last);
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(find.text('Sign up with Google'), findsOneWidget);
  });

  testWidgets('ForgotPasswordScreen renders email reset form', (tester) async {
    await tester.pumpWidget(_wrapWithProviders(const ForgotPasswordScreen()));
    await tester.pump();

    expect(find.text('Forgot your password?'), findsOneWidget);
    expect(find.text('Send Reset Link'), findsOneWidget);
  });

  testWidgets('HomeScreen displays category chips and empty session prompts', (
    tester,
  ) async {
    await tester.pumpWidget(_wrapWithProviders(const HomeScreen()));
    await tester.pump();

    expect(find.text('Morning Session'), findsOneWidget);
    expect(find.text('Evening Session'), findsOneWidget);
    for (final cat in ActivityCategories.coreCategories.take(3)) {
      expect(find.text(cat.shortName), findsOneWidget);
    }
  });

  testWidgets('StudentsScreen, ScheduleScreen, SessionBuilder & Category render cleanly', (tester) async {
    await tester.pumpWidget(_wrapWithProviders(const StudentsScreen()));
    await tester.pump();
    expect(find.text('Students'), findsOneWidget);
    expect(find.text('Add Student'), findsWidgets);

    await tester.pumpWidget(_wrapWithProviders(const ScheduleScreen()));
    await tester.pump();
    expect(find.text('Schedule'), findsOneWidget);
    expect(find.text('Create Session'), findsOneWidget);

    await tester.pumpWidget(_wrapWithProviders(const SessionBuilderScreen()));
    await tester.pump();
    expect(find.text('Create Session Schedule'), findsOneWidget);
    expect(find.text('Automatic'), findsOneWidget);
    expect(find.text('Manual'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('7-Item Preset'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('7-Item Preset'), findsOneWidget);

    await tester.pumpWidget(
      _wrapWithProviders(
        const CategoryActivitiesScreen(
          categoryId: ActivityCategories.technologyNews,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Technology News'), findsWidgets);
    expect(find.text('0/0 Done'), findsOneWidget);
  });
}
