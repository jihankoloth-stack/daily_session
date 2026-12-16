import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/utils/error_handler.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/screens/auth/login_screen.dart';
import 'package:mini_project/screens/auth/signup_screen.dart';
import 'package:mini_project/services/auth_service.dart';
import 'package:mini_project/widgets/route_access.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _userId = '9eb1cef1-89d2-4ce6-bc55-cb6a08139192';
const _advisorId = '11111111-1111-4111-8111-0000000000aa';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SupabaseClient client;
  late AppAuthProvider provider;
  late List<http.Request> requests;
  late String role;
  late String status;
  late String profileEmail;
  late String? advisorIdOnProfile;
  late bool profileExists;
  late bool signupReturnsSession;
  late bool failCompleteSignupRpc;
  late bool simulateRateLimit;
  Completer<void>? tokenGate;
  late List<Map<String, dynamic>> activeAdvisorsResponse;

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
      '${encode({'alg': 'HS256'})}.${encode({'sub': _userId, 'email': 'account@example.invalid', 'exp': 4102444800})}.fixture';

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
    int statusCode = 200,
  ]) => http.Response(
    jsonEncode(body),
    statusCode,
    request: request,
    headers: {
      'content-type': 'application/json',
      'x-supabase-api-version': '2024-01-01',
    },
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests = [];
    role = 'admin';
    status = 'active';
    profileEmail = 'account@example.invalid';
    advisorIdOnProfile = null;
    profileExists = true;
    signupReturnsSession = false;
    failCompleteSignupRpc = false;
    simulateRateLimit = false;
    tokenGate = null;
    activeAdvisorsResponse = [
      {'id': _advisorId, 'full_name': 'Advisor One'},
      {'id': '22222222-2222-4222-8222-0000000000bb', 'full_name': 'Advisor Two'},
    ];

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
            if (tokenGate != null) {
              await tokenGate!.future;
            }
            if (simulateRateLimit) {
              return jsonResponse(request, {
                'code': 'over_request_rate_limit',
                'msg': 'Request rate limit reached',
              }, 429);
            }
            final payload = jsonDecode(request.body) as Map;
            if (payload['password'] == 'unconfirmed') {
              return jsonResponse(request, {
                'code': 'email_not_confirmed',
                'msg': 'Email not confirmed',
              }, 400);
            }
            return payload['password'] == 'wrong-password'
                ? jsonResponse(request, {
                    'code': 'invalid_credentials',
                    'msg': 'Invalid login credentials',
                  }, 400)
                : jsonResponse(request, sessionJson);
          case '/auth/v1/signup':
            return signupReturnsSession
                ? jsonResponse(request, sessionJson)
                : jsonResponse(request, {...account});
          case '/auth/v1/resend':
            return jsonResponse(request, <String, dynamic>{});
          case '/auth/v1/logout':
            return http.Response('', 204);
          case '/rest/v1/rpc/complete_user_signup':
            if (failCompleteSignupRpc) {
              return jsonResponse(request, {
                'code': '22023',
                'message': 'Selected advisor is invalid or inactive.',
              }, 400);
            }
            final payload = jsonDecode(request.body) as Map;
            advisorIdOnProfile = payload['p_advisor_id'] as String?;
            return jsonResponse(request, <String, dynamic>{});
          case '/rest/v1/profiles':
            final query = request.url.queryParameters;
            if (query['role'] == 'eq.advisor' && query['status'] == 'eq.active') {
              final idFilter = query['id'];
              if (idFilter != null && idFilter.startsWith('eq.')) {
                final targetId = idFilter.substring(3);
                return jsonResponse(
                  request,
                  activeAdvisorsResponse
                      .where((row) => row['id'] == targetId)
                      .toList(),
                );
              }
              return jsonResponse(request, activeAdvisorsResponse);
            }
            return jsonResponse(request, [
              if (profileExists)
                {
                  'id': _userId,
                  'email': profileEmail,
                  'full_name': 'Account User',
                  'phone': '9876543210',
                  'role': role,
                  'advisor_id': advisorIdOnProfile,
                  'status': status,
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

  test('authorizes active admin, advisor, and normal user logins + logout', () async {
    await provider.initialize();
    expect(
      await provider.login(
        email: 'account@example.invalid',
        password: 'wrong-password',
      ),
      isFalse,
    );
    expect(provider.errorMessage, 'Incorrect email or password.');

    for (final testCase in const [
      ('admin', UserRole.admin, AppRoutes.adminDashboard),
      ('advisor', UserRole.advisor, AppRoutes.advisorDashboard),
      ('user', UserRole.user, AppRoutes.userDashboard),
    ]) {
      role = testCase.$1;
      status = 'active';
      advisorIdOnProfile = testCase.$1 == 'user' ? _advisorId : null;
      expect(
        await provider.login(
          email: 'account@example.invalid',
          password: 'sample-password',
        ),
        isTrue,
      );
      expect(provider.isAuthenticated, isTrue);
      expect(provider.isAuthorized, isTrue);
      expect(provider.role, testCase.$2);
      expect(AppRoutes.dashboardForRole(provider.role), testCase.$3);
      expect(await provider.logout(), isTrue);
      expect(provider.isAuthenticated, isFalse);
      expect(provider.role, isNull);
    }
  });

  test('normal user signup sends advisor_id, completes profile RPC, and recovers from RPC failure', () async {
    await provider.initialize();

    // Dynamic active advisor list
    final advisors = await provider.fetchActiveAdvisors();
    expect(advisors, hasLength(2));
    expect(advisors.first.id, _advisorId);

    // Email confirmation mode (session == null)
    signupReturnsSession = false;
    expect(
      await provider.registerNormalUser(
        name: 'Student One',
        email: 'account@example.invalid',
        password: 'password123',
        phone: '9876543210',
        advisorId: _advisorId,
      ),
      isTrue,
    );
    expect(provider.awaitingConfirmation, isTrue);
    expect(provider.isAuthenticated, isFalse);
    final signupBody = jsonDecode(
      requests.firstWhere((r) => r.url.path == '/auth/v1/signup').body,
    ) as Map;
    expect(signupBody['data'], {
      'full_name': 'Student One',
      'phone': '9876543210',
      'advisor_id': _advisorId,
    });

    // Immediate session mode with transient RPC failure -> recovery retry without duplicate signup
    requests.clear();
    signupReturnsSession = true;
    failCompleteSignupRpc = true;
    expect(
      await provider.registerNormalUser(
        name: 'Student One',
        email: 'account@example.invalid',
        password: 'password123',
        phone: '9876543210',
        advisorId: _advisorId,
      ),
      isFalse,
    );
    expect(provider.needsProfileCompletion, isTrue);
    expect(provider.isAuthorized, isFalse);
    expect(provider.errorMessage, 'Selected advisor is invalid or inactive.');
    expect(requests.where((r) => r.url.path == '/auth/v1/signup'), hasLength(1));

    // Retry profile completion succeeds without calling /auth/v1/signup again
    failCompleteSignupRpc = false;
    expect(
      await provider.registerNormalUser(
        name: 'Student One',
        email: 'account@example.invalid',
        password: 'password123',
        phone: '9876543210',
        advisorId: _advisorId,
      ),
      isTrue,
    );
    expect(requests.where((r) => r.url.path == '/auth/v1/signup'), hasLength(1));
    expect(provider.needsProfileCompletion, isFalse);
    expect(provider.isAuthenticated, isFalse);
    expect(advisorIdOnProfile, _advisorId);
  });

  test('rejects and signs out unauthorized (missing/email-mismatch) and inactive accounts', () async {
    await provider.initialize();

    profileExists = false;
    expect(
      await provider.login(
        email: 'account@example.invalid',
        password: 'sample-password',
      ),
      isFalse,
    );
    expect(provider.isAuthenticated, isFalse);
    expect(
      provider.errorMessage,
      'Your account is not authorized. Please contact the Administrator.',
    );

    profileExists = true;
    role = 'user';
    profileEmail = 'other@example.invalid';
    expect(
      await provider.login(
        email: 'account@example.invalid',
        password: 'sample-password',
      ),
      isFalse,
    );
    expect(provider.isAuthenticated, isFalse);
    expect(
      provider.errorMessage,
      'Your account is not authorized. Please contact the Administrator.',
    );

    profileEmail = 'account@example.invalid';
    status = 'inactive';
    expect(
      await provider.login(
        email: 'account@example.invalid',
        password: 'sample-password',
      ),
      isFalse,
    );
    expect(provider.isAuthenticated, isFalse);
    expect(
      provider.errorMessage,
      'Your account is currently inactive. Please contact the Administrator.',
    );
  });

  test('restores SDK session and revokes access when account becomes inactive', () async {
    role = 'user';
    status = 'active';
    advisorIdOnProfile = _advisorId;
    await client.auth.setInitialSession(jsonEncode(sessionJson));
    await provider.initialize();
    expect(provider.isAuthenticated, isTrue);
    expect(provider.isAuthorized, isTrue);
    expect(provider.role, UserRole.user);
    expect(provider.userProfile?.advisorId, _advisorId);

    status = 'inactive';
    await provider.refreshProfile();
    expect(provider.isAuthenticated, isFalse);
    expect(provider.isAuthorized, isFalse);
    expect(
      provider.errorMessage,
      'Your account is currently inactive. Please contact the Administrator.',
    );
  });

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

  testWidgets('LoginScreen routes Admin, Advisor, and Normal User directly', (
    tester,
  ) async {
    await provider.initialize();
    for (final testCase in const [
      ('admin', 'Admin Dashboard Route'),
      ('advisor', 'Advisor Dashboard Route'),
      ('user', 'User Dashboard Route'),
    ]) {
      role = testCase.$1;
      status = 'active';
      await tester.pumpWidget(
        ChangeNotifierProvider<AppAuthProvider>.value(
          value: provider,
          child: MaterialApp(
            key: ValueKey(testCase.$1),
            home: const LoginScreen(),
            routes: {
              AppRoutes.adminDashboard: (_) =>
                  const Scaffold(body: Text('Admin Dashboard Route')),
              AppRoutes.advisorDashboard: (_) =>
                  const Scaffold(body: Text('Advisor Dashboard Route')),
              AppRoutes.userDashboard: (_) =>
                  const Scaffold(body: Text('User Dashboard Route')),
            },
          ),
        ),
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email Address'),
        'account@example.invalid',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'sample-password',
      );
      await tester.tap(find.text('Login'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(find.text(testCase.$2), findsOneWidget);
      await tester.runAsync(() => provider.logout());
    }
  });

  testWidgets('SignupScreen loads active advisors, filters by search, and registers Normal User', (
    tester,
  ) async {
    await provider.initialize();
    signupReturnsSession = true;

    await tester.pumpWidget(
      ChangeNotifierProvider<AppAuthProvider>.value(
        value: provider,
        child: MaterialApp(
          home: const SignupScreen(),
          routes: {
            AppRoutes.login: (_) => const Scaffold(body: Text('Login Route')),
          },
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();

    expect(find.text('Tap to search & select advisor'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Full Name'),
      'Student One',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      'account@example.invalid',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Phone Number'),
      '9876543210',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'password123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm Password'),
      'password123',
    );

    await tester.ensureVisible(find.text('Tap to search & select advisor'));
    await tester.tap(find.text('Tap to search & select advisor'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Search advisor by name...'),
      'One',
    );
    await tester.pump();
    expect(find.text('Advisor One'), findsOneWidget);
    expect(find.text('Advisor Two'), findsNothing);

    await tester.tap(find.text('Advisor One'));
    await tester.pumpAndSettle();
    expect(find.text('Advisor One'), findsOneWidget);

    await tester.ensureVisible(find.text('Create Account').last);
    await tester.tap(find.text('Create Account').last);
    for (var i = 0; i < 20; i++) {
      await tester.pump();
      if (!provider.isLoading) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pumpAndSettle();

    expect(find.text('Login Route'), findsOneWidget);
    expect(advisorIdOnProfile, _advisorId);
  });

  testWidgets('SignupScreen handles empty active advisors safely', (
    tester,
  ) async {
    await provider.initialize();
    activeAdvisorsResponse = [];

    await tester.pumpWidget(
      ChangeNotifierProvider<AppAuthProvider>.value(
        value: provider,
        child: const MaterialApp(home: SignupScreen()),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();

    expect(find.text('No active advisors available'), findsOneWidget);
    expect(
      find.text(
        'No active advisors are currently available. Please contact the Administrator.',
      ),
      findsOneWidget,
    );
  });

  test('login sends exactly one token and one profile request', () async {
    await provider.initialize();
    requests.clear();
    role = 'admin';
    status = 'active';

    // Concurrent calls while first login is in flight must not send duplicate auth requests.
    final results = await Future.wait([
      provider.login(
        email: 'account@example.invalid',
        password: 'sample-password',
      ),
      provider.login(
        email: 'account@example.invalid',
        password: 'sample-password',
      ),
    ]);

    expect(results, [true, false]);
    expect(requests.where((r) => r.url.path == '/auth/v1/token'), hasLength(1));
    expect(
      requests.where((r) => r.url.path == '/rest/v1/profiles'),
      hasLength(1),
    );
  });

  test('ErrorHandler distinguishes email rate limit from API request rate limit', () {
    const emailRateLimit = AuthException(
      'Email rate limit exceeded',
      statusCode: '429',
      code: 'over_email_send_rate_limit',
    );
    const requestRateLimit = AuthException(
      'Request rate limit reached',
      statusCode: '429',
      code: 'over_request_rate_limit',
    );
    const notAuthorized = AuthException(
      'Email address not authorized',
      statusCode: '400',
      code: 'email_address_not_authorized',
    );

    final emailMsg = ErrorHandler.getMessage(emailRateLimit);
    final requestMsg = ErrorHandler.getMessage(requestRateLimit);

    expect(
      emailMsg,
      'Email verification requests have reached their temporary limit. Please wait before trying again.',
    );
    expect(
      requestMsg,
      'Too many authentication requests were sent. Please wait a moment before trying again.',
    );
    expect(emailMsg, isNot(equals(requestMsg)));
    expect(
      ErrorHandler.getMessage(notAuthorized),
      contains('Configure Custom SMTP in Supabase'),
    );
  });

  test('blocks signup before auth call if selected advisor is inactive and enforces resend cooldown', () async {
    await provider.initialize();
    requests.clear();

    // Inactive/missing advisor must fail before sending any /auth/v1/signup email
    expect(
      await provider.registerNormalUser(
        name: 'Student One',
        email: 'account@example.invalid',
        password: 'password123',
        phone: '9876543210',
        advisorId: '00000000-0000-0000-0000-000000000999',
      ),
      isFalse,
    );
    expect(
      provider.errorMessage,
      'The selected advisor is no longer active. Please select another advisor.',
    );
    expect(requests.where((r) => r.url.path == '/auth/v1/signup'), isEmpty);

    // Concurrent duplicate signup calls send only 1 /auth/v1/signup
    requests.clear();
    signupReturnsSession = false;
    final signupResults = await Future.wait([
      provider.registerNormalUser(
        name: 'Student One',
        email: 'account@example.invalid',
        password: 'password123',
        phone: '9876543210',
        advisorId: _advisorId,
      ),
      provider.registerNormalUser(
        name: 'Student One',
        email: 'account@example.invalid',
        password: 'password123',
        phone: '9876543210',
        advisorId: _advisorId,
      ),
    ]);
    expect(signupResults, [true, false]);
    expect(requests.where((r) => r.url.path == '/auth/v1/signup'), hasLength(1));
    expect(provider.resendCooldownSeconds, greaterThan(0));

    // Immediate resend while cooldown active is blocked without calling /auth/v1/resend
    expect(
      await provider.resendConfirmationEmail('account@example.invalid'),
      isFalse,
    );
    expect(provider.errorMessage, contains('Please wait'));
    expect(requests.where((r) => r.url.path == '/auth/v1/resend'), isEmpty);
  });

  testWidgets('LoginScreen offers Resend Confirmation Email on email_not_confirmed', (
    tester,
  ) async {
    await provider.initialize();
    requests.clear();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppAuthProvider>.value(
        value: provider,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      'account@example.invalid',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'unconfirmed',
    );
    await tester.tap(find.text('Login'));
    for (var i = 0; i < 20; i++) {
      await tester.pump();
      if (!provider.isLoading) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pump();

    expect(find.text('Confirm your email before signing in.'), findsOneWidget);
    expect(find.text('Resend Confirmation Email'), findsOneWidget);

    await tester.tap(find.text('Resend Confirmation Email'));
    for (var i = 0; i < 20; i++) {
      await tester.pump();
      if (!provider.isLoading) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pump();

    expect(requests.where((r) => r.url.path == '/auth/v1/resend'), hasLength(1));
    expect(
      find.textContaining('Resend Confirmation Email ('),
      findsOneWidget,
    );

    // Advance fake clock past the 60s resend cooldown so timer finishes and button re-enables.
    await tester.pump(const Duration(seconds: 61));
    expect(find.text('Resend Confirmation Email'), findsOneWidget);
  });

  testWidgets('LoginScreen disables submit while busy and shows rate limit error', (
    tester,
  ) async {
    tokenGate = Completer<void>();
    simulateRateLimit = true;
    await provider.initialize();
    requests.clear();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppAuthProvider>.value(
        value: provider,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      'account@example.invalid',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'sample-password',
    );

    await tester.tap(find.text('Login'));
    await tester.pump();
    expect(find.text('Login'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    tokenGate!.complete();
    for (var i = 0; i < 20; i++) {
      await tester.pump();
      if (!provider.isLoading) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pump();

    expect(requests.where((r) => r.url.path == '/auth/v1/token'), hasLength(1));
    expect(
      find.text(
        'Too many authentication requests were sent. Please wait a moment before trying again.',
      ),
      findsOneWidget,
    );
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
  @override
  UserModel? get userProfile => _role == null
      ? null
      : UserModel(
          uid: _userId,
          name: 'Gate User',
          email: 'gate@example.invalid',
          role: _role!,
          status: AccountStatus.active,
          createdAt: DateTime.utc(2026, 12, 16),
        );

  void setRole(UserRole role) {
    _role = role;
    notifyListeners();
  }
}
