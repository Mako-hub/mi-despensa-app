import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';

/// Unidades de inventario que trae cada unidad de compra (caja, bulto…).
double purchaseFactor(InventoryItem item) {
  final factor = item.conversionFactorToProductUnit ?? 1;
  return factor > 0 ? factor : 1;
}

/// Unidad en que se pide: "kg", o "× 12 botella" si se compra por bulto.
String purchaseUnit(InventoryItem item) =>
    bulkUnit(purchaseFactor(item), item.inventoryUnit);

String bulkUnit(double factor, String unit) => factor == 1
    ? unit
    : '× ${InventoryItemActions.formatQuantity(factor)} $unit';

/// Precio de una unidad de compra según la última compra (o el promedio).
double? purchaseUnitPrice(InventoryItem item) {
  final cost = item.lastPurchasePrice ?? item.averageCostPrice;
  return cost == null ? null : cost * purchaseFactor(item);
}

/// Costo estimado del pedido; null si el producto no tiene precio.
double? purchaseCost(InventoryItem item) {
  final price = purchaseUnitPrice(item);
  return price == null ? null : price * (item.quantityToBuy ?? 0);
}

/// Pedido a un proveedor. [supplier] es null para lo que no tiene asignado.
class PurchaseGroup {
  final Supplier? supplier;
  final List<InventoryItem> items;

  const PurchaseGroup(this.supplier, this.items);

  double get cost =>
      items.fold(0, (total, item) => total + (purchaseCost(item) ?? 0));

  /// Con algo sin precio, [cost] es un piso y no el total.
  bool get hasUnpriced => items.any((item) =>
      (item.quantityToBuy ?? 0) > 0 && purchaseUnitPrice(item) == null);

  /// Lo que se puede recibir: sin cantidad pedida no hay nada que ingresar.
  List<InventoryItem> get receivable => [
        for (final item in items)
          if ((item.quantityToBuy ?? 0) > 0) item
      ];

  /// Agrupa los pedidos por proveedor, en orden alfabético y con lo que no
  /// tiene proveedor al final.
  static List<PurchaseGroup> bySupplier(
      List<InventoryItem> items, List<Supplier> suppliers) {
    final byId = {for (final supplier in suppliers) supplier.id: supplier};
    final grouped = <Supplier?, List<InventoryItem>>{};
    for (final item in _sorted(items)) {
      (grouped[byId[item.supplierId]] ??= []).add(item);
    }
    return [
      for (final entry in grouped.entries) PurchaseGroup(entry.key, entry.value)
    ]..sort((a, b) {
        final nameA = a.supplier?.name;
        final nameB = b.supplier?.name;
        if (nameA == null) return 1;
        if (nameB == null) return -1;
        return nameA.toLowerCase().compareTo(nameB.toLowerCase());
      });
  }

  /// Todo en un solo grupo, para ver la lista simple.
  static PurchaseGroup all(List<InventoryItem> items) =>
      PurchaseGroup(null, _sorted(items));

  static List<InventoryItem> _sorted(List<InventoryItem> items) =>
      [...items]..sort((a, b) =>
          a.productName.toLowerCase().compareTo(b.productName.toLowerCase()));
}

/// Vencimiento de [item] al recibir una partida que vence el [arriving]. Si
/// todavía queda stock manda el que vence antes, para no olvidarlo.
Timestamp? expiryAfterReceipt(InventoryItem item, DateTime? arriving) {
  final current = item.expiryDate;
  if (arriving == null) return current;
  final next = Timestamp.fromDate(arriving);
  return current != null && item.quantity > 0 && current.compareTo(next) < 0
      ? current
      : next;
}

/// [item] con [added] unidades de inventario más. [unitCost] es lo que costó
/// cada una; sin ese dato conserva los precios que tenía.
InventoryItem itemAfterReceipt(
  InventoryItem item, {
  required double added,
  double? unitCost,
  DateTime? expiry,
}) {
  final quantity = item.quantity + added;
  final priced = unitCost != null && unitCost > 0;
  final previous = item.averageCostPrice ?? item.lastPurchasePrice;
  final average = !priced
      ? item.averageCostPrice
      : previous != null && item.quantity > 0
          ? (item.quantity * previous + added * unitCost) / quantity
          : unitCost;
  return item.copyWith(
    quantity: quantity,
    lastPurchasePrice: priced ? unitCost : item.lastPurchasePrice,
    averageCostPrice: average,
    expiryDate: expiryAfterReceipt(item, expiry),
    isOutOfService86: quantity > 0 ? false : item.isOutOfService86,
    lastUpdated: Timestamp.now(),
  );
}

/// Lo que falta llegar de cada artículo, en su unidad de inventario.
Map<String, double> pendingByItem(List<SupplierOrder> orders) {
  final pending = <String, double>{};
  for (final order in orders) {
    if (!order.isOpen) continue;
    for (final line in order.pendingLines) {
      pending[line.itemId] =
          (pending[line.itemId] ?? 0) + line.remaining * line.factor;
    }
  }
  return pending;
}
