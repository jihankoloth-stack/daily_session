import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:mini_project/firebase_options.dart';

class FirebaseBootstrap {
  FirebaseBootstrap._();

  static bool _isInitialized = false;
  static String? _errorMessage;

  static bool get isInitialized => _isInitialized;
  static String? get errorMessage => _errorMessage;

  static Future<bool> initialize() async {
    if (_isInitialized) return true;
    try {
      if (Firebase.apps.isNotEmpty) {
        _isInitialized = true;
        _errorMessage = null;
        return true;
      }

      if (DefaultFirebaseOptions.isConfigured) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      } else {
        // Falls back to native configuration (e.g., android/app/google-services.json).
        await Firebase.initializeApp();
      }
      _isInitialized = true;
      _errorMessage = null;
      return true;
    } catch (e, stack) {
      debugPrint('Firebase initialization error: $e\n$stack');
      _isInitialized = false;
      _errorMessage =
          'Firebase is not configured yet. Add google-services.json or run `flutterfire configure` to enable live authentication and Firestore persistence.';
      return false;
    }
  }
}
