import 'package:mini_project/widgets/stored_avatar.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/models/student_model.dart';
import 'package:mini_project/providers/student_provider.dart';
import 'package:provider/provider.dart';

Future<void> showStudentFormSheet({
  required BuildContext context,
  StudentModel? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _StudentFormSheet(existing: existing),
  );
}

class _StudentFormSheet extends StatefulWidget {
  final StudentModel? existing;

  const _StudentFormSheet({this.existing});

  @override
  State<_StudentFormSheet> createState() => _StudentFormSheetState();
}

class _StudentFormSheetState extends State<_StudentFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  late bool _isActive;
  XFile? _pickedImage;
  Uint8List? _preview;
  bool _clearPhoto = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _emailController = TextEditingController(
      text: widget.existing?.email ?? '',
    );
    _phoneController = TextEditingController(
      text: widget.existing?.phone ?? '',
    );
    _isActive = widget.existing?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
      maxWidth: 512,
    );
    if (file != null && mounted) {
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pickedImage = file;
        _preview = bytes;
        _clearPhoto = false;
      });
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final provider = context.read<StudentProvider>();

    final bool ok;
    if (_isEditing) {
      ok = await provider.updateStudent(
        student: widget.existing!,
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        imageFile: _pickedImage,
        clearPhoto: _clearPhoto,
        isActive: _isActive,
      );
    } else {
      ok = await provider.addStudent(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        imageFile: _pickedImage,
        isActive: _isActive,
      );
    }

    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing ? 'Student updated.' : 'Student added successfully.',
          ),
          backgroundColor: AppTheme.completedGreenText,
        ),
      );
    } else if (provider.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(provider.errorMessage!),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentProvider>();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final existingPhoto = _clearPhoto ? null : widget.existing?.photoUrl;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                _isEditing ? 'Edit Student' : 'Add New Student',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navyBlue,
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Stack(
                  children: [
                    StoredAvatar(
                      radius: 40,
                      backgroundColor: AppTheme.cardLightBlue,
                      photoPath: _clearPhoto ? null : existingPhoto,
                      preview: _preview == null ? null : MemoryImage(_preview!),
                      child:
                          (_pickedImage == null &&
                              (existingPhoto == null || existingPhoto.isEmpty))
                          ? const Icon(
                              Icons.person,
                              size: 40,
                              color: AppTheme.navyBlue,
                            )
                          : null,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: AppTheme.primaryColor,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          onPressed: _pickImage,
                          icon: const Icon(
                            Icons.camera_alt,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_pickedImage != null ||
                  (existingPhoto != null && existingPhoto.isNotEmpty))
                TextButton(
                  onPressed: () {
                    setState(() {
                      _pickedImage = null;
                      _preview = null;
                      _clearPhoto = true;
                    });
                  },
                  child: const Text('Remove Photo'),
                ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                validator: (value) {
                  if ((value?.trim() ?? '').isEmpty) {
                    return 'Student name is required';
                  }
                  return null;
                },
                decoration: const InputDecoration(
                  labelText: 'Student Name *',
                  hintText: 'e.g. Muhammed Jihan',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isNotEmpty &&
                      (!text.contains('@') || !text.contains('.'))) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
                decoration: const InputDecoration(
                  labelText: 'Email (Optional)',
                  hintText: 'student@example.com',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number (Optional)',
                  hintText: '+91 9876543210',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 10),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Active Student',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Inactive students are kept in records but flagged in schedulers.',
                  style: TextStyle(fontSize: 12),
                ),
                value: _isActive,
                onChanged: (val) => setState(() => _isActive = val),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: provider.isMutating ? null : _save,
                  child: provider.isMutating
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Text(_isEditing ? 'Update Student' : 'Add Student'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
