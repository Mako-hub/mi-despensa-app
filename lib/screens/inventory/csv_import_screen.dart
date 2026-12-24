import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class ParsedCsvItem {
  final String name;
  final double quantity;
  final String unit;
  final double minStock;
  final double? cost;
  final String? locationName;
  final String? categoryName;
  final ItemType itemType;
  final String? station;
  final String? subLocation;

  const ParsedCsvItem({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.minStock,
    this.cost,
    this.locationName,
    this.categoryName,
    this.itemType = ItemType.consumable,
    this.station,
    this.subLocation,
  });
}

class CsvInventoryParser {
  static const String sampleTemplate =
      'Nombre,Stock,Unidad,Minimo,Costo,Ubicacion,Categoria,Tipo,Estacion,Sububicacion\n'
      'Harina 0000,25,kg,10,1200,Depósito seco,Secos,consumable,Pastelería,Rack A Estante 2\n'
      'Olla Acero 20L,4,u,2,45000,Cocina,Batería,utensil,Cocina caliente,Bajo mesada 1\n'
      'Desengrasante Industrial,3,L,2,3800,Depósito seco,Químicos,cleaning,Limpieza / Bacha,Estante químico';

  static List<ParsedCsvItem> parse(String rawCsv) {
    final trimmed = rawCsv.trim();
    if (trimmed.isEmpty) return [];

    final rows = const CsvToListConverter(eol: '\n').convert(
      trimmed.replaceAll('\r\n', '\n').replaceAll('\r', '\n'),
    );
    if (rows.isEmpty) return [];

    final startIndex = rows.first.isNotEmpty &&
            rows.first.first.toString().toLowerCase().contains('nombre')
        ? 1
        : 0;

    final result = <ParsedCsvItem>[];
    for (var i = startIndex; i < rows.length; i++) {
      final row = rows[i];
      if (row.isEmpty) continue;
      final name = row[0].toString().trim();
      if (name.isEmpty) continue;

      final qty = row.length > 1
          ? (FormValidators.parseLocalizedDouble(row[1].toString()) ?? 0.0)
          : 0.0;
      final unit = row.length > 2 && row[2].toString().trim().isNotEmpty
          ? row[2].toString().trim()
          : 'Unidades';
      final minStock = row.length > 3
          ? (FormValidators.parseLocalizedDouble(row[3].toString()) ?? 0.0)
          : 0.0;
      final cost = row.length > 4
          ? FormValidators.parseLocalizedDouble(row[4].toString())
          : null;
      final loc = row.length > 5 && row[5].toString().trim().isNotEmpty
          ? row[5].toString().trim()
          : null;
      final cat = row.length > 6 && row[6].toString().trim().isNotEmpty
          ? row[6].toString().trim()
          : null;
      final type = row.length > 7
          ? InventoryItem.parseItemType(row[7].toString().trim())
          : ItemType.consumable;
      final station = row.length > 8 && row[8].toString().trim().isNotEmpty
          ? row[8].toString().trim()
          : null;
      final subLoc = row.length > 9 && row[9].toString().trim().isNotEmpty
          ? row[9].toString().trim()
          : null;

      result.add(ParsedCsvItem(
        name: name,
        quantity: qty,
        unit: unit,
        minStock: minStock,
        cost: cost,
        locationName: loc,
        categoryName: cat,
        itemType: type,
        station: station,
        subLocation: subLoc,
      ));
    }
    return result;
  }
}

/// Posiciones de [rows] que ya están en el inventario: mismo nombre, ubicación
/// y estante, sin importar mayúsculas ni acentos. Cada artículo cubre un solo
/// renglón, así también se puede retomar un archivo con renglones iguales.
Set<int> csvRowsInInventory(
  List<ParsedCsvItem> rows, {
  required Iterable<InventoryItem> items,
  required Iterable<InventoryLocation> locations,
}) {
  (String, String, String) key(String name, String? location, String? shelf) =>
      (
        InventoryQuery.fold(name.trim()),
        InventoryQuery.fold((location ?? '').trim()),
        InventoryQuery.fold((shelf ?? '').trim()),
      );

  final locationNames = {for (final l in locations) l.id: l.name};
  final available = <(String, String, String), int>{};
  for (final item in items) {
    final location = locationNames[item.locationId];
    available.update(
      key(item.productName, location, item.subLocation),
      (left) => left + 1,
      ifAbsent: () => 1,
    );
  }

  final found = <int>{};
  for (final (index, row) in rows.indexed) {
    final rowKey = key(row.name, row.locationName, row.subLocation);
    final left = available[rowKey] ?? 0;
    if (left == 0) continue;
    available[rowKey] = left - 1;
    found.add(index);
  }
  return found;
}

/// Ya se está importando en ese local.
class CsvImportBusy implements Exception {
  const CsvImportBusy();
}

/// Locales con una importación en curso: dos a la vez duplicarían productos.
final _runningImports = <String>{};

/// Cómo terminó una importación; con [error] si se cortó antes del final.
class CsvImportResult {
  final int total;

  /// Los que ya estaban: no se tocaron.
  final int existing;
  final int created;
  final Object? error;

  const CsvImportResult({
    required this.total,
    this.existing = 0,
    this.created = 0,
    this.error,
  });

  String message(String lang) {
    String text(String key, Map<String, Object?> params) =>
        AppStrings.translate(lang, key, params);
    final done = existing + created;
    if (error is CsvImportBusy) return text('csv_import_busy', const {});
    if (error != null) {
      return done == 0
          ? text('csv_import_error', {'error': error})
          : text('csv_import_partial',
              {'done': done, 'total': total, 'error': error});
    }
    return [
      if (created > 0 || existing == 0)
        text('csv_import_success', {'count': created}),
      if (existing > 0) text('csv_import_existing', {'count': existing}),
    ].join(' ');
  }
}

/// Carga en el inventario los [rows] que todavía no estén, creando las
/// ubicaciones y categorías que falten. Si se corta, repetirla sigue con el
/// resto.
Future<CsvImportResult> importCsvItems(
  List<ParsedCsvItem> rows, {
  required String restaurantId,
  required InventoryManagementProvider inventory,
  required ProductCatalogProvider catalog,
  required FirestoreService firestore,
  AppUser? user,
}) async {
  if (!_runningImports.add(restaurantId)) {
    return CsvImportResult(total: rows.length, error: const CsvImportBusy());
  }
  var existing = 0;
  var created = 0;
  try {
    // Del servidor: con una lista atrasada se volverían a cargar.
    final items = await firestore.getInventoryItemsByRestaurant(
      restaurantId,
      fromServer: true,
      withCosts: false,
    );
    final locations =
        await firestore.getLocations(restaurantId, fromServer: true);
    final categories =
        await firestore.getAllCategories(restaurantId, fromServer: true);
    final present =
        csvRowsInInventory(rows, items: items, locations: locations);
    existing = present.length;

    final locationIds = {
      for (final l in locations) InventoryQuery.fold(l.name.trim()): l.id,
    };
    final categoryIds = {
      for (final c in categories) InventoryQuery.fold(c.name.trim()): c.id,
    };

    // Los que ya creó algún local de la empresa se usan, no se repiten.
    final products = {
      for (final product in await firestore.getAllProducts(restaurantId))
        InventoryQuery.fold(product.name.trim()): product,
    };

    for (final (index, row) in rows.indexed) {
      if (present.contains(index)) continue;

      String? locationId;
      if (row.locationName case final name?) {
        locationId = locationIds[InventoryQuery.fold(name)] ??=
            (await inventory.addLocation(name, restaurantId, null)).id;
      }

      String? categoryId;
      if (row.categoryName case final name?) {
        categoryId = categoryIds[InventoryQuery.fold(name)] ??=
            (await catalog.addCategory(
          name,
          restaurantId,
          null,
          userEmail: user?.email,
          userId: user?.uid,
        ))
                .id;
      }

      final productKey = InventoryQuery.fold(row.name.trim());
      final shared = products[productKey];
      final product = shared ??
          Product(
            id: const Uuid().v4(),
            name: row.name,
            categoryId: categoryId,
            categoryName: row.categoryName,
            unit: row.unit,
            isArchived: false,
          );
      await inventory.addInventoryItem(
        _itemFromCsv(row, product, locationId, categoryId),
        restaurantId,
        product: shared == null ? product : null,
        userEmail: user?.email,
        userId: user?.uid,
      );
      products[productKey] = product;
      created++;
    }
    return CsvImportResult(
      total: rows.length,
      existing: existing,
      created: created,
    );
  } catch (e) {
    return CsvImportResult(
      total: rows.length,
      existing: existing,
      created: created,
      error: e,
    );
  } finally {
    _runningImports.remove(restaurantId);
  }
}

InventoryItem _itemFromCsv(
  ParsedCsvItem row,
  Product product,
  String? locationId,
  String? categoryId,
) =>
    InventoryItem(
      id: const Uuid().v4(),
      productId: product.id,
      productName: product.name,
      productUnit: product.unit,
      quantity: row.quantity,
      inventoryUnit: row.unit,
      minimumStockLevel: row.minStock,
      averageCostPrice: row.cost,
      locationId: locationId,
      subLocation: row.subLocation,
      station: row.station,
      categoryId: categoryId,
      itemType: row.itemType,
      equipmentStatus:
          row.itemType == ItemType.equipment || row.itemType == ItemType.utensil
              ? EquipmentStatus.available
              : null,
      onShoppingList: false,
      lastUpdated: Timestamp.now(),
    );

class CsvImportScreen extends StatefulWidget {
  const CsvImportScreen({super.key});

  @override
  State<CsvImportScreen> createState() => _CsvImportScreenState();
}

class _CsvImportScreenState extends State<CsvImportScreen> {
  final _csvController = TextEditingController();
  List<ParsedCsvItem> _preview = [];
  bool _importing = false;

  @override
  void dispose() {
    _csvController.dispose();
    super.dispose();
  }

  void _updatePreview() {
    setState(() {
      _preview = CsvInventoryParser.parse(_csvController.text);
    });
  }

  Future<void> _importAll() async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final resId = appConfig.selectedRestaurant?.id;
    if (resId == null || _preview.isEmpty) return;

    final lang = context.langCodeRead;
    setState(() => _importing = true);
    final result = await importCsvItems(
      _preview,
      restaurantId: resId,
      inventory: context.read<InventoryManagementProvider>(),
      catalog: context.read<ProductCatalogProvider>(),
      firestore: context.read<FirestoreService>(),
      user: appConfig.currentUser,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(result.message(lang))));
    if (result.error == null) {
      Navigator.pop(context);
    } else {
      setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.langCode;
    final inventory = context.watch<InventoryManagementProvider>();
    final present = csvRowsInInventory(
      _preview,
      items: inventory.inventoryItems,
      locations: inventory.locations,
    );
    final pending = _preview.length - present.length;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('csv_import_title'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          SectionHeader(
            title: context.tr('csv_bulk_title'),
            subtitle: context.tr('csv_bulk_subtitle'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.description_outlined, size: 18),
            label: Text(context.tr('load_sample_template')),
            onPressed: () {
              _csvController.text = CsvInventoryParser.sampleTemplate;
              _updatePreview();
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _csvController,
            maxLines: 7,
            style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
            decoration: const InputDecoration(
              labelText:
                  'Nombre,Stock,Unidad,Minimo,Costo,Ubicacion,Categoria,Tipo,Estacion,Sububicacion',
              alignLabelWithHint: true,
            ),
            onChanged: (_) => _updatePreview(),
          ),
          const SizedBox(height: 14),
          if (_preview.isNotEmpty) ...[
            SectionHeader(
              title:
                  context.tr('csv_preview_title', {'count': _preview.length}),
              subtitle: context.tr('csv_preview_subtitle'),
            ),
            for (final (index, p) in _preview.take(10).indexed)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  title: Text(p.name,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '${context.tr('csv_item_summary', {
                          'qty': p.quantity,
                          'unit': p.unit,
                          'min': p.minStock,
                        })}'
                    '${p.locationName != null ? ' · ${p.locationName}' : ''}'
                    '${p.station != null ? ' · ${HospitalityPresets.stationLabel(p.station!, lang)}' : ''}',
                  ),
                  trailing: present.contains(index)
                      ? Text(context.tr('csv_row_existing'))
                      : null,
                ),
              ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52)),
              onPressed: _importing || pending == 0 ? null : _importAll,
              icon: _importing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.upload_file_rounded),
              label: Text(context.tr('csv_import_btn', {'count': pending})),
            ),
          ],
        ],
      ),
    );
  }
}
