import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';

class LocaleProvider with ChangeNotifier {
  static const String _langKey = 'app_language';
  static bool _dateFormattingInitialized = false;
  String _languageCode = 'es';

  String get languageCode => _languageCode;
  Locale get locale => Locale(_languageCode);

  LocaleProvider() {
    Intl.defaultLocale = _languageCode;
    _ensureDateFormatting();
    _initLocale();
  }

  static Future<void> _ensureDateFormatting() async {
    if (_dateFormattingInitialized) return;
    _dateFormattingInitialized = true;
    for (final code in AppStrings.supportedCodes) {
      try {
        await initializeDateFormatting(code);
      } catch (_) {}
    }
  }

  Future<void> _initLocale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_langKey);
      if (saved != null && AppStrings.supportedCodes.contains(saved)) {
        _applyLanguage(saved);
        return;
      }
      final deviceLang = PlatformDispatcher.instance.locale.languageCode;
      if (AppStrings.supportedCodes.contains(deviceLang)) {
        _applyLanguage(deviceLang);
      }
    } catch (_) {}
  }

  void _applyLanguage(String code) {
    _languageCode = code;
    Intl.defaultLocale = code;
    notifyListeners();
  }

  Future<void> setLanguage(String code) async {
    if (!AppStrings.supportedCodes.contains(code)) return;
    _applyLanguage(code);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_langKey, code);
    } catch (_) {}
  }
}
