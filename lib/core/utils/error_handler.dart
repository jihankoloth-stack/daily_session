import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class ErrorHandler {
  ErrorHandler._();

  static String getMessage(Object error) {
    if (error is GoogleSignInException) {
      switch (error.code) {
        case GoogleSignInExceptionCode.canceled:
          return 'Google sign-in was cancelled.';
        case GoogleSignInExceptionCode.interrupted:
          return 'Google sign-in was interrupted. Please try again.';
        case GoogleSignInExceptionCode.clientConfigurationError:
          return 'Google Sign-In is not configured properly for this app. Verify your OAuth client ID and SHA-1 fingerprint.';
        case GoogleSignInExceptionCode.providerConfigurationError:
          return 'Google Sign-In is unavailable or misconfigured on this device.';
        case GoogleSignInExceptionCode.uiUnavailable:
          return 'Unable to display the Google Sign-In prompt right now.';
        case GoogleSignInExceptionCode.userMismatch:
          return 'Selected Google account does not match the active session.';
        case GoogleSignInExceptionCode.unknownError:
          return error.description ?? 'Google Sign-In failed. Please try again.';
      }
    }

    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'user-not-found':
          return 'No account found with this email address.';
        case 'wrong-password':
        case 'invalid-credential':
          return 'Incorrect email or password. Please try again.';
        case 'email-already-in-use':
          return 'An account already exists with this email address.';
        case 'invalid-email':
          return 'Please enter a valid email address.';
        case 'weak-password':
          return 'Password is too weak. Use at least 6 characters.';
        case 'user-disabled':
          return 'This account has been disabled. Contact support.';
        case 'too-many-requests':
          return 'Too many attempts. Please wait a moment and try again.';
        case 'requires-recent-login':
          return 'Please log out and sign back in before changing sensitive account details.';
        case 'account-exists-with-different-credential':
          return 'An account already exists with this email using a different sign-in method.';
        case 'operation-not-allowed':
          return 'This sign-in method is not enabled in Firebase Authentication.';
        case 'popup-blocked':
          return 'Sign-in popup was blocked by your browser. Please allow popups and try again.';
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
          return 'Google sign-in was cancelled.';
        case 'network-request-failed':
          return 'No internet connection. Please check your network and try again.';
        default:
          return error.message ?? 'Authentication failed. Please try again.';
      }
    }

    if (error is FirebaseException) {
      switch (error.code) {
        case 'permission-denied':
          return 'Permission denied. Please verify you are signed in and have access.';
        case 'unavailable':
        case 'network-request-failed':
          return 'Network unavailable. Please check your internet connection.';
        case 'deadline-exceeded':
          return 'Request timed out. Please try again.';
        case 'not-found':
          return 'The requested record could not be found.';
        default:
          return error.message ?? 'Database error occurred. Please try again.';
      }
    }

    if (error is SocketException) {
      return 'No internet connection. Please check your network and retry.';
    }

    if (error is TimeoutException) {
      return 'Connection timed out. Please try again.';
    }

    final raw = error.toString();
    if (raw.startsWith('Exception: ')) {
      return raw.substring('Exception: '.length);
    }
    return raw;
  }
}
