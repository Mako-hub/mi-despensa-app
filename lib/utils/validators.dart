class FormValidators {
  static double? parseLocalizedDouble(String? value) {
    if (value == null) return null;
    final normalized = value.trim().replaceAll(',', '.');
    if (normalized.isEmpty) return null;
    return double.tryParse(normalized);
  }

  static String? validateEmail(String? value) {
    if (value == null || value.isEmpty) {
      return 'El email es requerido';
    }
    // Expresión regular actualizada para permitir el símbolo '+'
    if (!RegExp(r'^[\w-\.\+]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value)) {
      return 'Ingresa un email válido';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'La contraseña es requerida';
    }
    if (value.length < 6) {
      return 'La contraseña debe tener al menos 6 caracteres';
    }
    return null;
  }

  static String? validateRequired(String? value,
      {String fieldName = 'Este campo'}) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName es requerido';
    }
    return null;
  }

  static String? validateNumber(String? value,
      {String fieldName = 'Este campo'}) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName es requerido';
    }
    if (parseLocalizedDouble(value) == null) {
      return '$fieldName debe ser un número válido';
    }
    return null;
  }

  static String? validateOptionalNonNegativeNumber(String? value,
      {String fieldName = 'Este campo'}) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = parseLocalizedDouble(value);
    if (parsed == null) {
      return '$fieldName debe ser un número válido';
    }
    if (parsed < 0) {
      return '$fieldName no puede ser negativo';
    }
    return null;
  }

  static String? validatePositiveNumber(String? value,
      {String fieldName = 'Este campo'}) {
    final numberError = validateNumber(value, fieldName: fieldName);
    if (numberError != null) return numberError;

    if (parseLocalizedDouble(value)! <= 0) {
      return '$fieldName debe ser mayor a 0';
    }
    return null;
  }

  static String? validateNonNegativeNumber(String? value,
      {String fieldName = 'Este campo'}) {
    final numberError = validateNumber(value, fieldName: fieldName);
    if (numberError != null) return numberError;

    if (parseLocalizedDouble(value)! < 0) {
      return '$fieldName no puede ser negativo';
    }
    return null;
  }

  static String? validateMinLength(String? value, int minLength,
      {String fieldName = 'Este campo'}) {
    if (value == null || value.isEmpty) {
      return '$fieldName es requerido';
    }
    if (value.length < minLength) {
      return '$fieldName debe tener al menos $minLength caracteres';
    }
    return null;
  }

  static String? validateMaxLength(String? value, int maxLength,
      {String fieldName = 'Este campo'}) {
    if (value != null && value.length > maxLength) {
      return '$fieldName no puede tener más de $maxLength caracteres';
    }
    return null;
  }

  static String? validatePhoneNumber(String? value) {
    if (value == null || value.isEmpty) {
      return 'El número de teléfono es requerido';
    }
    final phoneRegex = RegExp(r'^[+]*[(]{0,1}[0-9]{1,4}[)]{0,1}[-\s\./0-9]*$');
    if (!phoneRegex.hasMatch(value)) {
      return 'Ingresa un número de teléfono válido';
    }
    return null;
  }

  static String? validateDate(DateTime? value,
      {String fieldName = 'La fecha'}) {
    if (value == null) {
      return '$fieldName es requerida';
    }
    return null;
  }

  static String? validateFutureDate(DateTime? value,
      {String fieldName = 'La fecha'}) {
    final dateError = validateDate(value, fieldName: fieldName);
    if (dateError != null) return dateError;

    if (value!.isBefore(DateTime.now())) {
      return '$fieldName no puede ser en el pasado';
    }
    return null;
  }

  static String? validatePastDate(DateTime? value,
      {String fieldName = 'La fecha'}) {
    final dateError = validateDate(value, fieldName: fieldName);
    if (dateError != null) return dateError;

    if (value!.isAfter(DateTime.now())) {
      return '$fieldName no puede ser en el futuro';
    }
    return null;
  }

  static String? validateMaxGreaterThanMin(String? maxValue, String? minValue,
      {String maxFieldName = 'Máximo', String minFieldName = 'Mínimo'}) {
    if (maxValue != null &&
        maxValue.trim().isNotEmpty &&
        minValue != null &&
        minValue.trim().isNotEmpty) {
      final max = parseLocalizedDouble(maxValue);
      final min = parseLocalizedDouble(minValue);

      if (max == null) {
        return '$maxFieldName debe ser un número válido';
      }
      if (min != null && max <= min) {
        return '$maxFieldName debe ser mayor que $minFieldName';
      }
    }
    return null;
  }
}
