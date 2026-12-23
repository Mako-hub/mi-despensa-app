import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/inventory/add_edit_product_screen.dart';
import 'package:mi_despensa_app/screens/inventory/shopping_list_screen.dart';
import 'package:mi_despensa_app/screens/operations/operations_hub_screen.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/demo_seed_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/widgets/inventory_item_card.dart';
import 'package:mi_despensa_app/widgets/simple_scanner_screen.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';

enum _StockStatusFilter { all, lowStock, outOfStock, expiringSoon }

class InventoryListScreen extends StatefulWidget {
  const InventoryListScreen({super.key});

  @override
  State<InventoryListScreen> createState() => _InventoryListScreenState();
}

class _InventoryListScreenState extends State<InventoryListScreen> {
  final _searchController = TextEditingController();
  String _filter = '';
  _StockStatusFilter _statusFilter = _StockStatusFilter.all;
  ItemType? _selectedItemType;
  String? _selectedLocationId;
  String? _selectedCategoryId;
  bool _onlyMyStation = false;
  bool _isSeedingDemo = false;
  String? _loadedRestaurantId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final inventoryProvider =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final catalogProvider =
        Provider.of<ProductCatalogProvider>(context, listen: false);

    final restaurantId = appConfig.selectedRestaurant?.id;
    if (restaurantId != null) {
      _loadedRestaurantId = restaurantId;
      inventoryProvider.startWatchingInventory(restaurantId);
      await Future.wait([
        inventoryProvider.loadLocationsForRestaurant(restaurantId),
        inventoryProvider.loadSuppliers(restaurantId),
        catalogProvider.loadCategories(restaurantId),
      ]);
    }
  }

  Future<void> _refreshData() async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final inventoryProvider =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final catalogProvider =
        Provider.of<ProductCatalogProvider>(context, listen: false);
    final restaurantId = appConfig.selectedRestaurant?.id;
    if (restaurantId != null) {
      await Future.wait([
        inventoryProvider.loadInventoryItems(restaurantId),
        inventoryProvider.loadLocationsForRestaurant(restaurantId),
        inventoryProvider.loadSuppliers(restaurantId),
        catalogProvider.loadCategories(restaurantId),
      ]);
    }
  }

  bool get _hasActiveFilters =>
      _filter.isNotEmpty ||
      _statusFilter != _StockStatusFilter.all ||
      _selectedItemType != null ||
      _selectedLocationId != null ||
      _selectedCategoryId != null ||
      _onlyMyStation;

  void _clearAllFilters() {
    _searchController.clear();
    setState(() {
      _filter = '';
      _statusFilter = _StockStatusFilter.all;
      _selectedItemType = null;
      _selectedLocationId = null;
      _selectedCategoryId = null;
      _onlyMyStation = false;
    });
  }

  /// Escáner inteligente: reconoce QR de ubicación (`LOC:<id>`), QR de equipo
  /// o utensilio (`ITEM:<id>`), o código de barras comercial.
  Future<void> _smartQrOrBarcodeScan(
    String restaurantId,
    List<InventoryItem> allItems,
    List<InventoryLocation> locations,
    bool canManage,
  ) async {
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const SimpleScannerScreen()),
    );
    if (scanned == null || scanned.trim().isEmpty || !mounted) return;
    final code = scanned.trim();

    // 1. QR de ubicación (ej. pegado en una heladera o estantería)
    if (code.startsWith('LOC:')) {
      final locId = code.substring(4);
      final matchedLoc = locations.where((l) => l.id == locId).toList();
      if (matchedLoc.isNotEmpty) {
        setState(() {
          _clearAllFilters();
          _selectedLocationId = locId;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.trRead(
                'showing_location_content', {'name': matchedLoc.first.name})),
          ),
        );
        return;
      }
    }

    // 2. QR de artículo / utensilio / equipo ("¿Dónde va esto?")
    if (code.startsWith('ITEM:')) {
      final itemId = code.substring(5);
      final matched = allItems.where((i) => i.id == itemId).toList();
      if (matched.isNotEmpty) {
        _showWhereItBelongsSheet(matched.first, locations);
        return;
      }
    }

    // 3. Código de barras estándar
    final matches = allItems
        .where(
            (i) => i.productBarcode != null && i.productBarcode!.trim() == code)
        .toList();

    if (matches.isNotEmpty) {
      setState(() {
        _searchController.text = matches.first.productName;
        _filter = matches.first.productName;
        _statusFilter = _StockStatusFilter.all;
        _selectedLocationId = null;
        _selectedCategoryId = null;
        _selectedItemType = null;
        _onlyMyStation = false;
      });
      return;
    }

    if (!canManage) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.trRead('code_not_found_msg', {'code': code})),
        ),
      );
      return;
    }

    final shouldCreate = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('item_not_found_title')),
        content: Text(
          ctx.tr('item_not_found_create_msg', {'code': code}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('create_item_btn')),
          ),
        ],
      ),
    );

    if (shouldCreate == true && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => AddEditProductScreen(
            restaurantId: restaurantId,
            initialBarcode: code,
          ),
        ),
      );
    }
  }

  void _showWhereItBelongsSheet(
    InventoryItem item,
    List<InventoryLocation> locations,
  ) {
    String locName = context.trRead('no_location_assigned');
    for (final l in locations) {
      if (l.id == item.locationId) locName = l.name;
    }
    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        final lang = ctx.langCode;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const TintedIcon(icon: Icons.place_rounded, size: 48),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.productName,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            HospitalityPresets.itemTypeLabel(
                                item.itemType, lang),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ctx.tr('saved_location_header'),
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.subLocation != null && item.subLocation!.isNotEmpty
                            ? '$locName → ${item.subLocation}'
                            : locName,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      if (item.station != null && item.station!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(ctx.tr('station_label_value', {
                          'station': HospitalityPresets.stationLabel(
                              item.station!, lang),
                        })),
                      ],
                    ],
                  ),
                ),
                if (item.technicalNotes != null &&
                    item.technicalNotes!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    item.technicalNotes!,
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(ctx.tr('understood')),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<InventoryItem> _applyFilters(
    List<InventoryItem> allItems,
    String? preferredStation,
  ) {
    final now = DateTime.now();
    final soonThreshold = now.add(const Duration(days: 7));
    final lowerQuery = _filter.trim().toLowerCase();

    return allItems.where((item) {
      if (lowerQuery.isNotEmpty) {
        final matchesName = item.productName.toLowerCase().contains(lowerQuery);
        final matchesBarcode =
            (item.productBarcode ?? '').toLowerCase().contains(lowerQuery);
        final matchesSubLoc =
            (item.subLocation ?? '').toLowerCase().contains(lowerQuery);
        final matchesStation =
            (item.station ?? '').toLowerCase().contains(lowerQuery);
        if (!matchesName &&
            !matchesBarcode &&
            !matchesSubLoc &&
            !matchesStation) {
          return false;
        }
      }

      if (_onlyMyStation &&
          preferredStation != null &&
          item.station != preferredStation) {
        return false;
      }

      if (_selectedItemType != null && item.itemType != _selectedItemType) {
        return false;
      }

      if (_selectedLocationId != null &&
          item.locationId != _selectedLocationId) {
        return false;
      }

      if (_selectedCategoryId != null &&
          item.categoryId != _selectedCategoryId) {
        return false;
      }

      switch (_statusFilter) {
        case _StockStatusFilter.all:
          return true;
        case _StockStatusFilter.outOfStock:
          return item.quantity <= 0 || item.isOutOfService86;
        case _StockStatusFilter.lowStock:
          return item.quantity > 0 && item.quantity < item.minimumStockLevel;
        case _StockStatusFilter.expiringSoon:
          return item.expiryDate != null &&
              !item.expiryDate!.toDate().isAfter(soonThreshold);
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer3<AppConfigProvider, InventoryManagementProvider,
        ProductCatalogProvider>(
      builder: (context, appConfig, inventoryProvider, catalogProvider, child) {
        final restaurant = appConfig.selectedRestaurant;

        if (restaurant != null && restaurant.id != _loadedRestaurantId) {
          _loadedRestaurantId = restaurant.id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() {
                _selectedLocationId = null;
                _selectedCategoryId = null;
              });
              _loadData();
            }
          });
        }

        final locationNames = {
          for (final l in inventoryProvider.locations) l.id: l.name
        };
        final categoryNames = {
          for (final c in catalogProvider.categories) c.id: c.name
        };

        final allItems = inventoryProvider.inventoryItems;
        final items = _applyFilters(allItems, appConfig.preferredStation);
        final canManage = appConfig.canManageRestaurant(restaurant?.id ?? '');

        final embedded = WebShellScope.isEmbedded(context);
        final bodyContent = restaurant == null
            ? _buildNoRestaurantSelected(appConfig)
            : Column(
                children: [
                  Padding(
                    padding: embedded
                        ? const EdgeInsets.fromLTRB(16, 0, 16, 8)
                        : const EdgeInsets.fromLTRB(16, 6, 16, 8),
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        isDense: embedded,
                        hintText: context.tr('search_hint'),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_filter.isNotEmpty)
                              IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _filter = '');
                                },
                              ),
                            if (!kIsWeb)
                              IconButton(
                                tooltip: context.tr('scan_qr_tooltip'),
                                icon: const Icon(Icons.qr_code_scanner_rounded,
                                    size: 20),
                                onPressed: () => _smartQrOrBarcodeScan(
                                  restaurant.id,
                                  allItems,
                                  inventoryProvider.locations,
                                  canManage,
                                ),
                              ),
                          ],
                        ),
                      ),
                      onChanged: (value) => setState(() => _filter = value),
                    ),
                  ),
                  _buildShiftSummaryStrip(allItems),
                  _buildFilterBar(
                    inventoryProvider.locations,
                    catalogProvider.categories,
                    appConfig.preferredStation,
                  ),
                  if (items.isNotEmpty || _hasActiveFilters)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 16, 6),
                      child: Row(
                        children: [
                          Text(
                            context.trPlural(
                                'items_singular_plural', items.length),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          const Spacer(),
                          if (_hasActiveFilters)
                            TextButton(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: _clearAllFilters,
                              child: Text(
                                context.tr('clear_filters'),
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _refreshData,
                      child: inventoryProvider.isLoading && allItems.isEmpty
                          ? const Center(child: CircularProgressIndicator())
                          : items.isEmpty
                              ? ListView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  children: [
                                    const SizedBox(height: 60),
                                    EmptyState(
                                      icon: !_hasActiveFilters
                                          ? Icons.inventory_2_outlined
                                          : Icons.search_off_rounded,
                                      title: !_hasActiveFilters
                                          ? context.tr('inventory_empty_title')
                                          : context.tr('no_results_title'),
                                      message: !_hasActiveFilters
                                          ? context.tr('inventory_empty_msg')
                                          : context.tr('no_results_msg'),
                                      action: _hasActiveFilters
                                          ? OutlinedButton(
                                              onPressed: _clearAllFilters,
                                              child: Text(
                                                  context.tr('clear_filters')),
                                            )
                                          : (canManage
                                              ? OutlinedButton.icon(
                                                  icon: _isSeedingDemo
                                                      ? const SizedBox(
                                                          width: 16,
                                                          height: 16,
                                                          child:
                                                              CircularProgressIndicator(
                                                                  strokeWidth:
                                                                      2),
                                                        )
                                                      : const Icon(
                                                          Icons
                                                              .auto_awesome_outlined,
                                                          size: 18),
                                                  label: Text(context
                                                      .tr('load_demo_items')),
                                                  onPressed: _isSeedingDemo
                                                      ? null
                                                      : () =>
                                                          _loadSampleItemsForCurrent(
                                                              restaurant.id),
                                                )
                                              : null),
                                    ),
                                  ],
                                )
                              : (embedded
                                  ? LayoutBuilder(
                                      builder: (context, constraints) {
                                        final cols =
                                            constraints.maxWidth >= 1080
                                                ? 3
                                                : constraints.maxWidth >= 700
                                                    ? 2
                                                    : 1;
                                        return ListView.builder(
                                          padding: const EdgeInsets.fromLTRB(
                                              16, 4, 16, 20),
                                          itemCount: (items.length / cols)
                                              .ceil(),
                                          itemBuilder: (context, rowIndex) {
                                            final start = rowIndex * cols;
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 8),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  for (int c = 0;
                                                      c < cols;
                                                      c++) ...[
                                                    if (c > 0)
                                                      const SizedBox(width: 8),
                                                    Expanded(
                                                      child: start + c <
                                                              items.length
                                                          ? InventoryItemCard(
                                                              item: items[
                                                                  start + c],
                                                              restaurantId:
                                                                  restaurant.id,
                                                              locationName:
                                                                  locationNames[
                                                                      items[start +
                                                                              c]
                                                                          .locationId],
                                                              categoryName:
                                                                  categoryNames[
                                                                      items[start +
                                                                              c]
                                                                          .categoryId],
                                                              onUpdate: () {},
                                                            )
                                                          : const SizedBox
                                                              .shrink(),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            );
                                          },
                                        );
                                      },
                                    )
                                  : ListView.builder(
                                      padding:
                                          const EdgeInsets.only(bottom: 90),
                                      itemCount: items.length,
                                      itemBuilder: (context, index) {
                                        final item = items[index];
                                        return InventoryItemCard(
                                          item: item,
                                          restaurantId: restaurant.id,
                                          locationName:
                                              locationNames[item.locationId],
                                          categoryName:
                                              categoryNames[item.categoryId],
                                          onUpdate: () {},
                                        );
                                      },
                                    )),
                    ),
                  ),
                ],
              );

        if (embedded) {
          return Scaffold(
            backgroundColor: Colors.transparent,
            body: Column(
              children: [
                WebPageHeader(
                  eyebrow: restaurant?.name,
                  title: context.tr('nav_inventory'),
                  subtitle: context.tr('web_inventory_subtitle'),
                  actions: [
                    if (restaurant != null && canManage)
                      WebPrimaryButton(
                        label: context.tr('add_product_title'),
                        icon: Icons.add_rounded,
                        onPressed: () => _addNewItem(restaurant.id),
                      ),
                  ],
                ),
                Expanded(child: bodyContent),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.tr('app_name'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.4,
                  ),
                ),
                if (restaurant != null)
                  Text(
                    restaurant.name,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
              ],
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.checklist_rounded),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const OperationsHubScreen()),
                ),
                tooltip: context.tr('operations_tooltip'),
              ),
              IconButton(
                icon: const Icon(Icons.bar_chart_rounded),
                onPressed: () => Navigator.pushNamed(context, '/reports'),
                tooltip: context.tr('reports_tooltip'),
              ),
              IconButton(
                icon: const Icon(Icons.shopping_bag_outlined),
                onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const ShoppingListScreen()))
                    .then((_) => _refreshData()),
                tooltip: context.tr('shopping_list'),
              ),
              IconButton(
                icon: const Icon(Icons.storefront_outlined),
                onPressed: () => _showRestaurantSelector(appConfig),
                tooltip: context.tr('switch_restaurant_tooltip'),
              ),
              IconButton(
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => Navigator.pushNamed(context, '/settings')
                    .then((_) => _refreshData()),
                tooltip: context.tr('settings'),
              ),
            ],
          ),
          body: bodyContent,
          floatingActionButton: (restaurant != null && canManage)
              ? FloatingActionButton(
                  onPressed: () => _addNewItem(restaurant.id),
                  child: const Icon(Icons.add),
                )
              : null,
        );
      },
    );
  }

  /// Barra compacta de resumen de turno tocable: alertas críticas al instante.
  Widget _buildShiftSummaryStrip(List<InventoryItem> allItems) {
    final now = DateTime.now();
    final soonThreshold = now.add(const Duration(days: 7));
    final count86 =
        allItems.where((i) => i.quantity <= 0 || i.isOutOfService86).length;
    final countLow = allItems
        .where((i) => i.quantity > 0 && i.quantity < i.minimumStockLevel)
        .length;
    final countExp = allItems
        .where((i) =>
            i.expiryDate != null &&
            !i.expiryDate!.toDate().isAfter(soonThreshold))
        .length;
    final countMaint = allItems
        .where((i) => i.equipmentStatus == EquipmentStatus.maintenance)
        .length;

    if (count86 == 0 && countLow == 0 && countExp == 0 && countMaint == 0) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (count86 > 0) ...[
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const OperationsHubScreen(initialTab: 0)),
                ),
                child: StatusPill(
                  label: context.tr('alert_86_count', {'count': count86}),
                  color: AppColors.danger,
                  icon: Icons.block_rounded,
                ),
              ),
              const SizedBox(width: 6),
            ],
            if (countLow > 0) ...[
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () =>
                    setState(() => _statusFilter = _StockStatusFilter.lowStock),
                child: StatusPill(
                  label: context.tr('alert_low_count', {'count': countLow}),
                  color: AppColors.amber,
                  icon: Icons.warning_amber_rounded,
                ),
              ),
              const SizedBox(width: 6),
            ],
            if (countExp > 0) ...[
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(
                    () => _statusFilter = _StockStatusFilter.expiringSoon),
                child: StatusPill(
                  label:
                      context.tr('alert_expiring_count', {'count': countExp}),
                  color: AppColors.danger,
                  icon: Icons.schedule_rounded,
                ),
              ),
              const SizedBox(width: 6),
            ],
            if (countMaint > 0)
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const OperationsHubScreen(initialTab: 4)),
                ),
                child: StatusPill(
                  label: context
                      .tr('alert_maintenance_count', {'count': countMaint}),
                  color: AppColors.info,
                  icon: Icons.build_outlined,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar(
    List<InventoryLocation> locations,
    List<ProductCategory> categories,
    String? preferredStation,
  ) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          FilterChip(
            avatar: const Icon(Icons.badge_outlined, size: 15),
            label: Text(preferredStation != null
                ? HospitalityPresets.stationLabel(
                    preferredStation, context.langCode)
                : context.tr('filter_my_station')),
            selected: _onlyMyStation && preferredStation != null,
            onSelected: (v) {
              if (preferredStation == null) {
                _pickMyStationSheet();
              } else if (!v) {
                setState(() => _onlyMyStation = false);
              } else {
                setState(() => _onlyMyStation = true);
              }
            },
          ),
          const SizedBox(width: 6),
          ChoiceChip(
            label: Text(context.tr('filter_all')),
            selected: _statusFilter == _StockStatusFilter.all &&
                _selectedItemType == null &&
                !_onlyMyStation,
            onSelected: (_) => setState(() {
              _statusFilter = _StockStatusFilter.all;
              _selectedItemType = null;
              _onlyMyStation = false;
            }),
          ),
          const SizedBox(width: 6),
          FilterChip(
            avatar: const Icon(Icons.layers_outlined, size: 15),
            label: Text(_selectedItemType == null
                ? context.tr('filter_type')
                : HospitalityPresets.itemTypeLabel(
                    _selectedItemType!, context.langCode)),
            selected: _selectedItemType != null,
            onSelected: (_) => _pickItemTypeFilter(),
          ),
          const SizedBox(width: 6),
          ChoiceChip(
            label: Text(context.tr('filter_low')),
            selected: _statusFilter == _StockStatusFilter.lowStock,
            onSelected: (_) => setState(() => _statusFilter =
                _statusFilter == _StockStatusFilter.lowStock
                    ? _StockStatusFilter.all
                    : _StockStatusFilter.lowStock),
          ),
          const SizedBox(width: 6),
          ChoiceChip(
            label: Text(context.tr('filter_out')),
            selected: _statusFilter == _StockStatusFilter.outOfStock,
            onSelected: (_) => setState(() => _statusFilter =
                _statusFilter == _StockStatusFilter.outOfStock
                    ? _StockStatusFilter.all
                    : _StockStatusFilter.outOfStock),
          ),
          if (locations.isNotEmpty) ...[
            const SizedBox(width: 6),
            FilterChip(
              avatar: const Icon(Icons.kitchen_outlined, size: 15),
              label: Text(
                _selectedLocationId == null
                    ? context.tr('filter_location')
                    : locations
                        .firstWhere(
                          (l) => l.id == _selectedLocationId,
                          orElse: () => InventoryLocation(
                              id: '',
                              name: context.tr('filter_location'),
                              restaurantId: ''),
                        )
                        .name,
              ),
              selected: _selectedLocationId != null,
              onSelected: (_) => _pickLocationFilter(locations),
            ),
          ],
          if (categories.isNotEmpty) ...[
            const SizedBox(width: 6),
            FilterChip(
              avatar: const Icon(Icons.category_outlined, size: 15),
              label: Text(
                _selectedCategoryId == null
                    ? context.tr('filter_category')
                    : categories
                        .firstWhere(
                          (c) => c.id == _selectedCategoryId,
                          orElse: () => ProductCategory(
                              id: '', name: context.tr('filter_category')),
                        )
                        .name,
              ),
              selected: _selectedCategoryId != null,
              onSelected: (_) => _pickCategoryFilter(categories),
            ),
          ],
        ],
      ),
    );
  }

  void _pickMyStationSheet() {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Text(
                context.tr('my_station_title'),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            ...HospitalityPresets.stations.map(
              (s) => ListTile(
                title: Text(HospitalityPresets.stationLabel(s, ctx.langCode)),
                trailing: appConfig.preferredStation == s
                    ? Icon(Icons.check_rounded,
                        color: Theme.of(ctx).colorScheme.primary)
                    : null,
                onTap: () {
                  appConfig.setPreferredStation(s);
                  setState(() => _onlyMyStation = true);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createDemoRestaurant(AppConfigProvider appConfig) async {
    setState(() => _isSeedingDemo = true);
    try {
      await DemoSeedService.createDemoRestaurant(
        appConfig: appConfig,
        firestore: Provider.of<FirestoreService>(context, listen: false),
        inventory:
            Provider.of<InventoryManagementProvider>(context, listen: false),
        catalog: Provider.of<ProductCatalogProvider>(context, listen: false),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.trRead('demo_created_ok'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context.trRead('demo_create_error', {'error': e}))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSeedingDemo = false);
    }
  }

  Future<void> _loadSampleItemsForCurrent(String restaurantId) async {
    setState(() => _isSeedingDemo = true);
    try {
      final count = await DemoSeedService.populateDemoData(
        restaurantId: restaurantId,
        user:
            Provider.of<AppConfigProvider>(context, listen: false).currentUser,
        firestore: Provider.of<FirestoreService>(context, listen: false),
        inventory:
            Provider.of<InventoryManagementProvider>(context, listen: false),
        catalog: Provider.of<ProductCatalogProvider>(context, listen: false),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text(context.trRead('demo_items_loaded', {'count': count})),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context.trRead('demo_items_error', {'error': e}))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSeedingDemo = false);
    }
  }

  void _pickItemTypeFilter() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Text(
                ctx.tr('filter_by_item_type'),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              title: Text(ctx.tr('all_types')),
              trailing: _selectedItemType == null
                  ? Icon(Icons.check_rounded,
                      color: Theme.of(ctx).colorScheme.primary)
                  : null,
              onTap: () {
                setState(() => _selectedItemType = null);
                Navigator.pop(ctx);
              },
            ),
            ...ItemType.values.map(
              (t) => ListTile(
                title: Text(HospitalityPresets.itemTypeLabel(t, ctx.langCode)),
                trailing: _selectedItemType == t
                    ? Icon(Icons.check_rounded,
                        color: Theme.of(ctx).colorScheme.primary)
                    : null,
                onTap: () {
                  setState(() => _selectedItemType = t);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _pickLocationFilter(List<InventoryLocation> locations) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Text(
                ctx.tr('filter_by_location'),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              title: Text(ctx.tr('all_locations')),
              trailing: _selectedLocationId == null
                  ? Icon(Icons.check_rounded,
                      color: Theme.of(ctx).colorScheme.primary)
                  : null,
              onTap: () {
                setState(() => _selectedLocationId = null);
                Navigator.pop(ctx);
              },
            ),
            ...locations.map(
              (l) => ListTile(
                title: Text(l.name),
                trailing: _selectedLocationId == l.id
                    ? Icon(Icons.check_rounded,
                        color: Theme.of(ctx).colorScheme.primary)
                    : null,
                onTap: () {
                  setState(() => _selectedLocationId = l.id);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _pickCategoryFilter(List<ProductCategory> categories) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Text(
                ctx.tr('filter_by_category'),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              title: Text(ctx.tr('all_categories')),
              trailing: _selectedCategoryId == null
                  ? Icon(Icons.check_rounded,
                      color: Theme.of(ctx).colorScheme.primary)
                  : null,
              onTap: () {
                setState(() => _selectedCategoryId = null);
                Navigator.pop(ctx);
              },
            ),
            ...categories.map(
              (c) => ListTile(
                title: Text(c.name),
                trailing: _selectedCategoryId == c.id
                    ? Icon(Icons.check_rounded,
                        color: Theme.of(ctx).colorScheme.primary)
                    : null,
                onTap: () {
                  setState(() => _selectedCategoryId = c.id);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoRestaurantSelected(AppConfigProvider appConfig) {
    final user = appConfig.currentUser;
    final hasRestaurants = user?.assignedRestaurants.isNotEmpty ?? false;

    return EmptyState(
      icon: Icons.storefront_outlined,
      title: hasRestaurants
          ? context.tr('select_restaurant_title')
          : context.tr('no_restaurants_title'),
      message: hasRestaurants
          ? context.tr('select_restaurant_msg')
          : context.tr('no_restaurants_msg'),
      action: hasRestaurants
          ? ElevatedButton.icon(
              icon: const Icon(Icons.storefront_outlined, size: 19),
              label: Text(context.tr('view_my_restaurants')),
              onPressed: () => _showRestaurantSelector(appConfig),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (appConfig.canCreateRestaurant) ...[
                  ElevatedButton.icon(
                    icon: const Icon(Icons.add_business_outlined, size: 19),
                    label: Text(context.tr('declare_restaurant')),
                    onPressed: _isSeedingDemo
                        ? null
                        : () => _showCreateRestaurantDialog(appConfig),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    icon: _isSeedingDemo
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_outlined, size: 19),
                    label: Text(context.tr('try_demo')),
                    onPressed: _isSeedingDemo
                        ? null
                        : () => _createDemoRestaurant(appConfig),
                  ),
                ],
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
                  label: Text(context.tr('join_with_code')),
                  onPressed: _isSeedingDemo
                      ? null
                      : () => _showJoinByCodeDialog(appConfig),
                ),
              ],
            ),
    );
  }

  void _showRestaurantSelector(AppConfigProvider appConfig) {
    final user = appConfig.currentUser;
    final hasRestaurants = user?.assignedRestaurants.isNotEmpty ?? false;

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(dialogCtx.tr('my_restaurants_title')),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasRestaurants)
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: user!.assignedRestaurants.length,
                    itemBuilder: (context, index) {
                      final restaurantId = user.assignedRestaurants[index];
                      return FutureBuilder<Restaurant?>(
                        future: Provider.of<FirestoreService>(context,
                                listen: false)
                            .getRestaurant(restaurantId),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData) {
                            return ListTile(title: Text(context.tr('loading')));
                          }
                          final restaurant = snapshot.data!;
                          final isSelected =
                              appConfig.selectedRestaurant?.id == restaurant.id;
                          return ListTile(
                            leading: Icon(Icons.business_outlined,
                                color: isSelected
                                    ? Theme.of(context).colorScheme.primary
                                    : null),
                            title: Text(restaurant.name,
                                style: TextStyle(
                                    fontWeight:
                                        isSelected ? FontWeight.bold : null)),
                            subtitle: Text(context.tr(
                                'token_label', {'code': restaurant.joinCode})),
                            trailing: isSelected
                                ? Icon(Icons.check_circle_rounded,
                                    size: 18,
                                    color:
                                        Theme.of(context).colorScheme.primary)
                                : null,
                            onTap: () {
                              appConfig.setSelectedRestaurant(restaurant);
                              Navigator.pop(dialogCtx);
                            },
                          );
                        },
                      );
                    },
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(dialogCtx.tr('nothing_configured_yet')),
                ),
              const Divider(),
              if (appConfig.canCreateRestaurant)
                ListTile(
                  leading: TintedIcon(
                    icon: Icons.add_business_outlined,
                    color: Theme.of(dialogCtx).colorScheme.primary,
                    size: 38,
                    iconSize: 19,
                  ),
                  title: Text(dialogCtx.tr('declare_new_restaurant')),
                  onTap: () {
                    Navigator.pop(dialogCtx);
                    _showCreateRestaurantDialog(appConfig);
                  },
                ),
              ListTile(
                leading: TintedIcon(
                  icon: Icons.qr_code_scanner_rounded,
                  color: Theme.of(dialogCtx).colorScheme.primary,
                  size: 38,
                  iconSize: 19,
                ),
                title: Text(dialogCtx.tr('join_with_code')),
                onTap: () {
                  Navigator.pop(dialogCtx);
                  _showJoinByCodeDialog(appConfig);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showJoinByCodeDialog(AppConfigProvider appConfig) {
    final codeController = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(dialogCtx.tr('join_restaurant_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: codeController,
              decoration: InputDecoration(
                labelText: dialogCtx.tr('join_token_label'),
                suffixIcon: kIsWeb
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.camera_alt),
                        onPressed: () async {
                          if (!mounted) return;
                          final result = await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) =>
                                    const SimpleScannerScreen()),
                          );
                          if (result != null) {
                            codeController.text = result.toString();
                          }
                        },
                      ),
              ),
              textCapitalization: TextCapitalization.characters,
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(dialogCtx.tr('cancel'))),
          ElevatedButton(
            onPressed: () async {
              if (codeController.text.trim().isNotEmpty) {
                final navigator = Navigator.of(dialogCtx);
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await appConfig
                      .joinRestaurantByCode(codeController.text.trim());
                  navigator.pop();
                } catch (e) {
                  messenger.showSnackBar(SnackBar(content: Text(e.toString())));
                }
              }
            },
            child: Text(dialogCtx.tr('join_btn')),
          ),
        ],
      ),
    ).whenComplete(codeController.dispose);
  }

  void _showCreateRestaurantDialog(AppConfigProvider appConfig) {
    final nameController = TextEditingController();
    final addressController = TextEditingController();
    bool isCreating = false;
    String? errorMsg;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setLocal) => AlertDialog(
          title: Text(dialogCtx.tr('declare_restaurant_title')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nameController,
                  enabled: !isCreating,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                      labelText: dialogCtx.tr('name_required_label'))),
              const SizedBox(height: 12),
              TextField(
                  controller: addressController,
                  enabled: !isCreating,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                      labelText: dialogCtx.tr('address_required_label'))),
              if (errorMsg != null) ...[
                const SizedBox(height: 12),
                Text(
                  errorMsg!,
                  style: TextStyle(
                    color: Theme.of(dialogCtx).colorScheme.error,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
                onPressed: isCreating ? null : () => Navigator.pop(dialogCtx),
                child: Text(dialogCtx.tr('cancel'))),
            ElevatedButton(
              onPressed: isCreating
                  ? null
                  : () async {
                      final name = nameController.text.trim();
                      final address = addressController.text.trim();
                      if (name.isEmpty || address.isEmpty) {
                        setLocal(() => errorMsg =
                            dialogCtx.trRead('complete_name_address'));
                        return;
                      }
                      setLocal(() {
                        isCreating = true;
                        errorMsg = null;
                      });
                      try {
                        final firestore = Provider.of<FirestoreService>(context,
                            listen: false);
                        final currentUser = appConfig.currentUser!;
                        final joinCode =
                            await appConfig.generateGlobalUniqueToken();
                        final newRes = Restaurant(
                          id: FirebaseFirestore.instance
                              .collection('restaurants')
                              .doc()
                              .id,
                          name: name,
                          address: address,
                          assignedUsers: [currentUser.uid],
                          ownerId: currentUser.uid,
                          userRoles: {
                            currentUser.uid: UserRole.owner.toString()
                          },
                          joinCode: joinCode,
                          locationsInitialized: true,
                        );
                        await firestore.createRestaurant(newRes);
                        final updatedUser = AppUser(
                          uid: currentUser.uid,
                          email: currentUser.email,
                          name: currentUser.name,
                          role: currentUser.role == UserRole.admin
                              ? UserRole.admin
                              : UserRole.owner,
                          assignedRestaurants: [
                            ...currentUser.assignedRestaurants,
                            newRes.id
                          ],
                        );
                        await appConfig.updateUserProfile(updatedUser);
                        await appConfig.setSelectedRestaurant(newRes);
                        if (dialogCtx.mounted) {
                          Navigator.pop(dialogCtx);
                        }
                      } catch (e) {
                        setLocal(() {
                          isCreating = false;
                          errorMsg =
                              dialogCtx.trRead('create_error', {'error': e});
                        });
                      }
                    },
              child: isCreating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Text(dialogCtx.tr('create')),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      nameController.dispose();
      addressController.dispose();
    });
  }

  void _addNewItem(String restaurantId) {
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (context) =>
              AddEditProductScreen(restaurantId: restaurantId)),
    );
  }
}
