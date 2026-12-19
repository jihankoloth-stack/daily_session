import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/widgets/app_page_body.dart';
import 'package:mini_project/widgets/app_snackbar.dart';
import 'package:mini_project/widgets/custom_button.dart';
import 'package:mini_project/widgets/profile_animations.dart';
import 'package:mini_project/widgets/stored_avatar.dart';
import 'package:provider/provider.dart';

class MyDetailsScreen extends StatefulWidget {
  const MyDetailsScreen({super.key});

  @override
  State<MyDetailsScreen> createState() => _MyDetailsScreenState();
}

class _MyDetailsScreenState extends State<MyDetailsScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  late final AnimationController _entryController;
  bool? _reduceMotion;
  XFile? _pickedImage;
  Uint8List? _preview;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AppAuthProvider>();
    _nameController = TextEditingController(text: auth.displayName);
    _emailController = TextEditingController(
      text: auth.userProfile?.email ?? auth.email ?? '',
    );
    _phoneController = TextEditingController(
      text: auth.userProfile?.phone ?? '',
    );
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
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
      maxWidth: 600,
    );
    if (picked != null && mounted) {
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pickedImage = picked;
        _preview = bytes;
      });
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final auth = context.read<AppAuthProvider>();
    final oldEmail = auth.userProfile?.email ?? '';
    final newEmail = _emailController.text.trim();

    final success = await auth.updateProfile(
      name: _nameController.text.trim(),
      email: newEmail,
      phone: _phoneController.text.trim(),
      imageFile: _pickedImage,
    );
    if (!mounted) return;
    if (success) {
      final emailChanged = newEmail.isNotEmpty && newEmail != oldEmail;
      AppSnackBar.showSuccess(
        context,
        emailChanged
            ? 'Profile updated! Verification email sent to $newEmail to finalize email change.'
            : 'Profile updated successfully.',
      );
      Navigator.pop(context);
    } else if (auth.errorMessage != null) {
      AppSnackBar.showError(context, auth.errorMessage!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    final profile = auth.userProfile;
    final photoUrl = profile?.photoUrl;
    var itemIndex = 0;

    Widget entryItem(Widget child) => ProfileEntryItem(
      controller: _entryController,
      index: itemIndex++,
      child: child,
    );

    return Scaffold(
      appBar: AnimatedProfileAppBar(
        title: 'My Details',
        controller: _entryController,
        enabled: !auth.isLoading,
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
                    children: [
                      AnimatedProfileAvatar(
                        radius: 56,
                        child: Stack(
                          children: [
                            StoredAvatar(
                              radius: 56,
                              backgroundColor: AppTheme.navyBlue,
                              photoPath: photoUrl,
                              preview: _preview == null
                                  ? null
                                  : MemoryImage(_preview!),
                              child:
                                  (_pickedImage == null &&
                                      (photoUrl == null || photoUrl.isEmpty))
                                  ? const Icon(
                                      Icons.person,
                                      size: 52,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: CircleAvatar(
                                radius: 18,
                                backgroundColor: AppTheme.primaryColor,
                                child: IconButton(
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(
                                    Icons.camera_alt,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                  onPressed: _pickImage,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      entryItem(
                        TextFormField(
                          controller: _nameController,
                          textCapitalization: TextCapitalization.words,
                          validator: (value) {
                            if ((value?.trim() ?? '').length < 2) {
                              return 'Name must be at least 2 characters';
                            }
                            return null;
                          },
                          decoration: const InputDecoration(
                            labelText: 'Full Name',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      entryItem(
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          validator: (value) {
                            final text = value?.trim() ?? '';
                            if (text.isEmpty || !text.contains('@')) {
                              return 'Enter a valid email address';
                            }
                            return null;
                          },
                          decoration: const InputDecoration(
                            labelText: 'Email Address',
                            prefixIcon: Icon(Icons.email_outlined),
                            helperText:
                                'Changing email sends a verification link to the new address.',
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      entryItem(
                        TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          validator: (value) {
                            final text = value?.trim() ?? '';
                            if (text.isEmpty) return null;
                            final digits = text.replaceAll(RegExp(r'\D'), '');
                            if (digits.length < 7) {
                              return 'Enter a valid phone number';
                            }
                            return null;
                          },
                          decoration: const InputDecoration(
                            labelText: 'Phone Number',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (profile != null)
                        entryItem(
                          Card(
                            color: AppTheme.cardSoftBlue,
                            child: ListTile(
                              leading: const Icon(
                                Icons.calendar_today_outlined,
                                color: AppTheme.navyBlue,
                              ),
                              title: const Text('Member Since'),
                              subtitle: Text(
                                DateTimeUtils.formatLongDate(profile.createdAt),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 28),
                      entryItem(
                        CustomButton(
                          buttontext: 'Save Changes',
                          isLoading: auth.isLoading,
                          onPressed: _save,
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
