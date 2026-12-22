import 'package:mi_despensa_app/l10n/app_strings.dart';

class FormValidators {
  static String _lang(String? lang) => lang != null
      ? AppStrings.normalizeCode(lang)
      : AppStrings.currentLocaleCode;

  static double? parseLocalizedDouble(String? value) {
    if (value == null) return null;
    final normalized = value.trim().replaceAll(',', '.');
    if (normalized.isEmpty) return null;
    return double.tryParse(normalized);
  }

  static String? validateEmail(String? value, {String? lang}) {
    final l = _lang(lang);
    if (value == null || value.isEmpty) {
      return AppStrings.translate(l, 'val_email_required');
    }
    if (!RegExp(r'^[\w-\.\+]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value)) {
      return AppStrings.translate(l, 'val_email_invalid');
    }
    return null;
  }

  static String? validatePassword(String? value, {String? lang}) {
    final l = _lang(lang);
    if (value == null || value.isEmpty) {
      return AppStrings.translate(l, 'val_password_required');
    }
    if (value.length < 6) {
      return AppStrings.translate(l, 'val_password_min');
    }
    return null;
  }

  static String? validateRequired(
    String? value, {
    String? fieldName,
    String? lang,
  }) {
    final l = _lang(lang);
    final field = fieldName ?? AppStrings.translate(l, 'val_default_field');
    if (value == null || value.trim().isEmpty) {
      return AppStrings.translate(l, 'val_required', {'field': field});
    }
    return null;
  }

  static String? validateNumber(
    String? value, {
    String? fieldName,
    String? lang,
  }) {
    final l = _lang(lang);
    final field = fieldName ?? AppStrings.translate(l, 'val_default_field');
    if (value == null || value.trim().isEmpty) {
      return AppStrings.translate(l, 'val_required', {'field': field});
    }
    if (parseLocalizedDouble(value) == null) {
      return AppStrings.translate(l, 'val_invalid_number', {'field': field});
    }
    return null;
  }

  static String? validateOptionalNonNegativeNumber(
    String? value, {
    String? fieldName,
    String? lang,
  }) {
    if (value == null || value.trim().isEmpty) return null;
    final l = _lang(lang);
    final field = fieldName ?? AppStrings.translate(l, 'val_default_field');
    final parsed = parseLocalizedDouble(value);
    if (parsed == null) {
      return AppStrings.translate(l, 'val_invalid_number', {'field': field});
    }
    if (parsed < 0) {
      return AppStrings.translate(l, 'val_not_negative', {'field': field});
    }
    return null;
  }

  static String? validatePositiveNumber(
    String? value, {
    String? fieldName,
    String? lang,
  }) {
    final l = _lang(lang);
    final field = fieldName ?? AppStrings.translate(l, 'val_default_field');
    final numberError = validateNumber(value, fieldName: field, lang: l);
    if (numberError != null) return numberError;

    if (parseLocalizedDouble(value)! <= 0) {
      return AppStrings.translate(l, 'val_greater_than_zero', {'field': field});
    }
    return null;
  }

  static String? validateNonNegativeNumber(
    String? value, {
    String? fieldName,
    String? lang,
  }) {
    final l = _lang(lang);
    final field = fieldName ?? AppStrings.translate(l, 'val_default_field');
    final numberError = validateNumber(value, fieldName: field, lang: l);
    if (numberError != null) return numberError;

    if (parseLocalizedDouble(value)! < 0) {
      return AppStrings.translate(l, 'val_not_negative', {'field': field});
    }
    return null;
  }

  static String? validateMinLength(
    String? value,
    int minLength, {
    String? fieldName,
    String? lang,
  }) {
    final l = _lang(lang);
    final field = fieldName ?? AppStrings.translate(l, 'val_default_field');
    if (value == null || value.isEmpty) {
      return AppStrings.translate(l, 'val_required', {'field': field});
    }
    if (value.length < minLength) {
      return AppStrings.translate(
          l, 'val_min_length', {'field': field, 'min': minLength});
    }
    return null;
  }

  static String? validateMaxLength(
    String? value,
    int maxLength, {
    String? fieldName,
    String? lang,
  }) {
    final l = _lang(lang);
    final field = fieldName ?? AppStrings.translate(l, 'val_default_field');
    if (value != null && value.length > maxLength) {
      return AppStrings.translate(
          l, 'val_max_length', {'field': field, 'max': maxLength});
    }
    return null;
  }

  static String? validatePhoneNumber(String? value, {String? lang}) {
    final l = _lang(lang);
    if (value == null || value.isEmpty) {
      return AppStrings.translate(l, 'val_phone_required');
    }
    final phoneRegex = RegExp(r'^[+]*[(]{0,1}[0-9]{1,4}[)]{0,1}[-\s\./0-9]*$');
    if (!phoneRegex.hasMatch(value)) {
      return AppStrings.translate(l, 'val_phone_invalid');
    }
    return null;
  }

  static String? validateDate(
    DateTime? value, {
    String? fieldName,
    String? lang,
  }) {
    final l = _lang(lang);
    final field = fieldName ?? AppStrings.translate(l, 'val_date_field');
    if (value == null) {
      return AppStrings.translate(l, 'val_date_required', {'field': field});
    }
    return null;
  }

  static String? validateFutureDate(
    DateTime? value, {
    String? fieldName,
    String? lang,
  }) {
    final l = _lang(lang);
    final field = fieldName ?? AppStrings.translate(l, 'val_date_field');
    final dateError = validateDate(value, fieldName: field, lang: l);
    if (dateError != null) return dateError;

    if (value!.isBefore(DateTime.now())) {
      return AppStrings.translate(l, 'val_date_past', {'field': field});
    }
    return null;
  }

  static String? validatePastDate(
    DateTime? value, {
    String? fieldName,
    String? lang,
  }) {
    final l = _lang(lang);
    final field = fieldName ?? AppStrings.translate(l, 'val_date_field');
    final dateError = validateDate(value, fieldName: field, lang: l);
    if (dateError != null) return dateError;

    if (value!.isAfter(DateTime.now())) {
      return AppStrings.translate(l, 'val_date_future', {'field': field});
    }
    return null;
  }

  static String? validateMaxGreaterThanMin(
    String? maxValue,
    String? minValue, {
    String? maxFieldName,
    String? minFieldName,
    String? lang,
  }) {
    final l = _lang(lang);
    final maxField = maxFieldName ?? AppStrings.translate(l, 'val_max_field');
    final minField = minFieldName ?? AppStrings.translate(l, 'val_min_field');
    if (maxValue != null &&
        maxValue.trim().isNotEmpty &&
        minValue != null &&
        minValue.trim().isNotEmpty) {
      final max = parseLocalizedDouble(maxValue);
      final min = parseLocalizedDouble(minValue);

      if (max == null) {
        return AppStrings.translate(
            l, 'val_invalid_number', {'field': maxField});
      }
      if (min != null && max <= min) {
        return AppStrings.translate(l, 'val_max_gt_min', {
          'maxField': maxField,
          'minField': minField,
        });
      }
    }
    return null;
  }
}
