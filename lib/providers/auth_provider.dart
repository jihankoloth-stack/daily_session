import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:mini_project/core/utils/error_handler.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/services/auth_service.dart';
import 'package:mini_project/services/firebase_bootstrap.dart';
import 'package:mini_project/services/storage_service.dart';

class AppAuthProvider extends ChangeNotifier {
  final AuthService? _authServiceOverride;
  final StorageService? _storageServiceOverride;

  AuthService? _authService;
  StorageService? _storageService;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<UserModel?>? _profileSub;

  UserModel? _userProfile;
  User? _firebaseUser;
  bool _isInitializing = true;
  bool _isLoading = false;
  String? _errorMessage;

  AppAuthProvider({
    AuthService? authService,
    StorageService? storageService,
  }) : _authServiceOverride = authService,
       _storageServiceOverride = storageService;

  bool get isFirebaseReady => FirebaseBootstrap.isInitialized;
  String? get firebaseSetupError => FirebaseBootstrap.errorMessage;

  UserModel? get userProfile => _userProfile;
  User? get firebaseUser => _firebaseUser;
  String? get currentUserId => _firebaseUser?.uid ?? _userProfile?.uid;
  String get displayName =>
      _userProfile?.name ??
      _firebaseUser?.displayName ??
      _firebaseUser?.email?.split('@').first ??
      'Coordinator';
  bool get isAuthenticated => _firebaseUser != null;
  bool get hasPasswordProvider {
    final user = _firebaseUser;
    if (user == null) return false;
    if (user.providerData.isEmpty) return true;
    return user.providerData.any(
      (info) => info.providerId == EmailAuthProvider.PROVIDER_ID,
    );
  }
  bool get isInitializing => _isInitializing;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  AuthService get _service => _authService ??= (_authServiceOverride ?? AuthService());
  StorageService get _storage =>
      _storageService ??= (_storageServiceOverride ?? StorageService());

  Future<void> initialize() async {
    _isInitializing = true;
    notifyListeners();

    final ready = await FirebaseBootstrap.initialize();
    if (!ready) {
      _isInitializing = false;
      _errorMessage = FirebaseBootstrap.errorMessage;
      notifyListeners();
      return;
    }

    _firebaseUser = _service.currentUser;
    if (_firebaseUser != null) {
      await _bindUserProfile(_firebaseUser!);
    }

    _authSub?.cancel();
    _authSub = _service.authStateChanges.listen((user) async {
      _firebaseUser = user;
      if (user == null) {
        _profileSub?.cancel();
        _userProfile = null;
        notifyListeners();
      } else {
        await _bindUserProfile(user);
      }
    });

    _isInitializing = false;
    notifyListeners();
  }

  Future<void> _bindUserProfile(User user) async {
    try {
      _userProfile = await _service.ensureUserProfile(user);
      _profileSub?.cancel();
      _profileSub = _service.watchUserProfile(user.uid).listen((profile) {
        if (profile != null) {
          _userProfile = profile;
          notifyListeners();
        }
      });
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
    }
    notifyListeners();
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
  }) async {
    if (!isFirebaseReady) {
      _errorMessage = FirebaseBootstrap.errorMessage;
      notifyListeners();
      return false;
    }
    _setLoading(true);
    try {
      _userProfile = await _service.register(
        name: name,
        email: email,
        password: password,
      );
      _firebaseUser = _service.currentUser;
      if (_firebaseUser != null) {
        await _bindUserProfile(_firebaseUser!);
      }
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    if (!isFirebaseReady) {
      _errorMessage = FirebaseBootstrap.errorMessage;
      notifyListeners();
      return false;
    }
    _setLoading(true);
    try {
      _userProfile = await _service.login(email: email, password: password);
      _firebaseUser = _service.currentUser;
      if (_firebaseUser != null) {
        await _bindUserProfile(_firebaseUser!);
      }
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> signInWithGoogle() async {
    if (!isFirebaseReady) {
      _errorMessage = FirebaseBootstrap.errorMessage;
      notifyListeners();
      return false;
    }
    _setLoading(true);
    try {
      final profile = await _service.signInWithGoogle();
      if (profile == null) {
        _errorMessage = null;
        return false;
      }
      _userProfile = profile;
      _firebaseUser = _service.currentUser;
      if (_firebaseUser != null) {
        await _bindUserProfile(_firebaseUser!);
      }
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    if (!isFirebaseReady) {
      _errorMessage = FirebaseBootstrap.errorMessage;
      notifyListeners();
      return false;
    }
    _setLoading(true);
    try {
      await _service.sendPasswordResetEmail(email);
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> updateProfile({
    required String name,
    String? email,
    File? imageFile,
  }) async {
    final current = _userProfile;
    if (current == null) return false;
    _setLoading(true);
    try {
      String? photoUrl = current.photoUrl;
      if (imageFile != null) {
        photoUrl = await _storage.uploadUserProfileImage(
          userId: current.uid,
          file: imageFile,
        );
      }
      _userProfile = await _service.updateProfile(
        current: current,
        name: name,
        email: email,
        photoUrl: photoUrl,
      );
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    _setLoading(true);
    try {
      await _service.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> logout() async {
    _setLoading(true);
    try {
      await _profileSub?.cancel();
      await _service.logout();
      _firebaseUser = null;
      _userProfile = null;
      _errorMessage = null;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
    } finally {
      _setLoading(false);
    }
  }

  Future<String?> getRememberedEmail() async {
    if (!isFirebaseReady) return null;
    return _service.getRememberedEmail();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _profileSub?.cancel();
    super.dispose();
  }
}
