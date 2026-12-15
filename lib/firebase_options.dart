import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Default Firebase configuration options.
///
/// Replace placeholder values by running `flutterfire configure` from the
/// project root, or provide `android/app/google-services.json` on Android.
class DefaultFirebaseOptions {
  static const String _placeholder = 'REPLACE_WITH_YOUR_FIREBASE_VALUE';

  static bool get isConfigured {
    if (kIsWeb) {
      return web.apiKey != _placeholder && web.appId != _placeholder;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android.apiKey != _placeholder && android.appId != _placeholder;
      case TargetPlatform.iOS:
        return ios.apiKey != _placeholder && ios.appId != _placeholder;
      default:
        return false;
    }
  }

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDXdrmIS9Avykd6gT8gZu94ixP-Hp0NnR8',
    appId: '1:142424321302:web:83c074d7ea31a2d688f437',
    messagingSenderId: '142424321302',
    projectId: 'daily-session-manager',
    authDomain: 'daily-session-manager.firebaseapp.com',
    storageBucket: 'daily-session-manager.firebasestorage.app',
    measurementId: 'G-9B6DPD0FY9',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDpRd_BrF_8iHygum71i1GOC79C-JXD9BY',
    appId: '1:142424321302:android:4374c82c7d76f31288f437',
    messagingSenderId: '142424321302',
    projectId: 'daily-session-manager',
    storageBucket: 'daily-session-manager.firebasestorage.app',
  );
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCS_VYp2KtVwpaPOxU2hdukizKFX00Vgi4',
    appId: '1:142424321302:ios:6c3526db3e66a91f88f437',
    messagingSenderId: '142424321302',
    projectId: 'daily-session-manager',
    storageBucket: 'daily-session-manager.firebasestorage.app',
    iosBundleId: 'com.example.miniProject',
  );
}
