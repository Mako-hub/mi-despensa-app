import 'package:flutter/material.dart' show DateTimeRange;
import 'package:mi_despensa_app/models/area.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/item_costs.dart';

/// Lo que un área retiró de un producto en un período.
class AreaUsage {
  final String areaId;
  final String area;
  final String product;
  final String unit;
  final double quantity;

  /// Cuántas veces se retiró.
  final int times;

  /// null = sin precio, o quien mira no puede verlo.
  final double? value;

  const AreaUsage({
    required this.areaId,
    required this.area,
    required this.product,
    required this.unit,
    required this.quantity,
    required this.times,
    this.value,
  });

  String get id => '$areaId|$product|$unit';

  AreaUsage _plus(AreaUsage other) => AreaUsage(
        areaId: areaId,
        area: area,
        product: product,
        unit: unit,
        quantity: quantity + other.quantity,
        times: times + other.times,
        value: value == null && other.value == null
            ? null
            : (value ?? 0) + (other.value ?? 0),
      );
}

/// Total de un área.
typedef AreaTotal = ({String id, String name, double value, int times});

/// Suma los retiros de [logs] por área y producto. Un área renombrada se
/// muestra con su nombre actual, y una eliminada con el que tenía.
List<AreaUsage> areaUsage(
  List<ActivityLogEntry> logs, {
  required List<Area> areas,
  required bool withCosts,
  Map<String, double> recorded = const {},
  Map<String, InventoryItem> itemsById = const {},
}) {
  final names = {for (final area in areas) area.id: area.name};
  final rows = <String, AreaUsage>{};
  for (final log in logs) {
    if (log.eventType != 'AREA_WITHDRAWAL') continue;
    final details = log.details;
    final areaId = '${details['areaId'] ?? ''}';
    final row = AreaUsage(
      areaId: areaId,
      area: names[areaId] ?? '${details['area'] ?? '-'}',
      product: '${details['productName'] ?? '-'}',
      unit: '${details['unit'] ?? ''}',
      quantity: (details['quantity'] as num?)?.toDouble() ?? 0,
      times: 1,
      value: withCosts ? outgoingCost(log, recorded, itemsById) : null,
    );
    rows.update(row.id, (total) => total._plus(row), ifAbsent: () => row);
  }
  return [...rows.values]..sort((a, b) {
      final byArea =
          InventoryQuery.fold(a.area).compareTo(InventoryQuery.fold(b.area));
      if (byArea != 0) return byArea;
      final byValue = (b.value ?? 0).compareTo(a.value ?? 0);
      return byValue != 0
          ? byValue
          : InventoryQuery.fold(a.product)
              .compareTo(InventoryQuery.fold(b.product));
    });
}

/// Totales por área, de la que más usó a la que menos.
List<AreaTotal> areaTotals(List<AreaUsage> rows) {
  final totals = <String, AreaTotal>{};
  for (final row in rows) {
    final before = totals[row.areaId];
    totals[row.areaId] = (
      id: row.areaId,
      name: row.area,
      value: (before?.value ?? 0) + (row.value ?? 0),
      times: (before?.times ?? 0) + row.times,
    );
  }
  return [...totals.values]..sort((a, b) {
      final byValue = b.value.compareTo(a.value);
      return byValue != 0 ? byValue : b.times.compareTo(a.times);
    });
}

/// Trae y suma los retiros de [range]. Los costos solo se piden si se pueden
/// ver: al resto el servidor se los niega.
Future<List<AreaUsage>> loadAreaUsage(
  FirestoreService firestore, {
  required String restaurantId,
  required DateTimeRange range,
  required List<Area> areas,
  required List<InventoryItem> items,
  required bool withCosts,
}) async {
  final (logs, recorded) = await (
    firestore.getActivityLogs(
      restaurantId: restaurantId,
      startDate: range.start,
      endDate: range.end,
    ),
    withCosts
        ? firestore.getRecordedLosses(restaurantId, range.start, range.end)
        : Future.value(const <String, double>{}),
  ).wait;
  return areaUsage(
    logs,
    areas: areas,
    withCosts: withCosts,
    recorded: recorded,
    itemsById: {for (final item in items) item.id: item},
  );
}
