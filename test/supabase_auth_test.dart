import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/services/auth_service.dart';
import 'package:mini_project/widgets/route_access.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _userId = '9eb1cef1-89d2-4ce6-bc55-cb6a08139192';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SupabaseClient client;
  late AppAuthProvider provider;
  late List<http.Request> requests;
  late UserRole role;
  late bool profileExists;
  final account = {
    'id': _userId,
    'email': 'account@example.invalid',
    'app_metadata': <String, Object>{},
    'user_metadata': {'role': 'admin'},
    'aud': 'authenticated',
    'created_at': '2026-12-16T00:00:00Z',
  };
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final token =
      '${encode({'alg': 'HS256'})}.${encode({'sub': _userId, 'exp': 4102444800})}.fixture';
  final sessionJson = {
    'access_token': token,
    'token_type': 'bearer',
    'refresh_token': 'fixture-refresh',
    'expires_in': 3600,
    'user': account,
  };

  http.Response jsonResponse(
    http.Request request,
    Object body, [
    int status = 200,
  ]) => http.Response(
    jsonEncode(body),
    status,
    request: request,
    headers: {
      'content-type': 'application/json',
      'x-supabase-api-version': '2024-01-01',
    },
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests = [];
    role = UserRole.user;
    profileExists = true;
    client = SupabaseClient(
      'https://project.example.invalid',
      'fixture-project-key',
      authOptions: AuthClientOptions(
        autoRefreshToken: false,
        pkceAsyncStorage: SharedPreferencesGotrueAsyncStorage(),
      ),
      httpClient: MockClient((request) async {
        requests.add(request);
        switch (request.url.path) {
          case '/auth/v1/token':
            final payload = jsonDecode(request.body) as Map;
            return payload['password'] == 'wrong-password'
                ? jsonResponse(request, {
                    'code': 'invalid_credentials',
                    'msg': 'Invalid login credentials',
                  }, 400)
                : jsonResponse(request, sessionJson);
          case '/auth/v1/signup':
            return jsonResponse(request, {...account});
          case '/auth/v1/logout':
            return http.Response('', 204);
          case '/rest/v1/profiles':
            return jsonResponse(request, [
              if (profileExists)
                {
                  'id': _userId,
                  'email': account['email'],
                  'full_name': 'Account',
                  'role': role.name,
                  'created_at': account['created_at'],
                },
            ]);
        }
        throw StateError('Unexpected request: ${request.url.path}');
      }),
    );
    provider = AppAuthProvider(authService: AuthService(client: client));
  });

  tearDown(() async {
    provider.dispose();
    await client.dispose();
  });

  test(
    'registers with email and password and waits for confirmation',
    () async {
      await provider.initialize();
      expect(
        await provider.register(
          name: ' Account ',
          email: 'account@example.invalid',
          password: 'sample-password',
        ),
        isTrue,
      );
      final payload = jsonDecode(requests.single.body) as Map;
      expect(payload['data'], {'full_name': 'Account'});
      expect(provider.awaitingConfirmation, isTrue);
      expect(provider.isAuthenticated, isFalse);
    },
  );

  test(
    'rejects invalid credentials and supports login, role changes, and logout',
    () async {
      await provider.initialize();
      expect(
        await provider.login(
          email: 'account@example.invalid',
          password: 'wrong-password',
        ),
        isFalse,
      );
      expect(provider.errorMessage, 'Incorrect email or password.');
      expect(
        await provider.login(
          email: 'account@example.invalid',
          password: 'sample-password',
        ),
        isTrue,
      );
      expect(provider.isAuthenticated, isTrue);
      expect(provider.currentUserId, _userId);
      expect(provider.role, UserRole.user);
      final profileReads = requests.where(
        (r) => r.url.path == '/rest/v1/profiles',
      );
      expect(profileReads, hasLength(1));
      role = UserRole.advisor;
      await provider.refreshProfile();
      expect(provider.role, UserRole.advisor);
      expect(await provider.logout(), isTrue);
      expect(provider.isAuthenticated, isFalse);
      expect(provider.role, isNull);
    },
  );

  test(
    'restores an SDK session and fails closed if the profile is missing',
    () async {
      await client.auth.setInitialSession(jsonEncode(sessionJson));
      profileExists = false;
      await provider.initialize();
      expect(provider.isAuthenticated, isTrue);
      expect(provider.role, isNull);
      expect(provider.profileError, contains('could not be found'));
      profileExists = true;
      await provider.refreshProfile();
      expect(provider.role, UserRole.user);
      expect(provider.profileError, isNull);
    },
  );

  testWidgets('protected route blocks signed-out users and mismatched roles', (
    tester,
  ) async {
    final auth = _GateAuth();
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppAuthProvider>.value(
        value: auth,
        child: MaterialApp(
          home: RouteAccess(
            allowedRoles: const {UserRole.admin},
            builder: (_) => const Text('Protected view'),
          ),
        ),
      ),
    );
    expect(find.text('Welcome Back!'), findsOneWidget);
    expect(find.text('Protected view'), findsNothing);

    auth.setRole(UserRole.advisor);
    await tester.pump();
    expect(find.text('Access denied'), findsOneWidget);
    expect(find.text('Protected view'), findsNothing);

    auth.setRole(UserRole.admin);
    await tester.pump();
    expect(find.text('Protected view'), findsOneWidget);
  });
}

class _GateAuth extends AppAuthProvider {
  UserRole? _role;
  @override
  bool get isInitializing => false;
  @override
  bool get isAuthenticated => _role != null;
  @override
  UserRole? get role => _role;

  void setRole(UserRole role) {
    _role = role;
    notifyListeners();
  }
}
