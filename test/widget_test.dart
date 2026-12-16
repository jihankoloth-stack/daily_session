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
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrapWithProviders(
  Widget child, {
  AppAuthProvider? authProvider,
  StudentProvider? studentProvider,
  SessionProvider? sessionProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => authProvider ?? AppAuthProvider()),
      ChangeNotifierProvider(
        create: (_) => studentProvider ?? StudentProvider(),
      ),
      ChangeNotifierProvider(
        create: (_) => sessionProvider ?? SessionProvider(),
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
    expect(find.text('Continue with Google'), findsNothing);

    await tester.tap(find.text('Login'));
    await tester.pump();

    expect(find.text('Please enter your email'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);
  });

  testWidgets('LoginScreen exposes Sign Up link and hides role dropdown', (
    tester,
  ) async {
    await tester.pumpWidget(_wrapWithProviders(const LoginScreen()));
    await tester.pump();

    expect(find.text('Sign Up'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
  });

  testWidgets('SignupScreen renders Normal User form without role selection', (
    tester,
  ) async {
    await tester.pumpWidget(_wrapWithProviders(const SignupScreen()));
    await tester.pump();

    expect(find.text('Create Account'), findsWidgets);
    expect(find.text('Select Your Advisor'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Full Name'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Email Address'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Phone Number'), findsOneWidget);
    expect(find.text('Admin'), findsNothing);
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

  testWidgets(
    'StudentsScreen, ScheduleScreen, SessionBuilder & Category render cleanly',
    (tester) async {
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
    },
  );
}
