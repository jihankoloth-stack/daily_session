import 'package:flutter/material.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/widgets/app_page_body.dart';
import 'package:mini_project/widgets/app_snackbar.dart';
import 'package:mini_project/widgets/custom_button.dart';
import 'package:mini_project/widgets/profile_animations.dart';
import 'package:provider/provider.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  late final AnimationController _entryController;
  bool? _reduceMotion;

  bool _hideCurrent = true;
  bool _hideNew = true;
  bool _hideConfirm = true;
  bool _submitting = false;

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
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final auth = context.read<AppAuthProvider>();
    if (_submitting || auth.isLoading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _submitting = true);
    try {
      final recovery = auth.recoveringPassword;
      final success = await auth.changePassword(
        currentPassword: _currentController.text,
        newPassword: _newController.text,
      );
      if (!mounted) return;
      if (success) {
        AppSnackBar.showSuccess(context, 'Password changed successfully.');
        if (recovery) {
          Navigator.pushNamedAndRemoveUntil(
            context,
            AppRoutes.dashboardForRole(auth.role),
            (_) => false,
          );
        } else {
          Navigator.pop(context);
        }
      } else if (auth.errorMessage != null) {
        AppSnackBar.showError(context, auth.errorMessage!);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    final busy = _submitting || auth.isLoading;
    var itemIndex = 0;

    Widget entryItem(Widget child) => ProfileEntryItem(
      controller: _entryController,
      index: itemIndex++,
      child: child,
    );

    return Scaffold(
      appBar: AnimatedProfileAppBar(
        title: 'Change Password',
        controller: _entryController,
        enabled: !busy,
      ),
      body: AppPageBody(
        maxWidth: 680,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: entryItem(
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!auth.recoveringPassword) ...[
                        entryItem(
                          TextFormField(
                            controller: _currentController,
                            obscureText: _hideCurrent,
                            validator: (v) => (v ?? '').isEmpty
                                ? 'Enter your current password'
                                : null,
                            decoration: InputDecoration(
                              labelText: 'Current Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _hideCurrent = !_hideCurrent,
                                ),
                                icon: Icon(
                                  _hideCurrent
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      entryItem(
                        TextFormField(
                          controller: _newController,
                          obscureText: _hideNew,
                          validator: (v) => (v ?? '').length < 6
                              ? 'New password must be at least 6 characters'
                              : null,
                          decoration: InputDecoration(
                            labelText: 'New Password',
                            prefixIcon: const Icon(Icons.key_outlined),
                            suffixIcon: IconButton(
                              onPressed: () =>
                                  setState(() => _hideNew = !_hideNew),
                              icon: Icon(
                                _hideNew
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      entryItem(
                        TextFormField(
                          controller: _confirmController,
                          obscureText: _hideConfirm,
                          validator: (v) => v != _newController.text
                              ? 'Passwords do not match'
                              : null,
                          decoration: InputDecoration(
                            labelText: 'Confirm New Password',
                            prefixIcon: const Icon(Icons.lock_reset_outlined),
                            suffixIcon: IconButton(
                              onPressed: () =>
                                  setState(() => _hideConfirm = !_hideConfirm),
                              icon: Icon(
                                _hideConfirm
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),
                      entryItem(
                        CustomButton(
                          buttontext: 'Update Password',
                          isLoading: busy,
                          onPressed: busy ? null : _submit,
                        ),
                      ),
                    ],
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
