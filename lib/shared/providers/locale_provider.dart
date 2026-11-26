import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Provider to manage app locale (English/Arabic), persisted across launches.
class LocaleProvider extends ChangeNotifier {
  static const _localeKey = 'saaed_locale';

  final FlutterSecureStorage _storage;

  LocaleProvider({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  Locale _locale = const Locale('en');

  Locale get locale => _locale;

  bool get isArabic => _locale.languageCode == 'ar';
  bool get isEnglish => _locale.languageCode == 'en';

  /// Load the persisted locale. Call once at startup.
  Future<void> load() async {
    try {
      final stored = await _storage.read(key: _localeKey);
      if (stored != null && ['en', 'ar'].contains(stored)) {
        _locale = Locale(stored);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('LocaleProvider load error: $e');
    }
  }

  void setLocale(Locale locale) {
    if (!['en', 'ar'].contains(locale.languageCode)) return;
    _locale = locale;
    notifyListeners();
    _persist(locale.languageCode);
  }

  Future<void> _persist(String code) async {
    try {
      await _storage.write(key: _localeKey, value: code);
    } catch (e) {
      debugPrint('LocaleProvider persist error: $e');
    }
  }

  void setEnglish() {
    setLocale(const Locale('en'));
  }

  void setArabic() {
    setLocale(const Locale('ar'));
  }

  void toggleLocale() {
    if (_locale.languageCode == 'en') {
      setArabic();
    } else {
      setEnglish();
    }
  }
}
