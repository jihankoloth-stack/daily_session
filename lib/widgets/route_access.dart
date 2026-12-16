import 'package:flutter/material.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/providers/student_provider.dart';
import 'package:mini_project/screens/auth/login_screen.dart';
import 'package:mini_project/screens/profile/change_password_screen.dart';
import 'package:provider/provider.dart';

class RouteAccess extends StatelessWidget {
  const RouteAccess({
    super.key,
    required this.builder,
    this.publicRoute = false,
    this.splash = false,
    this.allowedRoles,
    this.bindWorkspace = false,
  });

  final WidgetBuilder builder;
  final bool publicRoute;
  final bool splash;
  final Set<UserRole>? allowedRoles;
  final bool bindWorkspace;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    if (splash) return builder(context);
    if (auth.recoveringPassword) return const ChangePasswordScreen();
    if (publicRoute) return builder(context);
    if (auth.isInitializing ||
        (auth.isProfileLoading &&
            (auth.userProfile == null || allowedRoles != null))) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!auth.isAuthenticated || auth.needsProfileCompletion) {
      return const LoginScreen();
    }
    final profile = auth.userProfile;
    if (profile == null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  auth.profileError ?? 'Unable to verify your account profile.',
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: auth.refreshProfile,
                  child: const Text('Try again'),
                ),
                TextButton(
                  onPressed: auth.isLoading
                      ? null
                      : () async {
                          final success = await auth.logout();
                          if (!success && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  auth.errorMessage ?? 'Unable to sign out.',
                                ),
                              ),
                            );
                          }
                        },
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (!profile.isActive) {
      return const LoginScreen();
    }
    final role = profile.role;
    if (allowedRoles != null && !allowedRoles!.contains(role)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Access denied')),
        body: const Center(
          child: Text('Your role does not have access to this page.'),
        ),
      );
    }
    if (bindWorkspace) {
      final userId = auth.currentUserId;
      final sessions = context.select(
        (SessionProvider value) => value.boundUserId,
      );
      if (sessions != userId) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted ||
              !auth.isAuthenticated ||
              auth.currentUserId != userId) {
            return;
          }
          context.read<StudentProvider>().bindUser(userId);
          context.read<SessionProvider>().bindUser(userId);
        });
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
    }
    return builder(context);
  }
}
