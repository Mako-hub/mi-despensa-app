import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/strings_de.dart';
import 'package:mi_despensa_app/l10n/strings_en.dart';
import 'package:mi_despensa_app/l10n/strings_es.dart';
import 'package:mi_despensa_app/l10n/strings_fr.dart';
import 'package:mi_despensa_app/l10n/strings_it.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';

/// Diccionario multilingüe centralizado (ES / EN / DE / IT / FR).
class AppStrings {
  AppStrings._();

  static const List<String> supportedCodes = ['es', 'en', 'de', 'it', 'fr'];

  /// Nombre de cada idioma en ese idioma.
  static const Map<String, String> nativeNames = {
    'es': 'Español',
    'en': 'English',
    'de': 'Deutsch',
    'it': 'Italiano',
    'fr': 'Français',
  };

  static const Map<String, Map<String, String>> _translations = {
    'es': stringsEs,
    'en': stringsEn,
    'de': stringsDe,
    'it': stringsIt,
    'fr': stringsFr,
  };

  static Iterable<String> get supportedKeys => stringsEs.keys;

  static Map<String, String> mapFor(String langCode) {
    final normalized = normalizeCode(langCode);
    return _translations[normalized] ?? stringsEs;
  }

  static String normalizeCode(String? code) {
    if (code == null || code.trim().isEmpty) return 'es';
    final short = code.trim().split(RegExp(r'[-_]')).first.toLowerCase();
    return supportedCodes.contains(short) ? short : 'es';
  }

  static String get currentLocaleCode => normalizeCode(Intl.defaultLocale);

  static String translate(
    String langCode,
    String key, [
    Map<String, Object?>? params,
  ]) {
    final normalized = normalizeCode(langCode);
    final map = _translations[normalized] ?? stringsEs;
    var text = map[key] ?? stringsEs[key] ?? key;
    if (params != null && params.isNotEmpty) {
      params.forEach((paramKey, value) {
        text = text.replaceAll('{$paramKey}', '${value ?? ''}');
      });
    }
    return text;
  }

  /// Resuelve variantes `singular|plural` según [count] y reemplaza `{count}`
  /// junto con cualquier parámetro adicional.
  static String translatePlural(
    String langCode,
    String key,
    num count, [
    Map<String, Object?>? params,
  ]) {
    final raw = translate(langCode, key);
    final parts = raw.split('|');
    var template = parts.length >= 2 ? (count == 1 ? parts[0] : parts[1]) : raw;
    final merged = <String, Object?>{'count': count, ...?params};
    merged.forEach((paramKey, value) {
      template = template.replaceAll('{$paramKey}', '${value ?? ''}');
    });
    return template;
  }

  static String roleLabel(String langCode, UserRole? role) {
    switch (role) {
      case UserRole.admin:
        return translate(langCode, 'role_admin');
      case UserRole.owner:
        return translate(langCode, 'role_owner');
      case UserRole.globalManager:
        return translate(langCode, 'role_global_manager');
      case UserRole.restaurantManager:
        return translate(langCode, 'role_manager');
      case UserRole.employee:
        return translate(langCode, 'role_employee');
      case UserRole.viewer:
        return translate(langCode, 'role_viewer');
      case null:
        return translate(langCode, 'role_user');
    }
  }

  static String authErrorMessage(
    String langCode,
    String firebaseCode, [
    String? fallbackMessage,
  ]) {
    switch (firebaseCode) {
      case 'user-not-found':
        return translate(langCode, 'auth_user_not_found');
      case 'wrong-password':
        return translate(langCode, 'auth_wrong_password');
      case 'invalid-credential':
        return translate(langCode, 'auth_invalid_credential');
      case 'invalid-email':
        return translate(langCode, 'auth_invalid_email');
      case 'user-disabled':
        return translate(langCode, 'auth_user_disabled');
      case 'too-many-requests':
        return translate(langCode, 'auth_too_many_requests');
      case 'network-request-failed':
        return translate(langCode, 'auth_network_error');
      case 'email-already-in-use':
        return translate(langCode, 'auth_email_in_use');
      case 'operation-not-allowed':
        return translate(langCode, 'auth_operation_not_allowed');
      case 'weak-password':
        return translate(langCode, 'auth_weak_password');
      default:
        return translate(langCode, 'auth_sign_in_failed', {
          'error': fallbackMessage ?? firebaseCode,
        });
    }
  }
}

extension AppStringsX on BuildContext {
  String get langCode => Provider.of<LocaleProvider>(this).languageCode;

  String get langCodeRead =>
      Provider.of<LocaleProvider>(this, listen: false).languageCode;

  String tr(String key, [Map<String, Object?>? params]) =>
      AppStrings.translate(langCode, key, params);

  /// Usar dentro de callbacks (`onPressed`, `async`, `SnackBar`, `showDialog`)
  /// donde `listen: true` lanzaría una excepción de Provider.
  String trRead(String key, [Map<String, Object?>? params]) =>
      AppStrings.translate(langCodeRead, key, params);

  String trPlural(String key, num count, [Map<String, Object?>? params]) =>
      AppStrings.translatePlural(langCode, key, count, params);

  String trPluralRead(String key, num count, [Map<String, Object?>? params]) =>
      AppStrings.translatePlural(langCodeRead, key, count, params);
}
