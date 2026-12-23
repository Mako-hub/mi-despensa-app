import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/inventory/add_edit_product_screen.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_filters.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_panel.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/demo_seed_service.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';

/// Inventario de la consola web: tabla con filtros, orden, selección múltiple
/// y panel de detalle. Pensado solo para escritorio.
class WebInventoryScreen extends StatefulWidget {
  final String restaurantId;
  final DateTime Function() now;

  const WebInventoryScreen({
    super.key,
    required this.restaurantId,
    this.now = DateTime.now,
  });

  @override
  State<WebInventoryScreen> createState() => _WebInventoryScreenState();
}

class _WebInventoryScreenState extends State<WebInventoryScreen> {
  /// Desde este ancho el panel convive con la tabla; si no, la tapa.
  static const double _sidePanelMinWidth = 1240;

  final _searchController = TextEditingController();
  InventoryQuery _query = const InventoryQuery();
  Set<String> _selected = const {};
  String? _openItemId;
  bool _busy = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _notify(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  /// Ejecuta [task] bloqueando los botones y avisa el resultado.
  Future<void> _run(Future<String> Function() task, String errorKey) async {
    setState(() => _busy = true);
    try {
      final message = await task();
      if (mounted) _notify(message);
    } catch (e) {
      if (mounted) _notify(context.trRead(errorKey, {'error': e}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendToPurchases(List<InventoryItem> items) => _run(() async {
        final count = await context
            .read<InventoryManagementProvider>()
            .addItemsToShoppingList(widget.restaurantId, items);
        if (!mounted) return '';
        setState(() => _selected = const {});
        return context.trPluralRead('menus_missing_sent', count);
      }, 'shopping_list_update_error');

  Future<void> _loadDemo() => _run(() async {
        final count = await DemoSeedService.populateDemoData(
          restaurantId: widget.restaurantId,
          user: context.read<AppConfigProvider>().currentUser,
          firestore: context.read<FirestoreService>(),
          inventory: context.read<InventoryManagementProvider>(),
          catalog: context.read<ProductCatalogProvider>(),
        );
        if (!mounted) return '';
        return context.trRead('demo_items_loaded', {'count': count});
      }, 'demo_items_error');

  void _addProduct() => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              AddEditProductScreen(restaurantId: widget.restaurantId),
        ),
      );

  void _clearFilters() {
    _searchController.clear();
    setState(() => _query = _query.withoutFilters());
  }

  void _toggle(String id) => setState(() => _selected = _selected.contains(id)
      ? ({..._selected}..remove(id))
      : {..._selected, id});

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfigProvider>();
    final inventory = context.watch<InventoryManagementProvider>();
    final categories = context.watch<ProductCatalogProvider>().categories;
    final canAdjust = config.canAdjustStock(widget.restaurantId);
    final canManage = config.canManageRestaurant(widget.restaurantId);
    final now = widget.now();
    final names = InventoryNames(
      locations: {for (final l in inventory.locations) l.id: l.name},
      categories: {for (final c in categories) c.id: c.name},
      suppliers: {for (final s in inventory.suppliers) s.id: s.name},
    );

    final all = inventory.inventoryItems;
    final visible = _query.apply(all, names, now);
    final selected = [
      for (final item in all)
        if (_selected.contains(item.id)) item,
    ];
    final open = all.where((item) => item.id == _openItemId).firstOrNull;

    InventoryItemActions actionsFor(InventoryItem item) => InventoryItemActions(
          item: item,
          restaurantId: widget.restaurantId,
          locationName: names.locations[item.locationId],
        );

    final table = WebInventoryTable(
      items: visible,
      names: names,
      now: now,
      query: _query,
      selectedIds: _selected,
      openItemId: open?.id,
      canAdjust: canAdjust,
      canManage: canManage,
      actionsFor: actionsFor,
      onSort: (column) => setState(() => _query = _query.sortedBy(column)),
      onToggle: _toggle,
      onToggleAll: (select) => setState(() {
        final ids = {for (final item in visible) item.id};
        _selected = select ? _selected.union(ids) : _selected.difference(ids);
      }),
      onOpen: (item) =>
          setState(() => _openItemId = item.id == _openItemId ? null : item.id),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WebPageHeader(
            title: context.tr('nav_inventory'),
            subtitle: context.tr('web_inventory_subtitle'),
            actions: [
              if (canManage)
                WebPrimaryButton(
                  icon: Icons.add_rounded,
                  label: context.tr('add_product_title'),
                  onPressed: _addProduct,
                ),
            ],
          ),
          if (all.isEmpty)
            Padding(
              padding: WebColors.pagePadding,
              child: _buildEmpty(inventory, canManage),
            )
          else ...[
            WebInventoryFilters(
              query: _query,
              searchController: _searchController,
              names: names,
              stations: {
                for (final item in all)
                  if (item.station?.isNotEmpty ?? false) item.station!,
              },
              onChanged: (query) => setState(() => _query = query),
              onClear: _clearFilters,
            ),
            _buildSummary(visible.length, selected),
            Expanded(
              child: Padding(
                padding: WebColors.pagePadding,
                child: _buildContent(
                  visible.isEmpty ? _buildNoResults() : table,
                  open == null
                      ? null
                      : WebInventoryPanel(
                          key: ValueKey('panel_${open.id}'),
                          item: open,
                          names: names,
                          now: now,
                          canAdjust: canAdjust,
                          canManage: canManage,
                          actions: actionsFor(open),
                          onClose: () => setState(() => _openItemId = null),
                        ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildContent(Widget table, Widget? panel) => LayoutBuilder(
        builder: (context, constraints) {
          final beside = constraints.maxWidth >= _sidePanelMinWidth;
          // Siempre un Stack: abrir el panel no reinicia el scroll.
          return Stack(
            children: [
              Positioned.fill(
                right:
                    panel != null && beside ? WebInventoryPanel.width + 12 : 0,
                child: table,
              ),
              if (panel != null)
                Positioned(
                  top: 0,
                  right: 0,
                  bottom: 0,
                  width: WebInventoryPanel.width,
                  child: panel,
                ),
            ],
          );
        },
      );

  /// Cantidad de resultados o, con algo marcado, las acciones en lote.
  Widget _buildSummary(int count, List<InventoryItem> selected) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: SizedBox(
          height: WebColors.controlHeight,
          child: Row(
            children: [
              Text(
                selected.isEmpty
                    ? context.trPlural('items_singular_plural', count)
                    : context.trPlural('web_inv_selected', selected.length),
                style: webSans(
                  context,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected.isEmpty
                      ? WebPalette.muted(context)
                      : WebPalette.title(context),
                ),
              ),
              if (selected.isNotEmpty) ...[
                const SizedBox(width: 12),
                WebPrimaryButton(
                  icon: Icons.add_shopping_cart_rounded,
                  label: context.tr('web_inv_send_to_purchases'),
                  enabled: !_busy,
                  onPressed: () => _sendToPurchases(selected),
                ),
                const SizedBox(width: 6),
                WebButton(
                  label: context.tr('web_inv_clear_selection'),
                  onPressed: () => setState(() => _selected = const {}),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _buildNoResults() => Align(
        alignment: Alignment.topCenter,
        child: WebEmptyPanel(
          icon: Icons.search_off_rounded,
          title: context.tr('no_results_title'),
          message: context.tr('no_results_msg'),
          action: WebButton(
            label: context.tr('clear_filters'),
            onPressed: _clearFilters,
          ),
        ),
      );

  Widget _buildEmpty(InventoryManagementProvider inventory, bool canManage) {
    if (inventory.isLoading) {
      return Column(
        children: [
          for (var i = 0; i < 6; i++) ...const [
            WebSkeleton(height: 44),
            SizedBox(height: 6),
          ],
        ],
      );
    }
    final error = inventory.error;
    if (error != null) {
      return WebEmptyPanel(icon: Icons.cloud_off_rounded, title: error);
    }
    return WebEmptyPanel(
      icon: Icons.inventory_2_outlined,
      title: context.tr('inventory_empty_title'),
      message: context.tr('inventory_empty_msg'),
      action: canManage
          ? WebButton(
              icon: Icons.auto_awesome_outlined,
              label: context.tr('load_demo_items'),
              enabled: !_busy,
              onPressed: _loadDemo,
            )
          : null,
    );
  }
}
