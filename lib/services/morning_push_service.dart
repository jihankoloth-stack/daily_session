import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:mini_project/services/morning_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PushNotificationTap {
  const PushNotificationTap({
    this.route,
    this.notificationId,
    this.kind,
    this.activity,
    this.scheduledDate,
    this.sessionId,
    this.assignmentId,
    this.ratingId,
  });

  factory PushNotificationTap.fromData(Map<String, dynamic> data) =>
      PushNotificationTap(
        route: data['route']?.toString(),
        notificationId: _nonEmpty(data['notification_id']),
        kind: _nonEmpty(data['kind']),
        activity: _nonEmpty(data['activity']),
        scheduledDate: _nonEmpty(data['scheduled_date']),
        sessionId: _nonEmpty(data['session_id']),
        assignmentId: _nonEmpty(data['assignment_id']),
        ratingId: _nonEmpty(data['rating_id']),
      );

  final String? route;
  final String? notificationId;
  final String? kind;
  final String? activity;
  final String? scheduledDate;
  final String? sessionId;
  final String? assignmentId;
  final String? ratingId;

  static String? _nonEmpty(Object? value) {
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }
}

@pragma('vm:entry-point')
Future<void> morningFirebaseBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
}

class MorningPushService {
  MorningPushService._();

  static final MorningPushService instance = MorningPushService._();

  static const String androidChannelId = 'daily_session_reminders';
  static const String _installationPrefKey = 'morning_push_installation_id';

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final StreamController<PushNotificationTap> _tapController =
      StreamController<PushNotificationTap>.broadcast();

  MorningRepository _repository = MorningRepository();
  bool _initialized = false;
  bool _firebaseReady = false;
  bool _listenersAttached = false;
  PushNotificationTap? _pendingTap;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedSub;
  StreamSubscription<String>? _tokenRefreshSub;

  Stream<PushNotificationTap> get taps => _tapController.stream;

  void attachRepository(MorningRepository repository) {
    _repository = repository;
  }

  PushNotificationTap? consumePendingTap() {
    final tap = _pendingTap;
    _pendingTap = null;
    return tap;
  }

  String get _platformName {
    if (kIsWeb) return 'web';
    return defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _firebaseReady = true;
    } catch (_) {
      _firebaseReady = false;
    }

    await _initLocalNotifications();

    if (!_firebaseReady) return;

    FirebaseMessaging.onBackgroundMessage(morningFirebaseBackgroundHandler);

    if (!_listenersAttached) {
      _listenersAttached = true;

      _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
        unawaited(_showForegroundNotification(message));
      });

      _openedSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _emitTap(PushNotificationTap.fromData(message.data));
      });

      _tokenRefreshSub = FirebaseMessaging.instance.onRegistered.listen((
        token,
      ) {
        unawaited(_registerToken(token));
      });
    }

    try {
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) {
        _emitTap(PushNotificationTap.fromData(initial.data));
      }
    } catch (_) {}
  }

  Future<void> _initLocalNotifications() async {
    if (kIsWeb) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      );
      await _localNotifications.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload == null || payload.isEmpty) {
            _emitTap(const PushNotificationTap(route: '/morning'));
            return;
          }
          try {
            final decoded = jsonDecode(payload);
            if (decoded is Map<String, dynamic>) {
              _emitTap(PushNotificationTap.fromData(decoded));
              return;
            }
          } catch (_) {}
          _emitTap(const PushNotificationTap(route: '/morning'));
        },
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          androidChannelId,
          'Morning Session Reminders',
          description:
              'Activity assignment notifications and daily morning session reminders',
          importance: Importance.max,
        ),
      );

      final details = await _localNotifications
          .getNotificationAppLaunchDetails();
      final payload = details?.notificationResponse?.payload;
      if (details?.didNotificationLaunchApp == true &&
          payload != null &&
          payload.isNotEmpty) {
        try {
          final decoded = jsonDecode(payload);
          if (decoded is Map<String, dynamic>) {
            _emitTap(PushNotificationTap.fromData(decoded));
          }
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    if (kIsWeb) return;
    final title =
        message.notification?.title ??
        message.data['title']?.toString() ??
        'Activity Reminder';
    final body =
        message.notification?.body ?? message.data['body']?.toString() ?? '';
    if (body.isEmpty) return;

    try {
      await _localNotifications.show(
        id:
            (message.data['notification_id'] ?? message.messageId ?? title)
                .hashCode &
            0x7fffffff,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            androidChannelId,
            'Morning Session Reminders',
            channelDescription:
                'Activity assignment notifications and daily morning session reminders',
            importance: Importance.max,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: jsonEncode(message.data),
      );
    } catch (_) {}
  }

  void _emitTap(PushNotificationTap tap) {
    _pendingTap = tap;
    if (!_tapController.isClosed) {
      _tapController.add(tap);
    }
  }

  Future<void> syncDeviceRegistration() async {
    if (!_firebaseReady) return;
    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null || session.isExpired) return;
    } catch (_) {
      return;
    }

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        await androidPlugin?.requestNotificationsPermission();
      }
      await messaging.register();
    } catch (_) {}
  }

  Future<void> _registerToken(String token) async {
    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null || session.isExpired) return;
      final installationId = await _getOrCreateInstallationId();
      await _repository.registerPushDevice(
        installationId: installationId,
        platform: _platformName,
        token: token,
      );
    } catch (_) {}
  }

  Future<void> unregisterDevice() async {
    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) return;
      final prefs = await SharedPreferences.getInstance();
      final existing = prefs.getString(_installationPrefKey);
      if (existing == null || existing.isEmpty) return;
      await _repository.registerPushDevice(
        installationId: existing,
        platform: _platformName,
        token: null,
      );
    } catch (_) {}
  }

  Future<String> _getOrCreateInstallationId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_installationPrefKey);
    if (existing != null && existing.length == 36) {
      return existing;
    }
    final generated = _generateUuidV4();
    await prefs.setString(_installationPrefKey, generated);
    return generated;
  }

  String _generateUuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int value) => value.toRadixString(16).padLeft(2, '0');
    final b = bytes.map(hex).join();
    return '${b.substring(0, 8)}-${b.substring(8, 12)}-${b.substring(12, 16)}-${b.substring(16, 20)}-${b.substring(20, 32)}';
  }

  Future<void> dispose() async {
    await _foregroundSub?.cancel();
    await _openedSub?.cancel();
    await _tokenRefreshSub?.cancel();
    await _tapController.close();
  }
}
