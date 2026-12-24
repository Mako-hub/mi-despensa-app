import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/validators.dart';

/// Error de un nombre vacío o ya usado en [others]; null si sirve. No
/// distingue mayúsculas ni acentos.
String? catalogNameError(
  String name,
  Iterable<String> others, {
  required String duplicateKey,
  required String lang,
}) {
  final key = InventoryQuery.fold(name.trim());
  if (key.isEmpty) return AppStrings.translate(lang, 'write_a_name');
  final taken = others.any((other) => InventoryQuery.fold(other.trim()) == key);
  return taken ? AppStrings.translate(lang, duplicateKey) : null;
}

/// Error del rango de un equipo de frío: hacen falta los dos límites y el
/// mínimo tiene que ser menor.
String? coldRangeError(String min, String max, {required String lang}) {
  final low = FormValidators.parseLocalizedDouble(min);
  final high = FormValidators.parseLocalizedDouble(max);
  return low == null || high == null || low >= high
      ? AppStrings.translate(lang, 'temp_range_error')
      : null;
}
