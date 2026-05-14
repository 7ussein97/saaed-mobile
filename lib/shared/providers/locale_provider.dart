import 'package:flutter/material.dart';

/// Provider to manage app locale (English/Arabic)
class LocaleProvider extends ChangeNotifier {
  Locale _locale = const Locale('en');

  Locale get locale => _locale;
  
  bool get isArabic => _locale.languageCode == 'ar';
  bool get isEnglish => _locale.languageCode == 'en';

  void setLocale(Locale locale) {
    if (!['en', 'ar'].contains(locale.languageCode)) return;
    _locale = locale;
    notifyListeners();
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
