import 'package:flutter/foundation.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  Future<UserModel> getProfile(String id) async {
    final row = await client
        .from('profiles')
        .select('id,email,full_name,photo_url,role,created_at')
        .eq('id', id)
        .maybeSingle();
    if (row == null) {
      throw Exception(
        'Your account profile could not be found. Contact support.',
      );
    }
    return UserModel.fromMap(row);
  }

  Future<AuthResponse> register(String name, String email, String password) =>
      auth.signUp(
        email: email,
        password: password,
        emailRedirectTo: redirectUrl,
        data: {'full_name': name.trim()},
      );

  Future<void> updateProfile(String id, String name, String? photoUrl) async {
    await client
        .from('profiles')
        .update({'full_name': name.trim(), 'photo_url': ?photoUrl})
        .eq('id', id);
  }
}
