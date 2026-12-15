import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

class ErrorHandler {
  ErrorHandler._();

  static String getMessage(Object error) {
    if (error is AuthRetryableFetchException || error is SocketException) {
      return 'Unable to reach Supabase. Check your connection and try again.';
    }
    if (error is AuthException) {
      return switch (error.code) {
        'invalid_credentials' => 'Incorrect email or password.',
        'email_not_confirmed' => 'Confirm your email before signing in.',
        'email_exists' || 'user_already_exists' =>
          'An account already exists with this email address.',
        'email_address_invalid' || 'validation_failed' =>
          'Check the email address and other fields and try again.',
        'weak_password' => 'Choose a stronger password.',
        'over_request_rate_limit' || 'over_email_send_rate_limit' =>
          'Too many attempts. Wait a moment and try again.',
        'session_not_found' ||
        'refresh_token_not_found' ||
        'refresh_token_already_used' => 'Your session expired. Sign in again.',
        'unexpected_failure' =>
          'Supabase could not complete the request. Try again or contact support.',
        _ => error.message,
      };
    }
    if (error is PostgrestException) {
      return switch (error.code) {
        '42501' => 'You do not have access to this record.',
        '23505' => 'A matching record already exists.',
        'PGRST205' || '42P01' =>
          'The application database has not been set up. Contact support.',
        _ => 'Unable to access the application database. Please try again.',
      };
    }
    if (error is TimeoutException) {
      return 'Connection timed out. Please try again.';
    }
    if (error is StorageException) return error.message;
    return error.toString().replaceFirst('Exception: ', '');
  }
}
