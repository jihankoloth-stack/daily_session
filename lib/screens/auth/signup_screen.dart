import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/core/utils/error_handler.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/widgets/app_page_body.dart';
import 'package:mini_project/widgets/custom_button.dart';
import 'package:provider/provider.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  AppAuthProvider? _auth;
  List<AdvisorOption> _advisors = const [];
  AdvisorOption? _selectedAdvisor;
  bool _loadingAdvisors = true;
  String? _advisorLoadError;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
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

  Future<void> _pickAdvisor(FormFieldState<AdvisorOption> field) async {
    if (_loadingAdvisors || _advisors.isEmpty) return;
    final picked = await showDialog<AdvisorOption>(
      context: context,
      builder: (dialogContext) => _AdvisorSearchDialog(
        advisors: _advisors,
        selectedId: _selectedAdvisor?.id,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedAdvisor = picked);
      field.didChange(picked);
    }
  }

  Future<void> _register() async {
    final auth = context.read<AppAuthProvider>();
    if (_submitting || auth.isLoading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final advisor = _selectedAdvisor;
    if (advisor == null) return;

    setState(() => _submitting = true);
    try {
      final success = await auth.registerNormalUser(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        phone: _phoneController.text.trim(),
        advisorId: advisor.id,
      );
      if (!mounted) return;
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              auth.signupMessage ??
                  'Account created successfully. Please log in.',
            ),
            backgroundColor: AppTheme.completedGreenText,
          ),
        );
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.login,
          (route) => false,
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    final busy = _submitting || auth.isLoading;
    final needsRetry = auth.needsProfileCompletion;
    final canSubmit = !busy && !_loadingAdvisors && _advisors.isNotEmpty;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && auth.needsProfileCompletion) {
          unawaited(auth.cancelIncompleteSignup());
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: AppTheme.navyBlue,
          iconTheme: const IconThemeData(color: AppTheme.navyBlue),
          elevation: 0,
        ),
        body: AuthPageBody(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Text(
                            'Create Account',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 32,
                              color: AppTheme.primaryColor,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Register as a Student / Normal User',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: AppTheme.navyBlue,
                            ),
                          ),
                          const SizedBox(height: 24),
                          if (auth.errorMessage != null &&
                              auth.errorMessage!.isNotEmpty) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.errorBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppTheme.errorRed.withValues(
                                    alpha: 0.35,
                                  ),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.error_outline,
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
                          TextFormField(
                            controller: _nameController,
                            enabled: !busy,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            validator: (value) {
                              if ((value?.trim() ?? '').length < 2) {
                                return 'Please enter your full name';
                              }
                              return null;
                            },
                            decoration: const InputDecoration(
                              hintText: 'Enter your full name',
                              labelText: 'Full Name',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _emailController,
                            enabled: !busy && !needsRetry,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            validator: (value) {
                              final text = value?.trim() ?? '';
                              if (text.isEmpty) {
                                return 'Please enter your email';
                              }
                              if (!text.contains('@') || !text.contains('.')) {
                                return 'Please enter a valid email address';
                              }
                              return null;
                            },
                            decoration: const InputDecoration(
                              hintText: 'you@example.com',
                              labelText: 'Email Address',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _phoneController,
                            enabled: !busy,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.next,
                            validator: (value) {
                              final text = value?.trim() ?? '';
                              if (text.isEmpty) return null;
                              final digits = text.replaceAll(
                                RegExp(r'\D'),
                                '',
                              );
                              if (digits.length < 7) {
                                return 'Please enter a valid phone number';
                              }
                              return null;
                            },
                            decoration: const InputDecoration(
                              hintText: 'Phone Number (Optional)',
                              labelText: 'Phone Number',
                              prefixIcon: Icon(Icons.phone_outlined),
                            ),
                          ),
                          const SizedBox(height: 14),
                          FormField<AdvisorOption>(
                            initialValue: _selectedAdvisor,
                            validator: (value) {
                              if (value == null) {
                                return 'Please select your advisor';
                              }
                              return null;
                            },
                            builder: (field) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: busy || _loadingAdvisors
                                      ? null
                                      : () => _pickAdvisor(field),
                                  child: InputDecorator(
                                    decoration: InputDecoration(
                                      labelText: 'Select Your Advisor',
                                      hintText: 'Choose an active advisor',
                                      prefixIcon: const Icon(
                                        Icons.supervisor_account_outlined,
                                      ),
                                      suffixIcon: _loadingAdvisors
                                          ? const Padding(
                                              padding: EdgeInsets.all(12),
                                              child: SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              ),
                                            )
                                          : const Icon(Icons.arrow_drop_down),
                                      errorText: field.errorText,
                                    ),
                                    child: Text(
                                      _loadingAdvisors
                                          ? 'Loading active advisors...'
                                          : (_selectedAdvisor?.name ??
                                                (_advisors.isEmpty
                                                    ? 'No active advisors available'
                                                    : 'Tap to search & select advisor')),
                                      style: TextStyle(
                                        color: _selectedAdvisor != null
                                            ? AppTheme.deepNavy
                                            : AppTheme.mutedText,
                                        fontWeight: _selectedAdvisor != null
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                ),
                                if (_advisorLoadError != null) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _advisorLoadError!,
                                          style: const TextStyle(
                                            color: AppTheme.errorRed,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: busy ? null : _loadAdvisors,
                                        child: const Text('Retry'),
                                      ),
                                    ],
                                  ),
                                ] else if (!_loadingAdvisors &&
                                    _advisors.isEmpty) ...[
                                  const SizedBox(height: 6),
                                  const Text(
                                    'No active advisors are currently available. Please contact the Administrator.',
                                    style: TextStyle(
                                      color: AppTheme.errorRed,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (!needsRetry) ...[
                            TextFormField(
                              controller: _passwordController,
                              enabled: !busy,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.next,
                              validator: (value) {
                                if ((value ?? '').length < 6) {
                                  return 'Password must be at least 6 characters';
                                }
                                return null;
                              },
                              decoration: InputDecoration(
                                hintText: 'At least 6 characters',
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  onPressed: busy
                                      ? null
                                      : () => setState(
                                          () => _obscurePassword =
                                              !_obscurePassword,
                                        ),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _confirmController,
                              enabled: !busy,
                              obscureText: _obscureConfirm,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) =>
                                  canSubmit ? _register() : null,
                              validator: (value) {
                                if (value != _passwordController.text) {
                                  return 'Passwords do not match';
                                }
                                return null;
                              },
                              decoration: InputDecoration(
                                hintText: 'Re-enter your password',
                                labelText: 'Confirm Password',
                                prefixIcon: const Icon(
                                  Icons.lock_reset_outlined,
                                ),
                                suffixIcon: IconButton(
                                  onPressed: busy
                                      ? null
                                      : () => setState(
                                          () => _obscureConfirm =
                                              !_obscureConfirm,
                                        ),
                                  icon: Icon(
                                    _obscureConfirm
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 24),
                          CustomButton(
                            buttontext: needsRetry
                                ? 'Retry Profile Setup'
                                : 'Create Account',
                            backgroundColor: AppTheme.primaryColor,
                            isLoading: busy,
                            onPressed: canSubmit ? _register : null,
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text(
                                'Already have an account?',
                                style: TextStyle(color: AppTheme.navyBlue),
                              ),
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () async {
                                        if (auth.needsProfileCompletion) {
                                          await auth.cancelIncompleteSignup();
                                        }
                                        if (context.mounted) {
                                          Navigator.pop(context);
                                        }
                                      },
                                child: const Text(
                                  'Login',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdvisorSearchDialog extends StatefulWidget {
  const _AdvisorSearchDialog({required this.advisors, this.selectedId});

  final List<AdvisorOption> advisors;
  final String? selectedId;

  @override
  State<_AdvisorSearchDialog> createState() => _AdvisorSearchDialogState();
}

class _AdvisorSearchDialogState extends State<_AdvisorSearchDialog> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final normalized = _query.trim().toLowerCase();
    final filtered = normalized.isEmpty
        ? widget.advisors
        : widget.advisors
              .where((a) => a.name.toLowerCase().contains(normalized))
              .toList();

    return AlertDialog(
      title: const Text('Select Your Advisor'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _searchController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Search advisor by name...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'No matching active advisors found.',
                        style: TextStyle(color: AppTheme.mutedText),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final advisor = filtered[index];
                        final selected = advisor.id == widget.selectedId;
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          selected: selected,
                          selectedTileColor: AppTheme.cardSoftBlue,
                          leading: const Icon(Icons.person_outline),
                          title: Text(advisor.name),
                          trailing: selected
                              ? const Icon(
                                  Icons.check_circle,
                                  color: AppTheme.primaryColor,
                                )
                              : null,
                          onTap: () => Navigator.pop(context, advisor),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
