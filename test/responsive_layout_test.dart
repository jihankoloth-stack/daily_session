import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/providers/student_provider.dart';
import 'package:mini_project/screens/auth/forgot_password_screen.dart';
import 'package:mini_project/screens/auth/login_screen.dart';
import 'package:mini_project/screens/auth/signup_screen.dart';
import 'package:mini_project/screens/auth/splash_screen.dart';
import 'package:mini_project/screens/categories/category_activities_screen.dart';
import 'package:mini_project/screens/home/bottom_navbar_screen.dart';
import 'package:mini_project/screens/home/home_screen.dart';
import 'package:mini_project/screens/home/morning_view_screen.dart';
import 'package:mini_project/screens/profile/about_app_screen.dart';
import 'package:mini_project/screens/profile/change_password_screen.dart';
import 'package:mini_project/screens/profile/help_support_screen.dart';
import 'package:mini_project/screens/profile/my_details_screen.dart';
import 'package:mini_project/screens/profile/profile_screen.dart';
import 'package:mini_project/screens/schedule/schedule_screen.dart';
import 'package:mini_project/screens/schedule/session_builder_screen.dart';
import 'package:mini_project/screens/schedule/session_detail_screen.dart';
import 'package:mini_project/screens/students/student_detail_screen.dart';
import 'package:mini_project/screens/students/students_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedInAuth extends AppAuthProvider {
  @override
  bool get isAuthenticated => true;
}

class _StartupAuth extends AppAuthProvider {
  bool initialized = false;

  @override
  Future<void> initialize() async {
    initialized = true;
    notifyListeners();
  }
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('Profile entry animation respects reduced motion and duration', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 900));

    Widget buildProfile({required bool disableAnimations}) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppAuthProvider()),
          ChangeNotifierProvider(create: (_) => StudentProvider()),
          ChangeNotifierProvider(create: (_) => SessionProvider()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: disableAnimations),
            child: const ProfileScreen(),
          ),
        ),
      );
    }

    await tester.pumpWidget(buildProfile(disableAnimations: false));
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is ConstrainedBox && widget.constraints.maxWidth == 520,
      ),
      findsOneWidget,
    );
    final appBarSlide = find.byKey(const ValueKey('profile-app-bar-slide'));
    expect(appBarSlide, findsOneWidget);
    expect(tester.widget<SlideTransition>(appBarSlide).position.value.dy, -1);

    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<SlideTransition>(appBarSlide).position.value.dy, 0);

    await tester.pumpWidget(buildProfile(disableAnimations: true));
    expect(find.byKey(const ValueKey('profile-app-bar-slide')), findsNothing);
  });

  testWidgets('Splash can start auth and replace the route', (tester) async {
    final auth = _StartupAuth();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppAuthProvider>(
        create: (_) => auth,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const SplashScreen(),
          routes: {
            AppRoutes.login: (_) => const Scaffold(body: Text('Login route')),
          },
        ),
      ),
    );
    expect(auth.initialized, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 4400));
    await tester.pumpAndSettle();
    expect(find.text('Login route'), findsOneWidget);
  });

  testWidgets('Splash respects reduced-motion and skips after 1 second', (
    tester,
  ) async {
    final auth = _StartupAuth();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppAuthProvider>(
        create: (_) => auth,
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const SplashScreen(),
            routes: {
              AppRoutes.login: (_) => const Scaffold(body: Text('Login route')),
            },
          ),
        ),
      ),
    );
    expect(find.text('Daily'), findsOneWidget);
    expect(find.text('Session'), findsOneWidget);
    expect(find.text('Manager'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Login route'), findsOneWidget);
  });

  const screens = <Widget>[
    LoginScreen(),
    SignupScreen(),
    ForgotPasswordScreen(),
    HomeScreen(),
    MorningViewScreen(),
    StudentsScreen(),
    StudentDetailScreen(studentId: ''),
    ScheduleScreen(),
    SessionBuilderScreen(),
    SessionDetailScreen(sessionId: ''),
    CategoryActivitiesScreen(categoryId: ActivityCategories.morningQuote),
    ProfileScreen(),
    MyDetailsScreen(),
    ChangePasswordScreen(),
    HelpSupportScreen(),
    AboutAppScreen(),
  ];

  for (final size in const [
    Size(320, 680),
    Size(360, 640),
    Size(390, 844),
    Size(768, 1024),
    Size(1440, 900),
  ]) {
    testWidgets('Screens fit a ${size.width.toInt()}px viewport', (
      tester,
    ) async {
      _setViewport(tester, size);

      final layoutErrors = <String>[];
      for (final screen in screens) {
        await tester.pumpWidget(
          MultiProvider(
            key: ValueKey(screen.runtimeType),
            providers: [
              ChangeNotifierProvider(create: (_) => AppAuthProvider()),
              ChangeNotifierProvider(create: (_) => StudentProvider()),
              ChangeNotifierProvider(create: (_) => SessionProvider()),
            ],
            child: MaterialApp(theme: AppTheme.lightTheme, home: screen),
          ),
        );
        await tester.pump();
        final exception = tester.takeException();
        if (exception != null) {
          layoutErrors.add('${screen.runtimeType}: $exception');
        }
      }
      expect(layoutErrors, isEmpty);
    });
  }

  for (final width in [390.0, 1280.0]) {
    testWidgets('Navigation selects Students at ${width.toInt()}px', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      _setViewport(tester, Size(width, 800));
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppAuthProvider>(
              create: (_) => _SignedInAuth(),
            ),
            ChangeNotifierProvider(create: (_) => StudentProvider()),
            ChangeNotifierProvider(create: (_) => SessionProvider()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const BottomNavbarScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final destination = find.widgetWithText(
        width >= 960 ? ListTile : NavigationDestination,
        'Students',
      );
      await tester.tap(destination);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getInt(AppConstants.prefLastTabIndex), 1);
      expect(tester.takeException(), isNull);
    });
  }
}
