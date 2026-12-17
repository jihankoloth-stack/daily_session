import 'dart:async';
import 'package:image_picker/image_picker.dart';

import 'package:flutter/widgets.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/utils/error_handler.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/services/auth_service.dart';
import 'package:mini_project/services/morning_push_service.dart';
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
  bool _handlingAuthTransition = false;
  String? _error;
  String? _profileError;
  bool _recoveringPassword = false;
  bool _awaitingConfirmation = false;
  bool _needsProfileCompletion = false;
  bool _canResendConfirmation = false;
  String? _pendingConfirmationEmail;
  String? _signupMessage;
  Timer? _resendCooldownTimer;
  int _resendCooldownSeconds = 0;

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
  bool get isAuthorized =>
      isAuthenticated &&
      !_needsProfileCompletion &&
      _profile != null &&
      _profile!.isActive;
  bool get isInitializing => _initializing;
  bool get isProfileLoading => _loadingProfile;
  bool get isLoading => _loading;
  bool get recoveringPassword => _recoveringPassword;
  bool get awaitingConfirmation => _awaitingConfirmation;
  bool get needsProfileCompletion => _needsProfileCompletion;
  bool get canResendConfirmation => _canResendConfirmation;
  String? get pendingConfirmationEmail => _pendingConfirmationEmail;
  int get resendCooldownSeconds => _resendCooldownSeconds;
  String? get signupMessage => _signupMessage;
  String? get errorMessage => _error;
  String? get profileError => _profileError;
  bool get hasPasswordProvider => isAuthenticated;

  Future<void> initialize() =>
      _initialization ??= Future.microtask(_initialize);

  Future<void> _initialize() async {
    if (_disposed) return;
    WidgetsBinding.instance.addObserver(this);
    final auth = _service.auth;

    try {
      final cached = auth.currentSession;
      if (cached?.isExpired ?? false) {
        await auth.refreshSession();
      }
      await _acceptSession(auth.currentSession, revalidate: true);
    } catch (error) {
      _error = ErrorHandler.getMessage(error);
      await _acceptSession(null);
    } finally {
      _initializing = false;
      _emit();
    }

    if (_disposed) return;
    _subscription = auth.onAuthStateChange.listen(
      (state) {
        if (state.event == AuthChangeEvent.passwordRecovery) {
          _recoveringPassword = true;
        }
        if (_handlingAuthTransition || _needsProfileCompletion) {
          return;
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
      _loadingProfile = false;
      if (session != null) {
        _profileError = null;
      } else {
        _recoveringPassword = false;
      }
    }
    if (session != null &&
        !_needsProfileCompletion &&
        (_profile == null || revalidate)) {
      await refreshProfile();
    } else {
      _emit();
    }
  }

  Future<void> refreshProfile() {
    final id = currentUserId;
    if (id == null || _disposed) return Future.value();
    return _profileRequest ??= _fetchProfile(
      id,
      _session?.user.email,
      _generation,
    );
  }

  Future<void> _fetchProfile(
    String id,
    String? expectedEmail,
    int generation,
  ) async {
    _loadingProfile = true;
    _profileError = null;
    _emit();
    try {
      final profile = await _service.getProfile(
        id,
        expectedEmail: expectedEmail,
      );
      if (_generation == generation && !_disposed) {
        _profile = profile;
        if (profile.isActive) {
          unawaited(MorningPushService.instance.syncDeviceRegistration());
        }
      }
    } on AuthAccessException catch (error) {
      if (_generation == generation && !_disposed) {
        await _revokeUnauthorizedSession(error.message);
      }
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

  Future<void> _revokeUnauthorizedSession(String message) async {
    _generation++;
    _profileRequest = null;
    _session = null;
    _profile = null;
    _recoveringPassword = false;
    _loadingProfile = false;
    _profileError = message;
    _error = message;
    try {
      await _service.auth.signOut();
    } catch (_) {
      // Keep local access denied even if remote sign-out fails offline.
    }
    _emit();
  }

  Future<List<AdvisorOption>> fetchActiveAdvisors() =>
      _service.fetchActiveAdvisors();

  void _startResendCooldown([int seconds = 60]) {
    _resendCooldownTimer?.cancel();
    _resendCooldownSeconds = seconds;
    _emit();
    _resendCooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      if (_resendCooldownSeconds <= 1) {
        _resendCooldownSeconds = 0;
        timer.cancel();
      } else {
        _resendCooldownSeconds--;
      }
      _emit();
    });
  }

  Future<bool> registerNormalUser({
    required String name,
    required String email,
    required String password,
    String? phone,
    required String advisorId,
  }) => _run(() async {
    _awaitingConfirmation = false;
    _canResendConfirmation = false;
    _pendingConfirmationEmail = null;
    _signupMessage = null;
    _profileError = null;

    _handlingAuthTransition = true;
    try {
      final advisorActive = await _service.isAdvisorActive(advisorId);
      if (!advisorActive) {
        throw Exception(
          'The selected advisor is no longer active. Please select another advisor.',
        );
      }

      var hasActiveSession = _service.auth.currentSession != null;
      if (!_needsProfileCompletion || !hasActiveSession) {
        _needsProfileCompletion = true;
        try {
          final response = await _service.registerNormalUserAuth(
            name: name,
            email: email,
            password: password,
            phone: phone,
            advisorId: advisorId,
          );
          if (response.user?.identities?.isEmpty ?? false) {
            _needsProfileCompletion = false;
            throw Exception(
              'An account already exists with this email address. Please sign in or reset your password.',
            );
          }
          if (response.session == null) {
            _awaitingConfirmation = true;
            _canResendConfirmation = true;
            _pendingConfirmationEmail = email.trim();
            _needsProfileCompletion = false;
            _signupMessage =
                'Account created! Check your email to confirm your account, then log in.';
            _startResendCooldown();
            return true;
          }
          _session = response.session;
          hasActiveSession = true;
        } catch (_) {
          _needsProfileCompletion = false;
          rethrow;
        }
      }

      if (hasActiveSession) {
        _needsProfileCompletion = true;
        await _service.completeUserSignup(
          name: name,
          phone: phone,
          advisorId: advisorId,
        );
        _needsProfileCompletion = false;
      }

      _signupMessage =
          'Account created successfully! Please log in with your credentials.';
      await _clearSignupSession();
      return true;
    } finally {
      _handlingAuthTransition = false;
    }
  });

  Future<bool> resendConfirmationEmail(String email) => _run(() async {
    if (_resendCooldownSeconds > 0) {
      throw Exception(
        'Please wait $_resendCooldownSeconds seconds before requesting another confirmation email.',
      );
    }
    final targetEmail = email.trim();
    if (targetEmail.isEmpty) {
      throw Exception('Please enter your email address first.');
    }
    await _service.resendSignupConfirmation(targetEmail);
    _pendingConfirmationEmail = targetEmail;
    _canResendConfirmation = true;
    _signupMessage =
        'Confirmation email resent to $targetEmail. Please check your inbox and spam folder.';
    _startResendCooldown();
    return true;
  });

  Future<void> _clearSignupSession() async {
    _generation++;
    _profileRequest = null;
    _session = null;
    _profile = null;
    _profileError = null;
    _loadingProfile = false;
    try {
      await _service.auth.signOut();
    } catch (_) {
      // Ignore network issues when clearing temporary post-signup session.
    }
    _emit();
  }

  Future<void> cancelIncompleteSignup() async {
    if (!_needsProfileCompletion) return;
    _needsProfileCompletion = false;
    _error = null;
    await _clearSignupSession();
  }

  Future<bool> login({
    required String email,
    required String password,
    bool rememberEmail = true,
  }) => _run(() async {
    _profileError = null;
    _signupMessage = null;
    _awaitingConfirmation = false;
    _canResendConfirmation = false;
    _needsProfileCompletion = false;
    _handlingAuthTransition = true;
    try {
      late final AuthResponse response;
      try {
        response = await _service.auth.signInWithPassword(
          email: email,
          password: password,
        );
      } on AuthException catch (error) {
        if (error.code == 'email_not_confirmed') {
          _canResendConfirmation = true;
          _pendingConfirmationEmail = email.trim();
        }
        rethrow;
      }
      await _acceptSession(response.session, revalidate: true);
      if (!isAuthorized) {
        final message =
            _error ??
            _profileError ??
            const UnauthorizedAccountException().message;
        if (_session != null || _error == null) {
          await _revokeUnauthorizedSession(message);
        }
        return false;
      }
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
    } finally {
      _handlingAuthTransition = false;
    }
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
    if (_resendCooldownSeconds > 0) {
      throw Exception(
        'Please wait $_resendCooldownSeconds seconds before requesting another email.',
      );
    }
    await _service.auth.resetPasswordForEmail(
      email,
      redirectTo: _service.redirectUrl,
    );
    _startResendCooldown();
    return true;
  });

  Future<bool> updateProfile({
    required String name,
    String? email,
    String? phone,
    XFile? imageFile,
  }) => _run(() async {
    final id = currentUserId;
    if (id == null) return false;
    final photo = imageFile == null
        ? null
        : await _storage.uploadUserProfileImage(userId: id, file: imageFile);
    await _service.updateProfile(id, name, photo, phone: phone);
    final trimmedEmail = email?.trim();
    final currentEmail = this.email?.trim().toLowerCase() ?? '';
    if (trimmedEmail != null &&
        trimmedEmail.isNotEmpty &&
        trimmedEmail.toLowerCase() != currentEmail) {
      await _service.auth.updateUser(UserAttributes(email: trimmedEmail));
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
    _profileError = null;
    _handlingAuthTransition = true;
    try {
      await MorningPushService.instance.unregisterDevice();
      await _service.auth.signOut();
      await _acceptSession(null);
      return true;
    } finally {
      _handlingAuthTransition = false;
    }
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
    _resendCooldownTimer?.cancel();
    if (_subscription != null) WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
