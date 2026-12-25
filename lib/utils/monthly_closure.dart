import 'package:mi_despensa_app/models/area.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/monthly_closure.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/area_usage.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/item_costs.dart';
import 'package:mi_despensa_app/utils/movement.dart';

/// Lo que se va sumando de un producto mientras se leen los movimientos.
class _Tally {
  String product = '';
  String unit = '';
  double stock = 0;
  double purchases = 0;
  double transfers = 0;
  double withdrawals = 0;
  double waste = 0;
  double adjustments = 0;

  ClosureLine toLine(String productId) => ClosureLine(
        productId: productId,
        product: product,
        unit: unit,
        opening: _round(
            stock - purchases - transfers + withdrawals + waste - adjustments),
        purchases: _round(purchases),
        transfers: _round(transfers),
        withdrawals: _round(withdrawals),
        waste: _round(waste),
        adjustments: _round(adjustments),
        closing: _round(stock),
      );
}

/// Saca los restos de sumar decimales, ej. 0.30000000000000004.
double _round(double value) {
  const precision = 1000;
  final rounded = (value * precision).round() / precision;
  return rounded == 0 ? 0 : rounded;
}

double _stockChange(ActivityLogEntry log) {
  if (log.eventType == 'ITEM_DELETED') {
    return -((log.details['lastQuantity'] as num?)?.toDouble() ?? 0);
  }
  final movement = Movement(
      date: null,
      type: log.eventType,
      product: '',
      user: '',
      details: log.details);
  return movement.stockChange?.toDouble() ?? 0;
}

DateTime monthAfter(DateTime month) => DateTime(month.year, month.month + 1);

/// Arma las cuentas de [month]. [logs] tiene que traer todo desde el primer día
/// del mes hasta ahora: al stock de hoy se le descuenta lo que pasó después.
MonthlyClosure buildMonthlyClosure({
  required DateTime month,
  required List<ActivityLogEntry> logs,
  required List<InventoryItem> items,
  required List<Area> areas,
  required bool withCosts,
  Map<String, double> recorded = const {},
}) {
  final next = monthAfter(month);
  final tallies = <String, _Tally>{};
  for (final item in items) {
    tallies.putIfAbsent(item.productId, _Tally.new)
      ..product = item.productName
      ..unit = item.inventoryUnit
      ..stock += item.quantity;
  }

  final inMonth = <ActivityLogEntry>[];
  for (final log in logs) {
    final date = log.timestamp.toDate();
    if (date.isBefore(month)) continue;
    final isLater = !date.isBefore(next);
    if (!isLater) inMonth.add(log);

    final change = _stockChange(log);
    if (change == 0) continue;
    final details = log.details;
    final name = '${details['productName'] ?? ''}';
    final tally =
        tallies.putIfAbsent('${details['productId'] ?? name}', _Tally.new);
    if (tally.product.isEmpty) tally.product = name;
    if (tally.unit.isEmpty) tally.unit = '${details['unit'] ?? ''}';

    if (isLater) {
      tally.stock -= change;
      continue;
    }
    switch (log.eventType) {
      case 'AREA_WITHDRAWAL':
        tally.withdrawals -= change;
      case 'WASTE_OR_BREAKAGE':
        tally.waste -= change;
      case 'TRANSFER_SENT' || 'TRANSFER_RECEIVED' || 'TRANSFER_CANCELLED':
        tally.transfers += change;
      case 'STOCK_CHANGE' when details['source'] == 'PURCHASE_RECEIPT':
        tally.purchases += change;
      default:
        tally.adjustments += change;
    }
  }

  final lines = [
    for (final MapEntry(:key, :value) in tallies.entries) value.toLine(key),
  ].where(_hasNumbers).toList()
    ..sort((a, b) => InventoryQuery.fold(a.product)
        .compareTo(InventoryQuery.fold(b.product)));

  final itemsById = {for (final item in items) item.id: item};
  final totals = areaTotals(areaUsage(
    inMonth,
    areas: areas,
    withCosts: withCosts,
    recorded: recorded,
    itemsById: itemsById,
  ));
  return MonthlyClosure(
    month: month,
    lines: lines,
    areas: [
      for (final area in totals)
        (id: area.id, name: area.name, times: area.times),
    ],
    costs: withCosts ? _costs(inMonth, totals, recorded, itemsById) : null,
  );
}

bool _hasNumbers(ClosureLine line) => [
      line.opening,
      line.purchases,
      line.transfers,
      line.withdrawals,
      line.waste,
      line.adjustments,
      line.closing,
    ].any((value) => value != 0);

ClosureCosts _costs(
  List<ActivityLogEntry> logs,
  List<AreaTotal> totals,
  Map<String, double> recorded,
  Map<String, InventoryItem> itemsById,
) {
  var waste = 0.0;
  final unpriced = <Object?>{};
  for (final log in logs) {
    final isWaste = log.eventType == 'WASTE_OR_BREAKAGE';
    if (!isWaste && log.eventType != 'AREA_WITHDRAWAL') continue;
    final cost = outgoingCost(log, recorded, itemsById);
    if (cost == null) {
      unpriced.add(log.details['productId'] ?? log.details['productName']);
    } else if (isWaste) {
      waste += cost;
    }
  }
  return ClosureCosts(
    areas: {for (final area in totals) area.id: area.value},
    waste: waste,
    unpriced: unpriced.length,
  );
}

/// Las cuentas de [month] hechas ahora, esté cerrado o no. [items] se lee
/// después de traer los movimientos, para que el stock ya los incluya.
Future<MonthlyClosure> calculateMonthlyClosure(
  FirestoreService firestore, {
  required String restaurantId,
  required DateTime month,
  required List<InventoryItem> Function() items,
  required List<Area> Function() areas,
  required bool withCosts,
}) async {
  final (logs, recorded) = await (
    // Sin fecha final: un reloj adelantado no deja movimientos afuera.
    firestore.getActivityLogs(restaurantId: restaurantId, startDate: month),
    withCosts
        ? firestore.getRecordedLosses(restaurantId, month, monthAfter(month))
        : Future.value(const <String, double>{}),
  ).wait;
  return buildMonthlyClosure(
    month: month,
    logs: logs,
    items: items(),
    areas: areas(),
    withCosts: withCosts,
    recorded: recorded,
  );
}
