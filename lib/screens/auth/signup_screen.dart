import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/auth_constants.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/core/utils/error_handler.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/widgets/advisor_picker.dart';
import 'package:mini_project/widgets/animated_auth_button.dart';
import 'package:mini_project/widgets/animated_text_field.dart';
import 'package:mini_project/widgets/app_snackbar.dart';
import 'package:mini_project/widgets/auth_layout.dart';
import 'package:provider/provider.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _submitKey = GlobalKey<AnimatedAuthButtonState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  late final AnimationController _entryController;
  AppAuthProvider? _auth;
  List<AdvisorOption> _advisors = const [];
  AdvisorOption? _selectedAdvisor;
  bool _loadingAdvisors = true;
  String? _advisorLoadError;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  bool _buttonBusy = false;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    )..forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _auth = context.read<AppAuthProvider>();
      unawaited(_loadAdvisors());
    });
  }

  @override
  void dispose() {
    if (_auth?.needsProfileCompletion == true) {
      unawaited(_auth!.cancelIncompleteSignup());
    }
    _entryController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _loadAdvisors() async {
    if (!mounted) return;
    setState(() {
      _loadingAdvisors = true;
      _advisorLoadError = null;
    });
    try {
      final advisors = await context
          .read<AppAuthProvider>()
          .fetchActiveAdvisors();
      if (!mounted) return;
      setState(() {
        _advisors = advisors;
        _loadingAdvisors = false;
        if (_selectedAdvisor != null &&
            !advisors.any((a) => a.id == _selectedAdvisor!.id)) {
          _selectedAdvisor = null;
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _advisors = const [];
        _loadingAdvisors = false;
        _advisorLoadError = error is AssertionError
            ? 'Unable to load advisors right now.'
            : ErrorHandler.getMessage(error);
      });
    }
  }

  Future<bool> _register() async {
    final auth = context.read<AppAuthProvider>();
    if (_submitting || auth.isLoading) return false;
    if (!(_formKey.currentState?.validate() ?? false)) return false;
    final advisor = _selectedAdvisor;
    if (advisor == null) return false;

    setState(() => _submitting = true);
    try {
      final success = await auth.registerNormalUser(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        phone: _phoneController.text.trim(),
        advisorId: advisor.id,
      );
      if (!mounted) return false;
      return success;
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _onSignupSuccess() {
    if (!mounted) return;
    AppSnackBar.showSuccess(context, 'Account created successfully');
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.login,
      (route) => false,
    );
  }

  void _onSignupError() {
    if (!mounted) return;
    final msg = (context.read<AppAuthProvider>().errorMessage ?? '')
        .toLowerCase();
    if (msg.contains('unable to reach') ||
        msg.contains('connection') ||
        msg.contains('timed out')) {
      AppSnackBar.showError(
        context,
        'No internet connection. Please try again.',
      );
    } else {
      AppSnackBar.showError(
        context,
        'Could not create account. Please try again.',
      );
    }
  }

  Future<void> _goBackToLogin() async {
    final auth = context.read<AppAuthProvider>();
    if (auth.needsProfileCompletion) {
      await auth.cancelIncompleteSignup();
    }
    if (!mounted) return;
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, AppRoutes.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    final busy = _buttonBusy || _submitting || auth.isLoading;
    final needsRetry = auth.needsProfileCompletion;
    final canSubmit = !busy && !_loadingAdvisors && _advisors.isNotEmpty;
    final canSubmitAction =
        !_submitting && !auth.isLoading && !_loadingAdvisors && _advisors.isNotEmpty;

    final width = MediaQuery.sizeOf(context).width;
    final titleSize = AuthLayout.scaledFont(width, min: 26, max: 31);
    final subtitleSize = AuthLayout.scaledFont(width, min: 13.5, max: 15);
    const totalItems = 9;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && auth.needsProfileCompletion) {
          unawaited(auth.cancelIncompleteSignup());
        }
      },
      child: AuthLayout(
        isSignup: true,
        onBackPressed: busy ? null : _goBackToLogin,
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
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
                              'Create Account',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: titleSize,
                                color: AuthConstants.primaryBlue,
                                height: 1.12,
                                letterSpacing: -0.6,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Register as a Student / Normal User',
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
                      const SizedBox(height: 22),
                      if (auth.errorMessage != null &&
                          auth.errorMessage!.isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.errorBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppTheme.errorRed.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: AppTheme.errorRed,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  auth.errorMessage!,
                                  style: const TextStyle(
                                    color: AppTheme.errorRed,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      AuthStaggerItem(
                        controller: _entryController,
                        index: 1,
                        totalItems: totalItems,
                        child: AnimatedTextField(
                          controller: _nameController,
                          enabled: !busy,
                          labelText: 'Full Name',
                          hintText: 'Enter your full name',
                          prefixIcon: Icons.person_outline_rounded,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          liveValidator: (value) => value.trim().length >= 2,
                          validator: (value) {
                            if ((value?.trim() ?? '').length < 2) {
                              return 'Please enter your full name';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                      AuthStaggerItem(
                        controller: _entryController,
                        index: 2,
                        totalItems: totalItems,
                        child: AnimatedTextField(
                          controller: _emailController,
                          enabled: !busy && !needsRetry,
                          labelText: 'Email Address',
                          hintText: 'you@example.com',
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
                      const SizedBox(height: 14),
                      AuthStaggerItem(
                        controller: _entryController,
                        index: 3,
                        totalItems: totalItems,
                        child: AnimatedTextField(
                          controller: _phoneController,
                          enabled: !busy,
                          labelText: 'Phone Number',
                          hintText: 'Phone Number (Optional)',
                          prefixIcon: Icons.phone_outlined,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          liveValidator: (value) {
                            final digits = value.replaceAll(RegExp(r'\D'), '');
                            return digits.length >= 10;
                          },
                          validator: (value) {
                            final text = value?.trim() ?? '';
                            if (text.isEmpty) return null;
                            final digits = text.replaceAll(RegExp(r'\D'), '');
                            if (digits.length < 7) {
                              return 'Please enter a valid phone number';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                      AuthStaggerItem(
                        controller: _entryController,
                        index: 4,
                        totalItems: totalItems,
                        child: AdvisorPickerField(
                          advisors: _advisors,
                          selectedAdvisor: _selectedAdvisor,
                          loadingAdvisors: _loadingAdvisors,
                          enabled: !busy,
                          advisorLoadError: _advisorLoadError,
                          onRetry: _loadAdvisors,
                          onChanged: (picked) {
                            setState(() => _selectedAdvisor = picked);
                          },
                        ),
                      ),
                      if (!needsRetry) ...[
                        const SizedBox(height: 14),
                        AuthStaggerItem(
                          controller: _entryController,
                          index: 5,
                          totalItems: totalItems,
                          child: AnimatedTextField(
                            controller: _passwordController,
                            enabled: !busy,
                            labelText: 'Password',
                            hintText: 'At least 6 characters',
                            prefixIcon: Icons.lock_outline_rounded,
                            obscureText: _obscurePassword,
                            enablePasswordToggle: true,
                            onToggleObscure: () {
                              setState(
                                () => _obscurePassword = !_obscurePassword,
                              );
                            },
                            textInputAction: TextInputAction.next,
                            liveValidator: (value) => value.length >= 6,
                            validator: (value) {
                              if ((value ?? '').length < 6) {
                                return 'Password must be at least 6 characters';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(height: 14),
                        AuthStaggerItem(
                          controller: _entryController,
                          index: 6,
                          totalItems: totalItems,
                          child: AnimatedTextField(
                            controller: _confirmController,
                            enabled: !busy,
                            labelText: 'Confirm Password',
                            hintText: 'Re-enter your password',
                            prefixIcon: Icons.lock_reset_outlined,
                            obscureText: _obscureConfirm,
                            enablePasswordToggle: true,
                            onToggleObscure: () {
                              setState(
                                () => _obscureConfirm = !_obscureConfirm,
                              );
                            },
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => canSubmit
                                ? _submitKey.currentState?.triggerSubmit()
                                : null,
                            liveValidator: (value) =>
                                value.isNotEmpty &&
                                value == _passwordController.text,
                            validator: (value) {
                              if (value != _passwordController.text) {
                                return 'Passwords do not match';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              AuthStaggerItem(
                controller: _entryController,
                index: 7,
                totalItems: totalItems,
                child: AnimatedAuthButton(
                  key: _submitKey,
                  label: needsRetry ? 'Retry Profile Setup' : 'Create Account',
                  color: AuthConstants.primaryBlue,
                  externalLoading: busy,
                  onLoadingChanged: (loading) {
                    if (mounted && _buttonBusy != loading) {
                      setState(() => _buttonBusy = loading);
                    }
                  },
                  validateBeforeSubmit: () =>
                      _formKey.currentState?.validate() ?? false,
                  onPressed: canSubmitAction ? _register : null,
                  onSuccess: _onSignupSuccess,
                  onError: _onSignupError,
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
                    index: 8,
                    totalItems: totalItems,
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Already have an account?',
                          style: TextStyle(
                            color: AuthConstants.brandNavy,
                            fontSize: 14,
                          ),
                        ),
                        AnimatedAuthLink(
                          label: 'Login',
                          color: AuthConstants.primaryBlue,
                          hoverColor: AuthConstants.brandNavy,
                          fontWeight: FontWeight.w800,
                          enabled: !busy,
                          onTap: _goBackToLogin,
                        ),
                      ],
                    ),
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
