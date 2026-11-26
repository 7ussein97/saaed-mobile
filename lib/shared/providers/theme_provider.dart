import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Provider to manage the app theme (system / light / dark), persisted across
/// launches in secure storage.
class ThemeProvider extends ChangeNotifier {
  static const _themeKey = 'saaed_theme';

  final FlutterSecureStorage _storage;

  ThemeProvider({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  /// Load the persisted theme mode. Call once at startup.
  Future<void> load() async {
    try {
      final stored = await _storage.read(key: _themeKey);
      _mode = _fromString(stored);
      notifyListeners();
    } catch (e) {
      debugPrint('ThemeProvider load error: $e');
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    try {
      await _storage.write(key: _themeKey, value: _toString(mode));
    } catch (e) {
      debugPrint('ThemeProvider persist error: $e');
    }
  }

  static ThemeMode _fromString(String? value) {
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  static String _toString(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }
}
