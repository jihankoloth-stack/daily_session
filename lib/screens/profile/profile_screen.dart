import 'package:flutter/material.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/providers/student_provider.dart';
import 'package:mini_project/providers/theme_provider.dart';
import 'package:mini_project/widgets/animated_logout_button.dart';
import 'package:mini_project/widgets/app_page_body.dart';
import 'package:mini_project/widgets/profile_animations.dart';
import 'package:mini_project/widgets/profile_card.dart';
import 'package:mini_project/widgets/stored_avatar.dart';
import 'package:provider/provider.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entryController;
  bool? _reduceMotion;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion == null) {
      _reduceMotion = reduceMotion;
      if (reduceMotion) {
        _entryController.value = 1;
      } else {
        _entryController.forward();
      }
    } else if (reduceMotion && !_reduceMotion!) {
      _reduceMotion = true;
      _entryController.value = 1;
    } else {
      _reduceMotion = reduceMotion;
    }
  }

  @override
  void dispose() {
    _entryController.dispose();
    super.dispose();
  }

  Future<bool> _performLogout() async {
    final auth = context.read<AppAuthProvider>();
    return auth.logout();
  }

  void _completeLogoutNavigation() {
    if (!mounted) return;
    context.read<StudentProvider>().bindUser(null);
    context.read<SessionProvider>().bindUser(null);
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.login,
      (route) => false,
    );
  }

  Widget _buildThemeToggleCard(BuildContext context) {
    ThemeProvider? themeProvider;
    try {
      themeProvider = context.watch<ThemeProvider>();
    } catch (_) {
      return const SizedBox.shrink();
    }
    final isDark = themeProvider.isDarkMode;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : AppTheme.cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppTheme.darkBorder : AppTheme.outline,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark ? const Color(0x2E3B82F6) : const Color(0x211D4ED8),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isDark
              ? const Color(0x333B82F6)
              : AppTheme.cardSoftBlue,
          foregroundColor: isDark
              ? const Color(0xFF93C5FD)
              : AppTheme.primaryColor,
          child: Icon(
            isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
            size: 20,
          ),
        ),
        title: Text(
          isDark ? 'Dark Mode' : 'Light Mode',
          style: TextStyle(
            color: isDark ? AppTheme.darkTextPrimary : AppTheme.deepNavy,
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
        ),
        subtitle: Text(
          isDark
              ? 'Tap switch to use light theme'
              : 'Tap switch to use dark theme',
          style: TextStyle(
            color: isDark ? AppTheme.darkTextMuted : AppTheme.mutedText,
            fontSize: 12,
          ),
        ),
        trailing: Switch(
          value: isDark,
          onChanged: _loggingOut
              ? null
              : (val) => themeProvider!.setDarkMode(val),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    final profile = auth.userProfile;
    final name = auth.displayName;
    final email = profile?.email ?? auth.email ?? '';
    final photoUrl = profile?.photoUrl;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    var itemIndex = 0;

    Widget entryItem(Widget child) => ProfileEntryItem(
      controller: _entryController,
      index: itemIndex++,
      child: child,
    );

    return Scaffold(
      appBar: AnimatedProfileAppBar(
        title: 'Profile',
        controller: _entryController,
        slideKey: const ValueKey('profile-app-bar-slide'),
        enabled: !_loggingOut,
      ),
      body: AppPageBody(
        maxWidth: 520,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              entryItem(
                Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppTheme.darkSurface
                        : AppTheme.cardSoftBlue,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark ? AppTheme.darkBorder : AppTheme.outline,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isDark
                            ? const Color(0x333B82F6)
                            : const Color(0x211D4ED8),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 28,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedProfileAvatar(
                          radius: 40,
                          child: StoredAvatar(
                            backgroundColor: isDark
                                ? AppTheme.primaryColor
                                : AppTheme.deepNavy,
                            radius: 40,
                            photoPath: photoUrl,
                            child: (photoUrl == null || photoUrl.isEmpty)
                                ? Text(
                                    name.isNotEmpty
                                        ? name[0].toUpperCase()
                                        : 'U',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 38,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          name,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 24,
                            color: isDark
                                ? AppTheme.darkTextPrimary
                                : AppTheme.deepNavy,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          email.isNotEmpty ? email : 'Daily Session Manager',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? AppTheme.darkTextMuted
                                : Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Center(
                          child: AnimatedElasticPop(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0x333B82F6)
                                    : AppTheme.cardLightBlue,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                profile?.role.label ?? 'Account',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? const Color(0xFF93C5FD)
                                      : AppTheme.navyBlue,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Lock and fade menu rows while logout is in flight.
              IgnorePointer(
                ignoring: _loggingOut,
                child: AnimatedOpacity(
                  opacity: _loggingOut ? 0.6 : 1.0,
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  child: Column(
                    children: [
                      entryItem(
                        ProfileCard(
                          name: 'My Details',
                          icon: Icons.person_outline,
                          enabled: !_loggingOut,
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRoutes.mydetails,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (auth.hasPasswordProvider) ...[
                        entryItem(
                          ProfileCard(
                            name: 'Change Password',
                            icon: Icons.lock_outline,
                            enabled: !_loggingOut,
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.changePassword,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      entryItem(
                        ProfileCard(
                          name: 'Help & Support',
                          icon: Icons.help_outline,
                          enabled: !_loggingOut,
                          onTap: () =>
                              Navigator.pushNamed(context, AppRoutes.help),
                        ),
                      ),
                      const SizedBox(height: 10),
                      entryItem(
                        ProfileCard(
                          name: 'About App',
                          icon: Icons.info_outline,
                          enabled: !_loggingOut,
                          onTap: () =>
                              Navigator.pushNamed(context, AppRoutes.appabout),
                        ),
                      ),
                      const SizedBox(height: 10),
                      entryItem(_buildThemeToggleCard(context)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              entryItem(
                AnimatedLogoutButton(
                  externalLoading: auth.isLoading && !_loggingOut,
                  onLogout: _performLogout,
                  onSuccess: _completeLogoutNavigation,
                  onLoadingChanged: (loading) {
                    if (mounted) setState(() => _loggingOut = loading);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
