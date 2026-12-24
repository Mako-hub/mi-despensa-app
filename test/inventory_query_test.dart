import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';

final now = DateTime(2026, 12, 23, 22);

InventoryItem stockItem(
  String name, {
  double qty = 10,
  double min = 2,
  double? cost,
  DateTime? expiry,
  String? location,
  String? category,
  String? supplier,
  String? station,
  ItemType type = ItemType.consumable,
  EquipmentStatus? equipment,
  bool is86 = false,
}) =>
    InventoryItem(
      id: name,
      productId: 'p_$name',
      productName: name,
      productUnit: 'kg',
      quantity: qty,
      inventoryUnit: 'kg',
      minimumStockLevel: min,
      averageCostPrice: cost,
      expiryDate: expiry == null ? null : Timestamp.fromDate(expiry),
      locationId: location,
      categoryId: category,
      supplierId: supplier,
      station: station,
      itemType: type,
      equipmentStatus: equipment,
      isOutOfService86: is86,
      onShoppingList: false,
      lastUpdated: Timestamp.fromDate(now),
    );

void main() {
  const names = InventoryNames(
    locations: {'l1': 'Heladera', 'l2': 'Almacén'},
    categories: {'c1': 'Pescados'},
    suppliers: {'s1': 'Mar SA'},
  );

  List<String> run(InventoryQuery query, List<InventoryItem> items) =>
      [for (final item in query.apply(items, names, now)) item.id];

  test('busca sin distinguir mayúsculas ni acentos', () {
    final items = [stockItem('Salmón'), stockItem('Arroz')];
    expect(run(const InventoryQuery(search: ' SALMON '), items), ['Salmón']);
  });

  test('filtra por estado del stock', () {
    final items = [
      stockItem('bajo', qty: 1),
      stockItem('cero', qty: 0),
      stockItem('ochentayseis', is86: true),
      stockItem('normal'),
      stockItem('vencido', expiry: DateTime(2026, 12, 20)),
      stockItem('en7', expiry: DateTime(2026, 12, 30, 23)),
      stockItem('en8', expiry: DateTime(2026, 12, 31)),
    ];
    expect(run(const InventoryQuery(stock: StockFilter.low), items), ['bajo']);
    expect(run(const InventoryQuery(stock: StockFilter.out), items),
        ['cero', 'ochentayseis']);
    expect(run(const InventoryQuery(stock: StockFilter.expiring), items),
        ['en7', 'vencido']);
    expect(run(const InventoryQuery(stock: StockFilter.inStock), items),
        ['bajo', 'en7', 'en8', 'normal', 'vencido']);
  });

  test('combina filtros y los quita conservando el orden', () {
    final items = [
      stockItem('a', location: 'l1', category: 'c1', supplier: 's1'),
      stockItem('b', location: 'l1', station: 'bar'),
      stockItem('c', type: ItemType.equipment),
    ];
    final query = const InventoryQuery()
        .sortedBy(InventorySort.stock)
        .copyWith(locationId: () => 'l1');
    expect(run(query, items), ['a', 'b']);
    expect(run(query.copyWith(supplierId: () => 's1'), items), ['a']);
    expect(run(query.copyWith(categoryId: () => 'c1'), items), ['a']);
    expect(run(query.copyWith(station: () => 'bar'), items), ['b']);
    expect(run(const InventoryQuery(type: ItemType.equipment), items), ['c']);
    expect(query.hasFilters, isTrue);

    final cleared = query.withoutFilters();
    expect(cleared.hasFilters, isFalse);
    expect(cleared.sort, InventorySort.stock);
    expect(query.copyWith(locationId: () => null).locationId, isNull);
  });

  test('ordena en ambos sentidos y deja al final lo que no tiene dato', () {
    final items = [
      stockItem('sin precio'),
      stockItem('caro', cost: 9),
      stockItem('barato', cost: 1),
    ];
    final byValue = const InventoryQuery().sortedBy(InventorySort.value);
    expect(run(byValue, items), ['barato', 'caro', 'sin precio']);
    expect(run(byValue.sortedBy(InventorySort.value), items),
        ['caro', 'barato', 'sin precio']);
  });

  test('ordena por cada columna', () {
    final items = [
      stockItem('x',
          qty: 1,
          min: 9,
          location: 'l1',
          category: 'c1',
          supplier: 's1',
          expiry: DateTime(2027)),
      stockItem('y', qty: 5, min: 1, location: 'l2'),
    ];
    final expected = {
      InventorySort.product: ['x', 'y'],
      InventorySort.stock: ['x', 'y'],
      InventorySort.minimum: ['y', 'x'],
      InventorySort.location: ['y', 'x'],
      InventorySort.category: ['x', 'y'],
      InventorySort.supplier: ['x', 'y'],
      InventorySort.expiry: ['x', 'y'],
    };
    expected.forEach((sort, ids) =>
        expect(run(InventoryQuery(sort: sort), items), ids, reason: '$sort'));
  });

  test('la situación muestra primero lo más urgente', () {
    expect(
        StockStatus.of(
            stockItem('a', qty: 0, equipment: EquipmentStatus.maintenance)),
        StockStatus.maintenance);
    expect(StockStatus.of(stockItem('a', qty: 0, is86: true)),
        StockStatus.outOfStock);
    expect(StockStatus.of(stockItem('a', qty: 1, is86: true)),
        StockStatus.outOfService86);
    expect(StockStatus.of(stockItem('a', qty: 1)), StockStatus.low);
    expect(StockStatus.of(stockItem('a')), StockStatus.ok);
  });
}
