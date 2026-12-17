import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/constants/auth_constants.dart';
import 'package:mini_project/models/session_model.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/widgets/route_access.dart';
import 'package:mini_project/screens/auth/forgot_password_screen.dart';
import 'package:mini_project/screens/auth/login_screen.dart';
import 'package:mini_project/screens/auth/signup_screen.dart';
import 'package:mini_project/screens/auth/splash_screen.dart';
import 'package:mini_project/screens/categories/category_activities_screen.dart';
import 'package:mini_project/screens/morning/morning_workspace.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:provider/provider.dart';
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

class AppRoutes {
  AppRoutes._();

  static const String splash = '/';
  static const String login = '/login';
  static const String signup = '/signup';
  static const String forgotPassword = '/forgot-password';
  static const String adminDashboard = '/admin-dashboard';
  static const String advisorDashboard = '/advisor-dashboard';
  static const String userDashboard = '/user-dashboard';
  static const String bottomnavbar = '/bottomnavbar';
  static const String home = '/home';
  static const String students = '/students';
  static const String studentDetail = '/student-detail';
  static const String schedule = '/schedule';
  static const String sessionBuilder = '/session-builder';
  static const String sessionDetail = '/session-detail';
  static const String profile = '/profile';
  static const String morningview = '/morningview';
  static const String mydetails = '/mydetails';
  static const String changePassword = '/change-password';
  static const String help = '/help';
  static const String appabout = '/appabout';

  // Core 7 Category Routes (preserving original route names cleanly)
  static const String quote = '/quote';
  static const String topic = '/topic';
  static const String selfintro = '/selfintro';
  static const String wordoftheDay = '/wordoftheDay';
  static const String nationalnews = '/nationalnews';
  static const String international = '/international';
  static const String technews = '/technews';

  static String dashboardForRole(UserRole? role) => switch (role) {
    UserRole.admin => adminDashboard,
    UserRole.advisor => advisorDashboard,
    UserRole.user => userDashboard,
    null => login,
  };

  static const Set<String> _publicRoutes = {
    splash,
    login,
    signup,
    forgotPassword,
  };

  static const _sharedRoutes = {
    bottomnavbar,
    profile,
    mydetails,
    changePassword,
    help,
    appabout,
  };

  static Set<UserRole>? _allowedRolesFor(String name) {
    if (_publicRoutes.contains(name)) return null;
    if (name == adminDashboard) return const {UserRole.admin};
    if (name == advisorDashboard) return const {UserRole.advisor};
    if (name == userDashboard) return const {UserRole.user};
    if (_sharedRoutes.contains(name)) {
      return const {UserRole.admin, UserRole.advisor, UserRole.user};
    }
    return const {UserRole.admin};
  }

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final name = settings.name ?? splash;

    Widget buildRouteWidget(BuildContext context) => RouteAccess(
      publicRoute: _publicRoutes.contains(name),
      bindWorkspace:
          !_publicRoutes.contains(name) &&
          !_sharedRoutes.contains(name) &&
          name != adminDashboard &&
          name != advisorDashboard &&
          name != userDashboard,
      allowedRoles: _allowedRolesFor(name),
      splash: name == splash,
      builder: (context) {
          switch (name) {
            case splash:
              return const SplashScreen();
            case login:
              return const LoginScreen();
            case signup:
              return const SignupScreen();
            case forgotPassword:
              return const ForgotPasswordScreen();
            case adminDashboard:
              final auth = context.watch<AppAuthProvider>();
              return MorningWorkspace(
                key: ValueKey((auth.currentUserId, UserRole.admin)),
                userId: auth.currentUserId!,
                role: UserRole.admin,
              );
            case advisorDashboard:
              final auth = context.watch<AppAuthProvider>();
              return MorningWorkspace(
                key: ValueKey((auth.currentUserId, UserRole.advisor)),
                userId: auth.currentUserId!,
                role: UserRole.advisor,
              );
            case userDashboard:
              final auth = context.watch<AppAuthProvider>();
              return MorningWorkspace(
                key: ValueKey((auth.currentUserId, UserRole.user)),
                userId: auth.currentUserId!,
                role: UserRole.user,
              );
            case bottomnavbar:
              final auth = context.watch<AppAuthProvider>();
              return MorningWorkspace(
                key: ValueKey((auth.currentUserId, auth.role)),
                userId: auth.currentUserId!,
                role: auth.role!,
              );
            case home:
              return const HomeScreen();
            case students:
              return const StudentsScreen();
            case studentDetail:
              final studentId = settings.arguments is String
                  ? settings.arguments as String
                  : '';
              return StudentDetailScreen(studentId: studentId);
            case schedule:
              return const ScheduleScreen();
            case sessionBuilder:
              final arg = settings.arguments;
              if (arg is SessionModel) {
                return SessionBuilderScreen(existingSession: arg);
              }
              if (arg is SessionBuilderArgs) {
                return SessionBuilderScreen(
                  existingSession: arg.existingSession,
                  initialType: arg.initialType,
                  initialDate: arg.initialDate,
                );
              }
              return const SessionBuilderScreen();
            case sessionDetail:
              final sessionId = settings.arguments is String
                  ? settings.arguments as String
                  : '';
              return SessionDetailScreen(sessionId: sessionId);
            case profile:
              return const ProfileScreen();
            case morningview:
              return const MorningViewScreen();
            case mydetails:
              return const MyDetailsScreen();
            case changePassword:
              return const ChangePasswordScreen();
            case help:
              return const HelpSupportScreen();
            case appabout:
              return const AboutAppScreen();
            case quote:
              return const CategoryActivitiesScreen(
                categoryId: ActivityCategories.morningQuote,
              );
            case topic:
              return const CategoryActivitiesScreen(
                categoryId: ActivityCategories.topicPresentation,
              );
            case selfintro:
              return const CategoryActivitiesScreen(
                categoryId: ActivityCategories.selfIntroduction,
              );
            case wordoftheDay:
              return const CategoryActivitiesScreen(
                categoryId: ActivityCategories.wordOfTheDay,
              );
            case nationalnews:
              return const CategoryActivitiesScreen(
                categoryId: ActivityCategories.nationalNews,
              );
            case international:
              return const CategoryActivitiesScreen(
                categoryId: ActivityCategories.internationalNews,
              );
            case technews:
              return const CategoryActivitiesScreen(
                categoryId: ActivityCategories.technologyNews,
              );
            default:
              return const SplashScreen();
          }
        },
      );

    if (name == login || name == signup) {
      return PageRouteBuilder<dynamic>(
        settings: settings,
        transitionDuration: AuthConstants.pageTransitionDuration,
        reverseTransitionDuration: AuthConstants.pageTransitionDuration,
        pageBuilder: (context, animation, secondaryAnimation) =>
            buildRouteWidget(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          if (MediaQuery.of(context).disableAnimations) {
            return child;
          }
          final enterCurve = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          final exitCurve = CurvedAnimation(
            parent: secondaryAnimation,
            curve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.08, 0),
              end: Offset.zero,
            ).animate(enterCurve),
            child: FadeTransition(
              opacity: enterCurve,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: Offset.zero,
                  end: const Offset(-0.05, 0),
                ).animate(exitCurve),
                child: FadeTransition(
                  opacity: Tween<double>(begin: 1, end: 0).animate(exitCurve),
                  child: child,
                ),
              ),
            ),
          );
        },
      );
    }

    return MaterialPageRoute<dynamic>(
      settings: settings,
      builder: buildRouteWidget,
    );
  }
}
