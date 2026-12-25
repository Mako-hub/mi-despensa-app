import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/combine_streams.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';

/// Datos de precio de un ítem. Se guardan aparte de su ficha, en `itemCosts`,
/// porque solo los pueden leer el dueño y el gerente.
const itemCostFields = {'averageCostPrice', 'lastPurchasePrice'};

/// Datos de plata de un movimiento. Se guardan aparte, en `logCosts`.
const logCostFields = {'unitCost', 'estimatedLoss', 'purchasePrice'};

typedef CostSplit = ({Map<String, dynamic> open, Map<String, dynamic> costs});

/// Separa de [data] los campos de [costFields].
CostSplit splitCosts(Map<String, dynamic> data, Set<String> costFields) => (
      open: {
        for (final MapEntry(:key, :value) in data.entries)
          if (!costFields.contains(key)) key: value,
      },
      costs: {
        for (final MapEntry(:key, :value) in data.entries)
          if (costFields.contains(key)) key: value,
      },
    );

/// [item] sin precios, para quien no los puede ver.
InventoryItem withoutCosts(InventoryItem item) => InventoryItem.fromMap(
    splitCosts(item.toMap(), itemCostFields).open, item.id);

/// Completa los precios con [costs], por id de ítem. Los que todavía no tienen
/// ficha de precios conservan los que traían.
List<InventoryItem> mergeCosts(
  List<InventoryItem> items,
  Map<String, Map<String, dynamic>> costs,
) =>
    [
      for (final item in items)
        if (costs[item.id] case final cost?)
          InventoryItem.fromMap({
            ...item.toMap(),
            for (final field in itemCostFields) field: cost[field],
          }, item.id)
        else
          item,
    ];

/// Junta los ítems con sus precios y emite de nuevo si cambia cualquiera.
Stream<List<InventoryItem>> watchWithCosts(
  Stream<List<InventoryItem>> items,
  Stream<Map<String, Map<String, dynamic>>> costs,
) =>
    combineLatest(items, costs, mergeCosts);

/// Costo de una salida (merma o retiro): el guardado al registrarla
/// ([recorded], por id de movimiento) o, si la cargó alguien que no ve precios,
/// al costo actual. null si el producto no tiene precio.
double? outgoingCost(
  ActivityLogEntry log,
  Map<String, double> recorded,
  Map<String, InventoryItem> itemsById,
) {
  final saved =
      recorded[log.id] ?? (log.details['estimatedLoss'] as num?)?.toDouble();
  if (saved != null) return saved;
  final cost = switch (itemsById[log.details['itemId']]) {
    final item? => unitCost(item),
    null => null,
  };
  final quantity = (log.details['quantity'] as num?)?.toDouble() ?? 0;
  return cost == null ? null : cost * quantity;
}

double wasteLoss(
  ActivityLogEntry log,
  Map<String, double> recorded,
  Map<String, InventoryItem> itemsById,
) =>
    outgoingCost(log, recorded, itemsById) ?? 0;
