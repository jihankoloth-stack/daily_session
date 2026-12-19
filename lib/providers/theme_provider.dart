import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists Light / Dark theme preference using SharedPreferences.
class ThemeProvider extends ChangeNotifier {
  static const String _prefKey = 'app_theme_mode';

  ThemeMode _themeMode = ThemeMode.light;

  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;

  ThemeProvider() {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      final next = saved == 'dark' ? ThemeMode.dark : ThemeMode.light;
      if (next != _themeMode) {
        _themeMode = next;
        notifyListeners();
      }
    } catch (_) {
      // Ignore storage errors in tests or restricted environments.
    }
  }

  Future<void> setDarkMode(bool enabled) async {
    final next = enabled ? ThemeMode.dark : ThemeMode.light;
    if (next == _themeMode) return;
    _themeMode = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, enabled ? 'dark' : 'light');
    } catch (_) {
      // Ignore storage errors.
    }
  }

  Future<void> toggle() => setDarkMode(!isDarkMode);
}
