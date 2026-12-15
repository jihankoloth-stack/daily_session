import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/firebase_options.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/services/firestore_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Authentication tokens returned by a Google Sign-In flow.
class GoogleAuthTokens {
  final String? idToken;
  final String? accessToken;

  const GoogleAuthTokens({this.idToken, this.accessToken});
}

/// Abstraction over Google Sign-In so [AuthService] can be unit tested.
abstract class GoogleSignInClient {
  Future<GoogleAuthTokens?> signIn();
  Future<void> signOut();
}

/// Default [GoogleSignInClient] backed by `google_sign_in` 7.x.
class DefaultGoogleSignInClient implements GoogleSignInClient {
  static Future<void>? _initFuture;
  static bool _isInitialized = false;

  bool get _isSupportedPlatform {
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  Future<void> _ensureInitialized() async {
    if (_isInitialized) return;
    _initFuture ??= _initializeInternal();
    try {
      await _initFuture;
      _isInitialized = true;
    } catch (_) {
      _initFuture = null;
      rethrow;
    }
  }

  Future<void> _initializeInternal() async {
    String? clientId;
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS) &&
        DefaultFirebaseOptions.isConfigured) {
      final configuredId = DefaultFirebaseOptions.currentPlatform.iosClientId;
      if (configuredId != null && configuredId.isNotEmpty) {
        clientId = configuredId;
      }
    }
    await GoogleSignIn.instance.initialize(clientId: clientId);
  }

  @override
  Future<GoogleAuthTokens?> signIn() async {
    if (!_isSupportedPlatform) {
      throw Exception(
        'Google Sign-In is supported on Android, iOS, macOS, and Web.',
      );
    }

    await _ensureInitialized();

    try {
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      String? accessToken;
      try {
        final authz = await account.authorizationClient
            .authorizationForScopes(const ['email', 'profile']);
        accessToken = authz?.accessToken;
      } catch (_) {
        // Optional access token lookup; ID token is sufficient for Firebase.
      }

      if ((idToken == null || idToken.isEmpty) &&
          (accessToken == null || accessToken.isEmpty)) {
        throw Exception(
          'Google Sign-In did not return authentication tokens. Check your OAuth configuration in Firebase.',
        );
      }

      return GoogleAuthTokens(idToken: idToken, accessToken: accessToken);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    if (!_isSupportedPlatform || !_isInitialized) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Ignore Google Sign-In sign-out errors when logging out of Firebase.
    }
  }
}

class AuthService {
  final FirebaseAuth _auth;
  final FirestoreService _firestore;
  final GoogleSignInClient _googleClient;

  AuthService({
    FirebaseAuth? auth,
    FirestoreService? firestoreService,
    GoogleSignInClient? googleSignInClient,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestoreService ?? FirestoreService(),
       _googleClient = googleSignInClient ?? DefaultGoogleSignInClient();

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _firestore.collection(AppConstants.usersCollection);

  Future<UserModel> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final trimmedName = name.trim();
    final trimmedEmail = email.trim();

    final credential = await _auth.createUserWithEmailAndPassword(
      email: trimmedEmail,
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw Exception('Failed to create user account.');
    }

    await user.updateDisplayName(trimmedName);

    final now = DateTime.now();
    final model = UserModel(
      uid: user.uid,
      name: trimmedName,
      email: trimmedEmail,
      photoUrl: user.photoURL,
      role: 'Coordinator',
      createdAt: now,
      updatedAt: now,
    );

    await _usersRef.doc(user.uid).set(model.toMap());
    await _saveLocalEmail(trimmedEmail);
    return model;
  }

  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim();
    final credential = await _auth.signInWithEmailAndPassword(
      email: trimmedEmail,
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw Exception('Login failed. Please try again.');
    }

    await _saveLocalEmail(trimmedEmail);
    return ensureUserProfile(user);
  }

  /// Signs in with Google and returns the user's profile, or `null` if cancelled.
  Future<UserModel?> signInWithGoogle() async {
    UserCredential userCredential;

    if (kIsWeb) {
      final provider = GoogleAuthProvider()
        ..addScope('email')
        ..addScope('profile');
      try {
        userCredential = await _auth.signInWithPopup(provider);
      } on FirebaseAuthException catch (e) {
        if (e.code == 'popup-closed-by-user' ||
            e.code == 'cancelled-popup-request') {
          return null;
        }
        rethrow;
      }
    } else {
      final tokens = await _googleClient.signIn();
      if (tokens == null) {
        return null;
      }
      final credential = GoogleAuthProvider.credential(
        idToken: tokens.idToken,
        accessToken: tokens.accessToken,
      );
      userCredential = await _auth.signInWithCredential(credential);
    }

    final user = userCredential.user;
    if (user == null) {
      throw Exception('Google sign-in failed. Please try again.');
    }

    final email = user.email?.trim();
    if (email != null && email.isNotEmpty) {
      await _saveLocalEmail(email);
    }
    return ensureUserProfile(user);
  }

  Future<UserModel> ensureUserProfile(User user) async {
    final doc = await _usersRef.doc(user.uid).get();
    if (doc.exists && doc.data() != null) {
      final existing = UserModel.fromMap(doc.data()!, user.uid);
      final userPhoto = user.photoURL;
      if ((existing.photoUrl == null || existing.photoUrl!.isEmpty) &&
          userPhoto != null &&
          userPhoto.isNotEmpty) {
        final updated = existing.copyWith(
          photoUrl: userPhoto,
          updatedAt: DateTime.now(),
        );
        await _usersRef
            .doc(user.uid)
            .set(updated.toMap(), SetOptions(merge: true));
        return updated;
      }
      return existing;
    }

    final now = DateTime.now();
    final fallbackName = (user.displayName?.trim().isNotEmpty ?? false)
        ? user.displayName!.trim()
        : (user.email?.split('@').first ?? 'Coordinator');

    final model = UserModel(
      uid: user.uid,
      name: fallbackName,
      email: user.email ?? '',
      photoUrl: user.photoURL,
      role: 'Coordinator',
      createdAt: now,
      updatedAt: now,
    );
    await _usersRef.doc(user.uid).set(model.toMap());
    return model;
  }

  Future<UserModel?> getUserProfile(String uid) async {
    final doc = await _usersRef.doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return UserModel.fromMap(doc.data()!, uid);
  }

  Stream<UserModel?> watchUserProfile(String uid) {
    return _usersRef.doc(uid).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return UserModel.fromMap(doc.data()!, uid);
    });
  }

  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<UserModel> updateProfile({
    required UserModel current,
    required String name,
    String? email,
    String? photoUrl,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('You must be signed in to update your profile.');
    }

    final trimmedName = name.trim();
    if (trimmedName != user.displayName) {
      await user.updateDisplayName(trimmedName);
    }

    if (photoUrl != null && photoUrl != user.photoURL) {
      await user.updatePhotoURL(photoUrl);
    }

    final trimmedEmail = email?.trim();
    if (trimmedEmail != null &&
        trimmedEmail.isNotEmpty &&
        trimmedEmail != current.email) {
      await user.verifyBeforeUpdateEmail(trimmedEmail);
    }

    final updated = current.copyWith(
      name: trimmedName,
      email: (trimmedEmail != null && trimmedEmail.isNotEmpty)
          ? trimmedEmail
          : current.email,
      photoUrl: photoUrl ?? current.photoUrl,
      updatedAt: DateTime.now(),
    );

    await _usersRef.doc(current.uid).set(updated.toMap(), SetOptions(merge: true));
    return updated;
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw Exception('No authenticated user found.');
    }
    if (user.providerData.isNotEmpty &&
        !user.providerData.any(
          (info) => info.providerId == EmailAuthProvider.PROVIDER_ID,
        )) {
      throw Exception('Password changes are managed by your Google account.');
    }

    final cred = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(cred);
    await user.updatePassword(newPassword);
  }

  Future<void> logout() async {
    await _googleClient.signOut();
    await _auth.signOut();
  }

  Future<void> _saveLocalEmail(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.prefRememberedEmail, email);
  }

  Future<String?> getRememberedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(AppConstants.prefRememberedEmail);
  }
}
