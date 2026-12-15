import 'package:mini_project/widgets/stored_avatar.dart';
import 'package:mini_project/widgets/app_page_body.dart';
import 'package:flutter/material.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/providers/student_provider.dart';
import 'package:mini_project/widgets/confirm_dialog.dart';
import 'package:mini_project/widgets/profile_card.dart';
import 'package:provider/provider.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Logout',
      message: 'Are you sure you want to log out of your account?',
      confirmLabel: 'Logout',
      confirmColor: AppTheme.primaryColor,
    );
    if (!confirmed || !context.mounted) return;

    final auth = context.read<AppAuthProvider>();
    final success = await auth.logout();
    if (!context.mounted) return;
    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage ?? 'Unable to sign out.')),
      );
      return;
    }
    context.read<StudentProvider>().bindUser(null);
    context.read<SessionProvider>().bindUser(null);

    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.login,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    final profile = auth.userProfile;
    final name = auth.displayName;
    final email = profile?.email ?? auth.email ?? '';
    final photoUrl = profile?.photoUrl;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: AppPageBody(
        maxWidth: 680,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Card(
                color: AppTheme.cardSoftBlue,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 28,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      StoredAvatar(
                        backgroundColor: AppTheme.deepNavy,
                        radius: 40,
                        photoPath: photoUrl,
                        child: (photoUrl == null || photoUrl.isEmpty)
                            ? Text(
                                name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 38,
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 24,
                          color: AppTheme.deepNavy,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        email.isNotEmpty ? email : 'Daily Session Manager',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w500,
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.cardLightBlue,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          profile?.role.label ?? 'Account',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.navyBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ProfileCard(
                name: 'My Details',
                icon: Icons.person_outline,
                onTap: () => Navigator.pushNamed(context, AppRoutes.mydetails),
              ),
              if (auth.hasPasswordProvider)
                ProfileCard(
                  name: 'Change Password',
                  icon: Icons.lock_outline,
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.changePassword),
                ),
              ProfileCard(
                name: 'Help & Support',
                icon: Icons.help_outline,
                onTap: () => Navigator.pushNamed(context, AppRoutes.help),
              ),
              ProfileCard(
                name: 'About App',
                icon: Icons.info_outline,
                onTap: () => Navigator.pushNamed(context, AppRoutes.appabout),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: auth.isLoading ? null : () => _logout(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.logout),
                  label: const Text(
                    'Logout',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
