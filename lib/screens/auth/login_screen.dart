import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/auth_constants.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/widgets/animated_auth_button.dart';
import 'package:mini_project/widgets/animated_text_field.dart';
import 'package:mini_project/widgets/app_snackbar.dart';
import 'package:mini_project/widgets/auth_layout.dart';
import 'package:provider/provider.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _submitKey = GlobalKey<AnimatedAuthButtonState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  late final AnimationController _entryController;
  bool _obscurePassword = true;
  bool _submitting = false;
  bool _buttonBusy = false;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..forward();
    _loadRememberedEmail();
  }

  Future<void> _loadRememberedEmail() async {
    final auth = context.read<AppAuthProvider>();
    final saved = await auth.getRememberedEmail();
    if (saved != null && saved.isNotEmpty && mounted) {
      _emailController.text = saved;
    }
  }

  @override
  void dispose() {
    _entryController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<bool> _login() async {
    final auth = context.read<AppAuthProvider>();
    if (_submitting || auth.isLoading || auth.isProfileLoading) return false;
    if (!(_formKey.currentState?.validate() ?? false)) return false;

    setState(() => _submitting = true);
    try {
      final success = await auth.login(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (!mounted) return false;
      return success && auth.isAuthorized;
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _onLoginSuccess() {
    if (!mounted) return;
    final auth = context.read<AppAuthProvider>();
    AppSnackBar.showSuccess(context, 'Signed in successfully');
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.dashboardForRole(auth.role),
      (route) => false,
    );
  }

  void _onLoginError() {
    if (!mounted) return;
    final auth = context.read<AppAuthProvider>();
    final msg = auth.errorMessage ?? '';
    final lower = msg.toLowerCase();

    if (lower.contains('unable to reach') ||
        lower.contains('connection') ||
        lower.contains('timed out')) {
      AppSnackBar.showError(
        context,
        'No internet connection. Please try again.',
      );
    } else if (auth.canResendConfirmation) {
      AppSnackBar.showError(
        context,
        'Please verify your email address before signing in.',
      );
    } else if (msg == 'Incorrect email or password.' || msg.isEmpty) {
      AppSnackBar.showError(context, 'Wrong email or password');
    } else {
      AppSnackBar.showError(
        context,
        'Sign in could not be completed. Please review the alert.',
      );
    }
  }

  Future<void> _resendConfirmation() async {
    final auth = context.read<AppAuthProvider>();
    if (_submitting || auth.isLoading || auth.resendCooldownSeconds > 0) {
      return;
    }
    final email = _emailController.text.trim().isNotEmpty
        ? _emailController.text.trim()
        : (auth.pendingConfirmationEmail ?? '');
    if (email.isEmpty) return;

    setState(() => _submitting = true);
    try {
      await auth.resendConfirmationEmail(email);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    final busy =
        _buttonBusy || _submitting || auth.isLoading || auth.isProfileLoading;
    final errorMessage = auth.errorMessage;
    final signupMessage = auth.signupMessage;
    final cooldown = auth.resendCooldownSeconds;
    final showResend =
        auth.canResendConfirmation &&
        (_emailController.text.trim().isNotEmpty ||
            (auth.pendingConfirmationEmail?.isNotEmpty ?? false));

    final width = MediaQuery.sizeOf(context).width;
    final titleSize = AuthLayout.scaledFont(width, min: 26, max: 32);
    final subtitleSize = AuthLayout.scaledFont(width, min: 15, max: 17);

    const totalItems = 6;

    return AuthLayout(
      isSignup: false,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Lock inputs and fade form gently while sign-in is in progress.
            IgnorePointer(
              ignoring: busy,
              child: AnimatedOpacity(
                opacity: busy ? 0.6 : 1.0,
                duration: const Duration(milliseconds: 200),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AuthStaggerItem(
                      controller: _entryController,
                      index: 0,
                      totalItems: totalItems,
                      child: Column(
                        children: [
                          Text(
                            'Welcome Back!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: titleSize,
                              height: 1.12,
                              letterSpacing: -0.6,
                              color: AuthConstants.primaryBlue,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Sign in to continue',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: subtitleSize,
                              color: AuthConstants.brandNavy,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (signupMessage != null &&
                        signupMessage.isNotEmpty &&
                        (errorMessage == null || errorMessage.isEmpty)) ...[
                      _AuthFeedbackBanner(
                        message: signupMessage,
                        icon: Icons.check_circle_outline_rounded,
                        backgroundColor: AppTheme.completedGreenBg,
                        foregroundColor: AppTheme.completedGreenText,
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (errorMessage != null && errorMessage.isNotEmpty) ...[
                      _AuthFeedbackBanner(
                        message: errorMessage,
                        icon: Icons.error_outline_rounded,
                        backgroundColor: AppTheme.errorBg,
                        foregroundColor: AppTheme.errorRed,
                        borderColor: AppTheme.errorRed.withValues(alpha: 0.35),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (showResend) ...[
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: (busy || cooldown > 0)
                              ? null
                              : _resendConfirmation,
                          icon: const Icon(
                            Icons.mark_email_unread_outlined,
                            size: 18,
                          ),
                          label: Text(
                            cooldown > 0
                                ? 'Resend Confirmation Email (${cooldown}s)'
                                : 'Resend Confirmation Email',
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    AuthStaggerItem(
                      controller: _entryController,
                      index: 1,
                      totalItems: totalItems,
                      child: AnimatedTextField(
                        controller: _emailController,
                        enabled: !busy,
                        labelText: 'Email Address',
                        hintText: 'Email Address',
                        prefixIcon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        liveValidator: (value) {
                          final t = value.trim();
                          return t.contains('@') && t.contains('.');
                        },
                        validator: (value) {
                          final text = value?.trim() ?? '';
                          if (text.isEmpty) return 'Please enter your email';
                          if (!text.contains('@') || !text.contains('.')) {
                            return 'Please enter a valid email address';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    AuthStaggerItem(
                      controller: _entryController,
                      index: 2,
                      totalItems: totalItems,
                      child: AnimatedTextField(
                        controller: _passwordController,
                        enabled: !busy,
                        labelText: 'Password',
                        hintText: 'Password',
                        prefixIcon: Icons.key_outlined,
                        obscureText: _obscurePassword,
                        enablePasswordToggle: true,
                        onToggleObscure: () {
                          setState(
                            () => _obscurePassword = !_obscurePassword,
                          );
                        },
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: busy
                            ? null
                            : (_) => _submitKey.currentState?.triggerSubmit(),
                        liveValidator: (value) => value.length >= 6,
                        validator: (value) {
                          if ((value ?? '').isEmpty) {
                            return 'Please enter your password';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(height: 4),
                    AuthStaggerItem(
                      controller: _entryController,
                      index: 3,
                      totalItems: totalItems,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: AnimatedAuthLink(
                          label: 'Forgot Password?',
                          color: AuthConstants.brandNavy,
                          hoverColor: AuthConstants.primaryBlue,
                          fontWeight: FontWeight.w600,
                          enabled: !busy,
                          onTap: () {
                            Navigator.pushNamed(
                              context,
                              AppRoutes.forgotPassword,
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            AuthStaggerItem(
              controller: _entryController,
              index: 4,
              totalItems: totalItems,
              child: AnimatedAuthButton(
                key: _submitKey,
                label: 'Login',
                color: AuthConstants.brandNavy,
                externalLoading: busy,
                onLoadingChanged: (loading) {
                  if (mounted && _buttonBusy != loading) {
                    setState(() => _buttonBusy = loading);
                  }
                },
                validateBeforeSubmit: () =>
                    _formKey.currentState?.validate() ?? false,
                onPressed: _submitting ? null : _login,
                onSuccess: _onLoginSuccess,
                onError: _onLoginError,
              ),
            ),
            const SizedBox(height: 14),
            IgnorePointer(
              ignoring: busy,
              child: AnimatedOpacity(
                opacity: busy ? 0.6 : 1.0,
                duration: const Duration(milliseconds: 200),
                child: AuthStaggerItem(
                  controller: _entryController,
                  index: 5,
                  totalItems: totalItems,
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        "Don't have an account?",
                        style: TextStyle(
                          color: AuthConstants.brandNavy,
                          fontSize: 14,
                        ),
                      ),
                      AnimatedAuthLink(
                        label: 'Sign Up',
                        color: AuthConstants.primaryBlue,
                        hoverColor: AuthConstants.brandNavy,
                        fontWeight: FontWeight.w800,
                        enabled: !busy,
                        onTap: () {
                          Navigator.pushNamed(context, AppRoutes.signup);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthFeedbackBanner extends StatelessWidget {
  const _AuthFeedbackBanner({
    required this.message,
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    this.borderColor,
  });

  final String message;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: foregroundColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: foregroundColor,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
