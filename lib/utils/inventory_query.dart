import 'package:mi_despensa_app/models/data_models.dart';

/// Situación de un ítem, de la más urgente a la normal.
enum StockStatus {
  maintenance,
  outOfStock,
  outOfService86,
  low,
  ok;

  static StockStatus of(InventoryItem item) {
    if (item.equipmentStatus == EquipmentStatus.maintenance) {
      return StockStatus.maintenance;
    }
    if (item.quantity <= 0) return StockStatus.outOfStock;
    if (item.isOutOfService86) return StockStatus.outOfService86;
    if (item.quantity < item.minimumStockLevel) return StockStatus.low;
    return StockStatus.ok;
  }
}

enum StockFilter { all, inStock, low, out, expiring }

enum InventorySort {
  product,
  status,
  stock,
  minimum,
  location,
  category,
  supplier,
  expiry,
  value,
}

/// Cantidad sin ceros de más y con hasta dos decimales: con uno, un cuarto de
/// botella se leería 0.3.
String formatQuantity(num quantity) {
  if (quantity.truncateToDouble() == quantity) {
    return quantity.toInt().toString();
  }
  return quantity.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Costo de una unidad de inventario; null si no hay precio cargado.
double? unitCost(InventoryItem item) =>
    item.averageCostPrice ?? item.lastPurchasePrice;

/// Valor del stock al costo promedio (o última compra); null si no hay precio.
double? stockValue(InventoryItem item) {
  final cost = unitCost(item);
  return cost == null ? null : cost * item.quantity;
}

/// Días enteros hasta el vencimiento; negativo si ya venció.
int? daysToExpiry(InventoryItem item, DateTime now) {
  final expiry = item.expiryDate?.toDate();
  if (expiry == null) return null;
  // En UTC para que el cambio de hora no recorte un día.
  return DateTime.utc(expiry.year, expiry.month, expiry.day)
      .difference(DateTime.utc(now.year, now.month, now.day))
      .inDays;
}

/// Nombres para mostrar y ordenar, por id.
class InventoryNames {
  final Map<String, String> locations;
  final Map<String, String> categories;
  final Map<String, String> suppliers;

  const InventoryNames({
    this.locations = const {},
    this.categories = const {},
    this.suppliers = const {},
  });

  /// Ubicación y estante, ej. "Heladera 1 · Estante 2".
  String? location(InventoryItem item) {
    final parts = [
      locations[item.locationId] ?? '',
      item.subLocation ?? '',
    ].where((part) => part.isNotEmpty);
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String? category(InventoryItem item) => categories[item.categoryId];
  String? supplier(InventoryItem item) => suppliers[item.supplierId];
}

/// Búsqueda, filtros y orden de la tabla de inventario.
class InventoryQuery {
  static const expiringDays = 7;

  final String search;
  final StockFilter stock;
  final ItemType? type;
  final String? locationId;
  final String? categoryId;
  final String? supplierId;
  final String? station;
  final InventorySort sort;
  final bool ascending;

  const InventoryQuery({
    this.search = '',
    this.stock = StockFilter.all,
    this.type,
    this.locationId,
    this.categoryId,
    this.supplierId,
    this.station,
    this.sort = InventorySort.product,
    this.ascending = true,
  });

  bool get hasFilters =>
      search.trim().isNotEmpty ||
      stock != StockFilter.all ||
      type != null ||
      locationId != null ||
      categoryId != null ||
      supplierId != null ||
      station != null;

  /// Los filtros usan funciones para poder volver a null ("todos").
  InventoryQuery copyWith({
    String? search,
    StockFilter? stock,
    ItemType? Function()? type,
    String? Function()? locationId,
    String? Function()? categoryId,
    String? Function()? supplierId,
    String? Function()? station,
  }) =>
      InventoryQuery(
        search: search ?? this.search,
        stock: stock ?? this.stock,
        type: type == null ? this.type : type(),
        locationId: locationId == null ? this.locationId : locationId(),
        categoryId: categoryId == null ? this.categoryId : categoryId(),
        supplierId: supplierId == null ? this.supplierId : supplierId(),
        station: station == null ? this.station : station(),
        sort: sort,
        ascending: ascending,
      );

  /// Ordena por [column]; si ya era la activa, invierte el sentido.
  InventoryQuery sortedBy(InventorySort column) => InventoryQuery(
        search: search,
        stock: stock,
        type: type,
        locationId: locationId,
        categoryId: categoryId,
        supplierId: supplierId,
        station: station,
        sort: column,
        ascending: column != sort || !ascending,
      );

  InventoryQuery withoutFilters() =>
      InventoryQuery(sort: sort, ascending: ascending);

  List<InventoryItem> apply(
    List<InventoryItem> items,
    InventoryNames names,
    DateTime now,
  ) =>
      items.where((item) => _matches(item, now)).toList()
        ..sort((a, b) => _compare(a, b, names));

  /// Cuántos ítems pasan los filtros.
  int count(List<InventoryItem> items, DateTime now) =>
      items.where((item) => _matches(item, now)).length;

  bool _matches(InventoryItem item, DateTime now) {
    if (type != null && item.itemType != type) return false;
    if (locationId != null && item.locationId != locationId) return false;
    if (categoryId != null && item.categoryId != categoryId) return false;
    if (supplierId != null && item.supplierId != supplierId) return false;
    if (station != null && item.station != station) return false;
    return _matchesStock(item, now) && _matchesSearch(item);
  }

  bool _matchesStock(InventoryItem item, DateTime now) => switch (stock) {
        StockFilter.all => true,
        // Lo contrario de agotado: entre los dos suman el total.
        StockFilter.inStock => item.quantity > 0 && !item.isOutOfService86,
        StockFilter.low =>
          item.quantity > 0 && item.quantity < item.minimumStockLevel,
        StockFilter.out => item.quantity <= 0 || item.isOutOfService86,
        StockFilter.expiring =>
          (daysToExpiry(item, now) ?? expiringDays + 1) <= expiringDays,
      };

  bool _matchesSearch(InventoryItem item) {
    final text = fold(search.trim());
    if (text.isEmpty) return true;
    return [
      item.productName,
      item.productBarcode,
      item.subLocation,
      item.station,
    ].any((field) => field != null && fold(field).contains(text));
  }

  int _compare(InventoryItem a, InventoryItem b, InventoryNames names) {
    final keyA = _sortKey(a, names);
    final keyB = _sortKey(b, names);
    // Lo que no tiene dato va al final en los dos sentidos.
    if (keyA == null || keyB == null) {
      if (keyA != null) return -1;
      if (keyB != null) return 1;
      return _compareNames(a, b);
    }
    final result = keyA.compareTo(keyB);
    if (result == 0) return _compareNames(a, b);
    return ascending ? result : -result;
  }

  int _compareNames(InventoryItem a, InventoryItem b) {
    final result = fold(a.productName).compareTo(fold(b.productName));
    return result != 0 ? result : a.id.compareTo(b.id);
  }

  Comparable<Object>? _sortKey(InventoryItem item, InventoryNames names) {
    final Object? key = switch (sort) {
      InventorySort.product => fold(item.productName),
      InventorySort.status => StockStatus.of(item).index,
      InventorySort.stock => item.quantity,
      InventorySort.minimum => item.minimumStockLevel,
      InventorySort.location => _foldOrNull(names.location(item)),
      InventorySort.category => _foldOrNull(names.category(item)),
      InventorySort.supplier => _foldOrNull(names.supplier(item)),
      InventorySort.expiry => item.expiryDate?.millisecondsSinceEpoch,
      InventorySort.value => stockValue(item),
    };
    return key as Comparable<Object>?;
  }

  static String? _foldOrNull(String? text) => text == null ? null : fold(text);

  static const _accents = {
    'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', //
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o',
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
    'ñ': 'n', 'ç': 'c',
  };

  /// Sin mayúsculas ni acentos: "salmon" encuentra "Salmón".
  static String fold(String text) =>
      text.toLowerCase().split('').map((char) => _accents[char] ?? char).join();
}
