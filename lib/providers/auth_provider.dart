import 'dart:async';
import 'package:image_picker/image_picker.dart';

import 'package:flutter/widgets.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/utils/error_handler.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/services/auth_service.dart';
import 'package:mini_project/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppAuthProvider extends ChangeNotifier with WidgetsBindingObserver {
  AppAuthProvider({AuthService? authService, StorageService? storageService})
    : _service = authService ?? AuthService(),
      _storage = storageService ?? StorageService();

  final AuthService _service;
  final StorageService _storage;
  StreamSubscription<AuthState>? _subscription;
  UserModel? _profile;
  Session? _session;
  Future<void>? _initialization;
  Future<void>? _profileRequest;
  int _generation = 0;
  bool _disposed = false;
  bool _initializing = true;
  bool _loadingProfile = false;
  bool _loading = false;
  String? _error;
  String? _profileError;
  bool _awaitingConfirmation = false;
  bool _recoveringPassword = false;

  UserModel? get userProfile => _profile;
  UserRole? get role => _profile?.role;
  String? get currentUserId => _session?.user.id;
  String? get email => _session?.user.email;
  String get displayName {
    final name = _profile?.name;
    return name != null && name.isNotEmpty
        ? name
        : email?.split('@').first ?? 'Coordinator';
  }

  bool get isAuthenticated => _session?.isExpired == false;
  bool get isInitializing => _initializing;
  bool get isProfileLoading => _loadingProfile;
  bool get isLoading => _loading;
  bool get awaitingConfirmation => _awaitingConfirmation;
  bool get recoveringPassword => _recoveringPassword;
  String? get errorMessage => _error;
  String? get profileError => _profileError;
  bool get hasPasswordProvider => isAuthenticated;

  Future<void> initialize() =>
      _initialization ??= Future.microtask(_initialize);

  Future<void> _initialize() async {
    if (_disposed) return;
    WidgetsBinding.instance.addObserver(this);
    final auth = _service.auth;
    _subscription = auth.onAuthStateChange.listen(
      (state) {
        if (state.event == AuthChangeEvent.passwordRecovery) {
          _recoveringPassword = true;
        }
        unawaited(
          _acceptSession(
            auth.currentSession,
            revalidate:
                state.event == AuthChangeEvent.tokenRefreshed ||
                state.event == AuthChangeEvent.userUpdated,
          ),
        );
      },
      onError: (Object error) {
        _error = ErrorHandler.getMessage(error);
        if (_service.auth.currentSession == null) {
          unawaited(_acceptSession(null));
        } else {
          _emit();
        }
      },
    );

    try {
      final cached = auth.currentSession;
      if (cached?.isExpired ?? false) {
        await auth.refreshSession();
      }
      await _acceptSession(auth.currentSession);
    } catch (error) {
      _error = ErrorHandler.getMessage(error);
      await _acceptSession(null);
    } finally {
      _initializing = false;
      _emit();
    }
  }

  Future<void> _acceptSession(
    Session? session, {
    bool revalidate = false,
  }) async {
    if (_disposed) return;
    if (session?.isExpired ?? false) session = null;
    final changed = _session?.user.id != session?.user.id;
    _session = session;
    if (changed || session == null) {
      _generation++;
      _profileRequest = null;
      _profile = null;
      _profileError = null;
      _loadingProfile = false;
      if (session == null) _recoveringPassword = false;
    }
    if (session != null && (_profile == null || revalidate)) {
      await refreshProfile();
    } else {
      _emit();
    }
  }

  Future<void> refreshProfile() {
    final id = currentUserId;
    if (id == null || _disposed) return Future.value();
    return _profileRequest ??= _fetchProfile(id, _generation);
  }

  Future<void> _fetchProfile(String id, int generation) async {
    _loadingProfile = true;
    _profileError = null;
    _emit();
    try {
      final profile = await _service.getProfile(id);
      if (_generation == generation && !_disposed) _profile = profile;
    } catch (error) {
      if (_generation == generation && !_disposed) {
        _profile = null;
        _profileError = ErrorHandler.getMessage(error);
      }
    } finally {
      if (_generation == generation && !_disposed) {
        _loadingProfile = false;
        _profileRequest = null;
        _emit();
      }
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
  }) => _run(() async {
    _awaitingConfirmation = false;
    final response = await _service.register(name, email, password);
    if (response.user?.identities?.isEmpty ?? false) {
      throw Exception(
        'If you already have an account, sign in or reset your password.',
      );
    }
    _awaitingConfirmation = response.session == null;
    if (_awaitingConfirmation) return true;
    await _acceptSession(response.session);
    return true;
  });

  Future<bool> login({
    required String email,
    required String password,
    bool rememberEmail = true,
  }) => _run(() async {
    final response = await _service.auth.signInWithPassword(
      email: email,
      password: password,
    );
    await _acceptSession(response.session);
    try {
      final preferences = await SharedPreferences.getInstance();
      if (rememberEmail) {
        await preferences.setString(AppConstants.prefRememberedEmail, email);
      } else {
        await preferences.remove(AppConstants.prefRememberedEmail);
      }
    } catch (_) {
      // Remembering an email is optional and does not affect sign-in.
    }
    return true;
  });

  Future<String?> getRememberedEmail() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      return preferences.getString(AppConstants.prefRememberedEmail);
    } catch (_) {
      return null;
    }
  }

  Future<bool> sendPasswordReset(String email) => _run(() async {
    await _service.auth.resetPasswordForEmail(
      email,
      redirectTo: _service.redirectUrl,
    );
    return true;
  });

  Future<bool> updateProfile({
    required String name,
    String? email,
    XFile? imageFile,
  }) => _run(() async {
    final id = currentUserId;
    if (id == null) return false;
    final photo = imageFile == null
        ? null
        : await _storage.uploadUserProfileImage(userId: id, file: imageFile);
    await _service.updateProfile(id, name, photo);
    if (email != null && email != this.email) {
      await _service.auth.updateUser(UserAttributes(email: email));
    }
    await refreshProfile();
    if (_profileError != null) throw Exception(_profileError);
    return true;
  });

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => _run(() async {
    if (!_recoveringPassword) {
      final currentEmail = email;
      if (currentEmail == null) return false;
      await _service.auth.signInWithPassword(
        email: currentEmail,
        password: currentPassword,
      );
    }
    await _service.auth.updateUser(UserAttributes(password: newPassword));
    _recoveringPassword = false;
    return true;
  });

  Future<bool> logout() => _run(() async {
    await _service.auth.signOut();
    await _acceptSession(null);
    return true;
  });

  Future<bool> _run(Future<bool> Function() action) async {
    if (_loading) return false;
    _loading = true;
    _error = null;
    _emit();
    try {
      return await action();
    } catch (error) {
      _error = ErrorHandler.getMessage(error);
      return false;
    } finally {
      _loading = false;
      _emit();
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && isAuthenticated) {
      unawaited(refreshProfile());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_subscription != null) WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
