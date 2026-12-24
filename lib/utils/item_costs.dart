import 'dart:async';

import 'package:mi_despensa_app/models/data_models.dart';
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
) {
  late final StreamController<List<InventoryItem>> controller;
  final subscriptions = <StreamSubscription<Object?>>[];
  List<InventoryItem>? lastItems;
  Map<String, Map<String, dynamic>>? lastCosts;

  void emit() {
    if ((lastItems, lastCosts) case (final items?, final costs?)) {
      controller.add(mergeCosts(items, costs));
    }
  }

  controller = StreamController(
    onListen: () => subscriptions.addAll([
      items.listen((value) {
        lastItems = value;
        emit();
      }, onError: controller.addError),
      costs.listen((value) {
        lastCosts = value;
        emit();
      }, onError: controller.addError),
    ]),
    onCancel: () => Future.wait([
      for (final subscription in subscriptions) subscription.cancel(),
    ]),
  );
  return controller.stream;
}

/// Costo de una merma: el guardado al registrarla ([recorded], por id de
/// movimiento) o, si la cargó alguien que no ve precios, al costo actual.
double wasteLoss(
  ActivityLogEntry log,
  Map<String, double> recorded,
  Map<String, InventoryItem> itemsById,
) {
  final saved =
      recorded[log.id] ?? (log.details['estimatedLoss'] as num?)?.toDouble();
  if (saved != null) return saved;
  final item = itemsById[log.details['itemId']];
  final lost = (log.details['quantity'] as num?)?.toDouble() ?? 0;
  return item == null ? 0 : (unitCost(item) ?? 0) * lost;
}
