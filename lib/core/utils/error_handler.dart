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
        'user_banned' =>
          'This account is disabled. Please contact the Administrator.',
        'over_email_send_rate_limit' =>
          'Email sending limit reached. Too many confirmation or password reset emails were sent. Please wait before requesting another email.',
        'over_request_rate_limit' =>
          'Too many authentication requests were sent to Supabase. Please wait a moment before trying again.',
        'session_not_found' ||
        'refresh_token_not_found' ||
        'refresh_token_already_used' => 'Your session expired. Sign in again.',
        'unexpected_failure' =>
          'Supabase could not complete the request. Try again or contact support.',
        _ =>
          error.statusCode == '429'
              ? (error.message.toLowerCase().contains('email')
                    ? 'Email sending limit reached. Too many confirmation or password reset emails were sent. Please wait before requesting another email.'
                    : 'Too many authentication requests were sent to Supabase. Please wait a moment before trying again.')
              : (error.message.isNotEmpty
                    ? error.message
                    : 'Authentication failed. Please try again.'),
      };
    }
    if (error is PostgrestException) {
      return switch (error.code) {
        '42501' =>
          error.message.isNotEmpty
              ? error.message
              : 'You do not have access to this record.',
        '22023' || 'P0001' => error.message,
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
