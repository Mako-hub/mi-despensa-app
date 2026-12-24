import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/validators.dart';

/// Resumen de un conteo físico antes de guardarlo.
class StockCount {
  /// Cantidad contada por id de ítem.
  final Map<String, double?> quantities;

  /// Ítems con un texto que no es una cantidad.
  final Set<String> invalidIds;

  /// Valor de lo que falta (negativo) y de lo que sobra respecto del sistema.
  final double missingValue;
  final double surplusValue;

  /// Diferencias que no se pudieron valorizar por falta de precio.
  final int unpricedCount;

  bool get hasInvalid => invalidIds.isNotEmpty;

  const StockCount._({
    required this.quantities,
    required this.invalidIds,
    required this.missingValue,
    required this.surplusValue,
    required this.unpricedCount,
  });

  /// Cantidad escrita; null si está vacía o no es válida.
  static double? parse(String? text) {
    final quantity = FormValidators.parseLocalizedDouble(text ?? '');
    return quantity == null || quantity < 0 ? null : quantity;
  }

  /// Valor de contar [counted] de [item]; null si no tiene precio.
  static double? differenceValue(InventoryItem item, double counted) {
    final cost = unitCost(item);
    return cost == null ? null : cost * (counted - item.quantity);
  }

  factory StockCount.of(List<InventoryItem> items, Map<String, String> draft) {
    final quantities = <String, double?>{};
    final invalidIds = <String>{};
    var missing = 0.0;
    var surplus = 0.0;
    var unpriced = 0;
    for (final item in items) {
      final text = draft[item.id]?.trim() ?? '';
      if (text.isEmpty) continue;
      final counted = parse(text);
      if (counted == null) {
        invalidIds.add(item.id);
        continue;
      }
      quantities[item.id] = counted;
      if (counted == item.quantity) continue;
      final value = differenceValue(item, counted);
      if (value == null) {
        unpriced++;
      } else if (value < 0) {
        missing += value;
      } else {
        surplus += value;
      }
    }
    return StockCount._(
      quantities: Map.unmodifiable(quantities),
      invalidIds: Set.unmodifiable(invalidIds),
      missingValue: missing,
      surplusValue: surplus,
      unpricedCount: unpriced,
    );
  }
}
