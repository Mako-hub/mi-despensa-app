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

/// Carga [rows] en el inventario, creando las ubicaciones y categorías que
/// falten. Devuelve cuántos productos creó.
Future<int> importCsvItems(
  List<ParsedCsvItem> rows, {
  required String restaurantId,
  required InventoryManagementProvider inventory,
  required ProductCatalogProvider catalog,
  required FirestoreService firestore,
  AppUser? user,
}) async {
  await Future.wait([
    inventory.loadLocationsForRestaurant(restaurantId),
    catalog.loadCategories(restaurantId),
  ]);

  final locMap = {
    for (final l in inventory.locations)
      InventoryQuery.fold(l.name.trim()): l.id
  };
  final catMap = {
    for (final c in catalog.categories) InventoryQuery.fold(c.name.trim()): c.id
  };

  var created = 0;
  for (final row in rows) {
    String? locationId;
    if (row.locationName != null) {
      final key = InventoryQuery.fold(row.locationName!);
      if (locMap.containsKey(key)) {
        locationId = locMap[key];
      } else {
        final newLoc =
            await inventory.addLocation(row.locationName!, restaurantId, null);
        locMap[key] = newLoc.id;
        locationId = newLoc.id;
      }
    }

    String? categoryId;
    if (row.categoryName != null) {
      final key = InventoryQuery.fold(row.categoryName!);
      if (catMap.containsKey(key)) {
        categoryId = catMap[key];
      } else {
        final newCat = await catalog.addCategory(
          row.categoryName!,
          restaurantId,
          null,
          userEmail: user?.email,
          userId: user?.uid,
        );
        catMap[key] = newCat.id;
        categoryId = newCat.id;
      }
    }

    final productId = const Uuid().v4();
    final product = Product(
      id: productId,
      name: row.name,
      categoryId: categoryId,
      unit: row.unit,
      isArchived: false,
    );
    await firestore.createProduct(product, restaurantId);

    final item = InventoryItem(
      id: const Uuid().v4(),
      productId: productId,
      productName: row.name,
      productUnit: row.unit,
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
    await inventory.addInventoryItem(
      item,
      restaurantId,
      userEmail: user?.email,
      userId: user?.uid,
    );
    created++;
  }
  return created;
}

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

    setState(() => _importing = true);
    try {
      final inv =
          Provider.of<InventoryManagementProvider>(context, listen: false);
      final catalog =
          Provider.of<ProductCatalogProvider>(context, listen: false);
      final firestore = Provider.of<FirestoreService>(context, listen: false);
      final user = appConfig.currentUser;

      final created = await importCsvItems(
        _preview,
        restaurantId: resId,
        inventory: inv,
        catalog: catalog,
        firestore: firestore,
        user: user,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(context.trRead('csv_import_success', {'count': created})),
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.trRead('csv_import_error', {'error': e})),
        ),
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.langCode;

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
            ..._preview.take(10).map((p) => Card(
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
                  ),
                )),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52)),
              onPressed: _importing ? null : _importAll,
              icon: _importing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.upload_file_rounded),
              label: Text(
                  context.tr('csv_import_btn', {'count': _preview.length})),
            ),
          ],
        ],
      ),
    );
  }
}
