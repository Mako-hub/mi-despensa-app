import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/item_costs.dart';

/// Cómo está un local: su stock y sus mermas del período.
class VenueSummary {
  final Restaurant venue;
  final List<InventoryItem> items;
  final double wasteCost;
  final int incoming;
  final DateTime now;

  const VenueSummary({
    required this.venue,
    required this.items,
    required this.wasteCost,
    required this.incoming,
    required this.now,
  });

  double get value =>
      items.fold(0, (total, item) => total + (stockValue(item) ?? 0));

  int count(StockFilter filter) =>
      InventoryQuery(stock: filter).count(items, now);
}

/// Un producto en toda la empresa, contado en una misma unidad.
class CompanyProduct {
  final String id;
  final String productId;
  final String name;
  final String unit;

  /// Cantidad en cada local que lo tiene, por id.
  final Map<String, double> quantities;

  const CompanyProduct({
    required this.id,
    required this.productId,
    required this.name,
    required this.unit,
    required this.quantities,
  });

  double get total =>
      quantities.values.fold(0, (total, quantity) => total + quantity);
}

/// Todos los locales de una empresa juntos, para su ADMIN.
class CompanySummary {
  static const wasteDays = 30;

  final List<VenueSummary> venues;

  /// Envíos en camino o con faltantes, del más nuevo al más viejo.
  final List<StockTransfer> transfers;

  const CompanySummary({required this.venues, required this.transfers});

  static Future<CompanySummary> load(
    FirestoreService firestore,
    List<Restaurant> venues,
    DateTime now,
  ) async {
    final since = now.subtract(const Duration(days: wasteDays));
    final loaded = await Future.wait([
      for (final venue in venues) _loadVenue(firestore, venue, since, now),
    ]);
    // Cada envío figura en sus dos locales.
    final transfers = {
      for (final (_, own) in loaded)
        for (final transfer in own) transfer.id: transfer,
    };
    return CompanySummary(
      venues: [for (final (summary, _) in loaded) summary],
      transfers: [
        for (final transfer in transfers.values)
          if (transfer.isPending || transfer.missing > 0) transfer,
      ]..sort((a, b) => b.sentAt.compareTo(a.sentAt)),
    );
  }

  static Future<(VenueSummary, List<StockTransfer>)> _loadVenue(
    FirestoreService firestore,
    Restaurant venue,
    DateTime since,
    DateTime now,
  ) async {
    final (items, logs, losses, transfers) = await (
      firestore.getInventoryItemsByRestaurant(venue.id),
      firestore.getActivityLogs(
          restaurantId: venue.id, startDate: since, endDate: now),
      firestore.getRecordedLosses(venue.id, since, now),
      firestore.watchTransfers(venue.id).first,
    ).wait;
    final itemsById = {for (final item in items) item.id: item};
    final summary = VenueSummary(
      venue: venue,
      items: items,
      now: now,
      wasteCost: logs
          .where((log) => log.eventType == 'WASTE_OR_BREAKAGE')
          .fold(0, (total, log) => total + wasteLoss(log, losses, itemsById)),
      incoming: transfers
          .where((t) => t.isPending && t.isIncomingFor(venue.id))
          .length,
    );
    return (summary, transfers);
  }

  int count(StockFilter filter) =>
      venues.fold(0, (total, venue) => total + venue.count(filter));

  /// Suma por moneda: importes de monedas distintas no se mezclan.
  Map<String?, double> totals(double Function(VenueSummary venue) amount) {
    final totals = <String?, double>{};
    for (final summary in venues) {
      totals.update(summary.venue.currency, (total) => total + amount(summary),
          ifAbsent: () => amount(summary));
    }
    return totals;
  }

  List<CompanyProduct> products([String search = '']) => companyProducts({
        for (final summary in venues) summary.venue.id: summary.items,
      }, search: search);
}

/// Los productos de [stock], los artículos de cada local por id, cuyo nombre o
/// código contiene [search]. Por nombre.
List<CompanyProduct> companyProducts(
  Map<String, List<InventoryItem>> stock, {
  String search = '',
}) {
  final query = InventoryQuery(search: search);
  final now = DateTime.now();
  final found = <String, CompanyProduct>{};
  for (final MapEntry(key: venueId, value: items) in stock.entries) {
    for (final item in query.apply(items, const InventoryNames(), now)) {
      final key = '${item.productId}/${item.inventoryUnit}';
      final quantities = found[key]?.quantities ?? const {};
      found[key] = CompanyProduct(
        id: key,
        productId: item.productId,
        name: item.productName,
        unit: item.inventoryUnit,
        quantities: {
          ...quantities,
          venueId: (quantities[venueId] ?? 0) + item.quantity,
        },
      );
    }
  }
  return found.values.toList()
    ..sort((a, b) =>
        InventoryQuery.fold(a.name).compareTo(InventoryQuery.fold(b.name)));
}
