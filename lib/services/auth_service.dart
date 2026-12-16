import 'package:flutter/foundation.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthAccessException implements Exception {
  const AuthAccessException(this.message);
  final String message;

  @override
  String toString() => message;
}

class UnauthorizedAccountException extends AuthAccessException {
  const UnauthorizedAccountException([
    super.message =
        'Your account is not authorized. Please contact the Administrator.',
  ]);
}

class InactiveAccountException extends AuthAccessException {
  const InactiveAccountException([
    super.message =
        'Your account is currently inactive. Please contact the Administrator.',
  ]);
}

class AuthService {
  AuthService({SupabaseClient? client}) : _client = client;
  final SupabaseClient? _client;
  SupabaseClient get client => _client ?? Supabase.instance.client;
  GoTrueClient get auth => client.auth;

  String get redirectUrl {
    const configured = String.fromEnvironment('SUPABASE_AUTH_REDIRECT_URL');
    if (configured.isNotEmpty) return configured;
    return kIsWeb
        ? Uri.base.origin
        : 'com.example.dailysession://auth/callback';
  }

  /// Fetches active Advisors dynamically for the Normal User Signup dropdown.
  Future<List<AdvisorOption>> fetchActiveAdvisors() async {
    final rows = await client
        .from('profiles')
        .select('id,full_name')
        .eq('role', 'advisor')
        .eq('status', 'active')
        .order('full_name', ascending: true);
    return [
      for (final row in rows)
        if (row['id'] is String && (row['id'] as String).isNotEmpty)
          AdvisorOption.fromMap(row),
    ];
  }

  /// Verifies that the selected Advisor is still active before calling signUp.
  Future<bool> isAdvisorActive(String advisorId) async {
    final row = await client
        .from('profiles')
        .select('id')
        .eq('id', advisorId)
        .eq('role', 'advisor')
        .eq('status', 'active')
        .maybeSingle();
    return row != null;
  }

  /// Resends a signup confirmation email explicitly when requested by the user.
  Future<void> resendSignupConfirmation(String email) async {
    await auth.resend(
      type: OtpType.signup,
      email: email.trim(),
      emailRedirectTo: redirectUrl,
    );
  }

  /// Registers a Normal User via Supabase Auth. Role elevation is never sent or
  /// trusted; the backend trigger and RPC enforce role = 'user'.
  Future<AuthResponse> registerNormalUserAuth({
    required String name,
    required String email,
    required String password,
    String? phone,
    required String advisorId,
  }) => auth.signUp(
    email: email.trim(),
    password: password,
    emailRedirectTo: redirectUrl,
    data: {
      'full_name': name.trim(),
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      'advisor_id': advisorId,
    },
  );

  /// Validates the selected active Advisor on the backend and creates/updates
  /// the Normal User's profile and advisor assignment.
  Future<void> completeUserSignup({
    required String name,
    String? phone,
    required String advisorId,
  }) async {
    await client.rpc(
      'complete_user_signup',
      params: {
        'p_full_name': name.trim(),
        'p_phone': (phone?.trim().isEmpty ?? true) ? null : phone!.trim(),
        'p_advisor_id': advisorId,
      },
    );
  }

  /// Fetches and verifies the user's profile by authenticated UID (and email),
  /// enforcing valid role and active account status.
  Future<UserModel> getProfile(String id, {String? expectedEmail}) async {
    final row = await client
        .from('profiles')
        .select(
          'id,email,full_name,phone,photo_url,role,advisor_id,status,created_at',
        )
        .eq('id', id)
        .maybeSingle();
    if (row == null) {
      throw const UnauthorizedAccountException();
    }

    late final UserModel profile;
    try {
      profile = UserModel.fromMap(row);
    } catch (_) {
      throw const UnauthorizedAccountException();
    }

    if (profile.uid != id) {
      throw const UnauthorizedAccountException();
    }

    if (expectedEmail != null) {
      final normalizedExpected = expectedEmail.trim().toLowerCase();
      final normalizedProfile = profile.email.trim().toLowerCase();
      if (normalizedExpected.isEmpty ||
          normalizedProfile.isEmpty ||
          normalizedProfile != normalizedExpected) {
        throw const UnauthorizedAccountException();
      }
    }

    if (!profile.isActive) {
      throw const InactiveAccountException();
    }

    return profile;
  }

  Future<void> updateProfile(
    String id,
    String name,
    String? photoUrl, {
    String? phone,
  }) async {
    final cleanPhone = phone?.trim();
    await client
        .from('profiles')
        .update({
          'full_name': name.trim(),
          if (phone != null)
            'phone': (cleanPhone == null || cleanPhone.isEmpty)
                ? null
                : cleanPhone,
          'photo_url': ?photoUrl,
        })
        .eq('id', id);
  }
}
