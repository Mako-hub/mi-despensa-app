import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';

class LocaleProvider with ChangeNotifier {
  static const String _langKey = 'app_language';
  String _languageCode = 'es';

  String get languageCode => _languageCode;
  Locale get locale => Locale(_languageCode);

  LocaleProvider() {
    _initLocale();
  }

  Future<void> _initLocale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_langKey);
      if (saved != null && AppStrings.supportedCodes.contains(saved)) {
        _languageCode = saved;
        notifyListeners();
        return;
      }
      final deviceLang = PlatformDispatcher.instance.locale.languageCode;
      if (AppStrings.supportedCodes.contains(deviceLang)) {
        _languageCode = deviceLang;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> setLanguage(String code) async {
    if (!AppStrings.supportedCodes.contains(code)) return;
    _languageCode = code;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_langKey, code);
    } catch (_) {}
  }
}
