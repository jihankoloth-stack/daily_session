import 'dart:async';
import 'package:image_picker/image_picker.dart';

import 'package:flutter/foundation.dart';
import 'package:mini_project/core/utils/error_handler.dart';
import 'package:mini_project/models/student_model.dart';
import 'package:mini_project/services/storage_service.dart';
import 'package:mini_project/services/student_service.dart';

class StudentProvider extends ChangeNotifier {
  final StudentService? _studentServiceOverride;
  final StorageService? _storageServiceOverride;

  StudentService? _studentService;
  StorageService? _storageService;

  StreamSubscription<List<StudentModel>>? _sub;
  String? _boundUserId;

  List<StudentModel> _students = [];
  bool _isLoading = false;
  bool _isMutating = false;
  String? _errorMessage;
  String _searchQuery = '';
  bool _activeOnly = false;

  StudentProvider({
    StudentService? studentService,
    StorageService? storageService,
  }) : _studentServiceOverride = studentService,
       _storageServiceOverride = storageService;

  StudentService get _service =>
      _studentService ??= (_studentServiceOverride ?? StudentService());
  StorageService get _storage =>
      _storageService ??= (_storageServiceOverride ?? StorageService());

  List<StudentModel> get allStudents => _students;
  List<StudentModel> get activeStudents =>
      _students.where((s) => s.isActive).toList();

  List<StudentModel> get filteredStudents {
    final query = _searchQuery.trim().toLowerCase();
    return _students.where((student) {
      if (_activeOnly && !student.isActive) return false;
      if (query.isEmpty) return true;
      return student.name.toLowerCase().contains(query) ||
          (student.email?.toLowerCase().contains(query) ?? false) ||
          (student.phone?.toLowerCase().contains(query) ?? false);
    }).toList();
  }

  bool get isLoading => _isLoading;
  bool get isMutating => _isMutating;
  String? get errorMessage => _errorMessage;
  String get searchQuery => _searchQuery;
  bool get activeOnly => _activeOnly;

  void bindUser(String? userId) {
    if (_boundUserId == userId) return;
    _boundUserId = userId;
    _sub?.cancel();
    _students = [];

    if (userId == null) {
      _isLoading = false;
      _errorMessage = null;
      notifyListeners();
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    _sub = _service
        .watchStudents(userId)
        .listen(
          (list) {
            if (_boundUserId != userId) return;
            _students = list;
            _isLoading = false;
            _errorMessage = null;
            notifyListeners();
          },
          onError: (Object error) {
            if (_boundUserId != userId) return;
            _isLoading = false;
            _errorMessage = ErrorHandler.getMessage(error);
            notifyListeners();
          },
        );
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setActiveOnly(bool value) {
    _activeOnly = value;
    notifyListeners();
  }

  StudentModel? findById(String id) {
    for (final s in _students) {
      if (s.id == id) return s;
    }
    return null;
  }

  Future<bool> addStudent({
    required String name,
    String? email,
    String? phone,
    XFile? imageFile,
    bool isActive = true,
  }) async {
    final uid = _boundUserId;
    if (uid == null) return false;
    _setMutating(true);
    try {
      final created = await _service.addStudent(
        userId: uid,
        name: name,
        email: email,
        phone: phone,
        isActive: isActive,
      );
      if (imageFile != null) {
        final photoUrl = await _storage.uploadStudentProfileImage(
          userId: uid,
          studentId: created.id,
          file: imageFile,
        );
        await _service.updateStudent(created.copyWith(photoUrl: photoUrl));
      }
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setMutating(false);
    }
  }

  Future<bool> updateStudent({
    required StudentModel student,
    required String name,
    String? email,
    String? phone,
    XFile? imageFile,
    bool clearPhoto = false,
    required bool isActive,
  }) async {
    final uid = _boundUserId;
    if (uid == null) return false;
    _setMutating(true);
    try {
      var photoUrl = student.photoUrl;
      if (imageFile != null) {
        photoUrl = await _storage.uploadStudentProfileImage(
          userId: uid,
          studentId: student.id,
          file: imageFile,
        );
      }
      await _service.updateStudent(
        student.copyWith(
          name: name,
          email: email,
          phone: phone,
          photoUrl: photoUrl,
          clearPhotoUrl: clearPhoto && imageFile == null,
          isActive: isActive,
        ),
      );
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setMutating(false);
    }
  }

  Future<int> countPendingAssignments(String studentId) async {
    final uid = _boundUserId;
    if (uid == null) return 0;
    return _service.countPendingAssignmentsForStudent(
      userId: uid,
      studentId: studentId,
    );
  }

  Future<bool> deleteStudentSafely(String studentId) async {
    final uid = _boundUserId;
    if (uid == null) return false;
    _setMutating(true);
    try {
      await _service.deleteStudentSafely(userId: uid, studentId: studentId);
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setMutating(false);
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void _setMutating(bool value) {
    _isMutating = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
