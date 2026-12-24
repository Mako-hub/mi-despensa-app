import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/catalog_rules.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/location_labels.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class LocationsScreen extends StatefulWidget {
  const LocationsScreen({super.key});

  @override
  State<LocationsScreen> createState() => _LocationsScreenState();
}

class _LocationsScreenState extends State<LocationsScreen> {
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final inventory =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final restaurantId = appConfig.selectedRestaurant?.id;

    if (restaurantId == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      await Future.wait([
        inventory.loadLocationsForRestaurant(restaurantId),
        if (inventory.inventoryItems.isEmpty)
          inventory.loadInventoryItems(restaurantId,
              withCosts: context.read<AppConfigProvider>().canSeeCosts),
      ]);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.trRead('locations_load_error', {'error': e})),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  IconData _iconFor(String name) {
    final n = name.toLowerCase();
    if (n.contains('heladera') ||
        n.contains('refriger') ||
        n.contains('nevera') ||
        n.contains('fridge') ||
        n.contains('kühl') ||
        n.contains('frigo')) {
      return Icons.kitchen_outlined;
    }
    if (n.contains('freezer') ||
        n.contains('congel') ||
        n.contains('tiefkühl')) {
      return Icons.ac_unit_rounded;
    }
    if (n.contains('dep') ||
        n.contains('almac') ||
        n.contains('seco') ||
        n.contains('storage') ||
        n.contains('lager') ||
        n.contains('dispens') ||
        n.contains('réserv')) {
      return Icons.warehouse_outlined;
    }
    if (n.contains('barra') || n.contains('bar')) {
      return Icons.local_bar_outlined;
    }
    if (n.contains('cocina') ||
        n.contains('kitchen') ||
        n.contains('küche') ||
        n.contains('cucin') ||
        n.contains('cuisin')) {
      return Icons.restaurant_outlined;
    }
    return Icons.place_outlined;
  }

  Color _colorFor(String name) {
    final n = name.toLowerCase();
    if (n.contains('heladera') ||
        n.contains('refriger') ||
        n.contains('nevera') ||
        n.contains('fridge') ||
        n.contains('kühl') ||
        n.contains('frigo') ||
        n.contains('freezer') ||
        n.contains('congel') ||
        n.contains('tiefkühl')) {
      return AppColors.info;
    }
    if (n.contains('dep') ||
        n.contains('almac') ||
        n.contains('seco') ||
        n.contains('storage') ||
        n.contains('lager') ||
        n.contains('dispens') ||
        n.contains('réserv')) {
      return AppColors.amber;
    }
    return Theme.of(context).colorScheme.primary;
  }

  Future<void> _addSuggestedLocations(String restaurantId) async {
    final inventory =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    try {
      final added = await inventory.seedDefaultLocations(restaurantId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added == 0
                ? context.trRead('suggested_locations_exist')
                : context.trRead('suggested_locations_added', {'count': added}),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.trRead('locations_add_error', {'error': e})),
        ),
      );
    }
  }

  Future<void> _showAddLocationDialog(String restaurantId) async {
    final inventory =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final controller = TextEditingController();
    final minCtrl = TextEditingController(text: '0');
    final maxCtrl = TextEditingController(text: '4');
    bool isCold = false;
    String? error;
    String? rangeError;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: Text(ctx.tr('new_location_title')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: ctx.tr('name'),
                    hintText: ctx.tr('location_name_hint'),
                    errorText: error,
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(ctx.tr('cold_haccp_switch'),
                      style: const TextStyle(fontSize: 13.5)),
                  value: isCold,
                  onChanged: (v) => setLocalState(() => isCold = v),
                ),
                if (isCold)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true, signed: true),
                          decoration: InputDecoration(
                            labelText: ctx.tr('min_temp_label'),
                            errorText: rangeError,
                            errorMaxLines: 3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: maxCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true, signed: true),
                          decoration: InputDecoration(
                              labelText: ctx.tr('max_temp_label')),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                final lang = ctx.langCodeRead;
                final nameError = catalogNameError(
                  controller.text,
                  [for (final l in inventory.locations) l.name],
                  duplicateKey: 'duplicate_location_error',
                  lang: lang,
                );
                final tempError = isCold
                    ? coldRangeError(minCtrl.text, maxCtrl.text, lang: lang)
                    : null;
                if (nameError != null || tempError != null) {
                  setLocalState(() {
                    error = nameError;
                    rangeError = tempError;
                  });
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(ctx.tr('create')),
            ),
          ],
        ),
      ),
    );

    final name = controller.text.trim();
    final minT =
        isCold ? FormValidators.parseLocalizedDouble(minCtrl.text) : null;
    final maxT =
        isCold ? FormValidators.parseLocalizedDouble(maxCtrl.text) : null;
    controller.dispose();
    minCtrl.dispose();
    maxCtrl.dispose();
    if (confirmed != true || name.isEmpty || !mounted) return;

    try {
      await inventory.addLocation(
        name,
        restaurantId,
        null,
        isColdStorage: isCold,
        minTempCelsius: minT,
        maxTempCelsius: maxT,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.trRead('location_created_msg', {'name': name})),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.trRead('location_create_error', {'error': e})),
        ),
      );
    }
  }

  Future<void> _showEditLocationDialog(
    InventoryLocation existing,
    String restaurantId,
  ) async {
    final inventory =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final controller = TextEditingController(text: existing.name);
    final minCtrl =
        TextEditingController(text: (existing.minTempCelsius ?? 0).toString());
    final maxCtrl =
        TextEditingController(text: (existing.maxTempCelsius ?? 4).toString());
    bool isCold = existing.isColdStorage;
    String? error;
    String? rangeError;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: Text(ctx.tr('edit_location_title')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: ctx.tr('name'),
                    hintText: ctx.tr('location_name_hint'),
                    errorText: error,
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(ctx.tr('cold_haccp_switch'),
                      style: const TextStyle(fontSize: 13.5)),
                  value: isCold,
                  onChanged: (v) => setLocalState(() => isCold = v),
                ),
                if (isCold)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true, signed: true),
                          decoration: InputDecoration(
                            labelText: ctx.tr('min_temp_label'),
                            errorText: rangeError,
                            errorMaxLines: 3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: maxCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true, signed: true),
                          decoration: InputDecoration(
                              labelText: ctx.tr('max_temp_label')),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                final lang = ctx.langCodeRead;
                final nameError = catalogNameError(
                  controller.text,
                  [
                    for (final l in inventory.locations)
                      if (l.id != existing.id) l.name,
                  ],
                  duplicateKey: 'duplicate_location_error',
                  lang: lang,
                );
                final tempError = isCold
                    ? coldRangeError(minCtrl.text, maxCtrl.text, lang: lang)
                    : null;
                if (nameError != null || tempError != null) {
                  setLocalState(() {
                    error = nameError;
                    rangeError = tempError;
                  });
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(ctx.tr('save')),
            ),
          ],
        ),
      ),
    );

    final name = controller.text.trim();
    final minT =
        isCold ? FormValidators.parseLocalizedDouble(minCtrl.text) : null;
    final maxT =
        isCold ? FormValidators.parseLocalizedDouble(maxCtrl.text) : null;
    controller.dispose();
    minCtrl.dispose();
    maxCtrl.dispose();
    if (confirmed != true || name.isEmpty || !mounted) return;

    try {
      await inventory.updateLocation(InventoryLocation(
        id: existing.id,
        name: name,
        description: existing.description,
        restaurantId: restaurantId,
        isColdStorage: isCold,
        minTempCelsius: minT,
        maxTempCelsius: maxT,
      ));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.trRead('location_saved_msg', {'name': name})),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('save_error', {'error': e}))),
      );
    }
  }

  Future<void> _deleteLocation(
    InventoryLocation location,
    int productCount,
    String restaurantId,
  ) async {
    if (productCount > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.trPluralRead('location_has_products_msg', productCount, {
              'name': location.name,
            }),
          ),
        ),
      );
      return;
    }

    final inventory =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('delete_location_title')),
        content: Text(ctx.tr('delete_location_msg', {'name': location.name})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('delete')),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await inventory.deleteLocation(location.id, restaurantId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              context.trRead('location_deleted_msg', {'name': location.name})),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('delete_error', {'error': e}))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final restaurant = appConfig.selectedRestaurant;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);

    if (restaurant == null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.tr('locations'))),
        body: EmptyState(
          icon: Icons.storefront_outlined,
          title: context.tr('select_restaurant_title'),
          message: context.tr('locations_need_restaurant'),
        ),
      );
    }

    final canManage = appConfig.canManageRestaurant(restaurant.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('locations')),
        actions: [
          Consumer<InventoryManagementProvider>(
            builder: (context, inv, _) => inv.locations.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.qr_code_2_rounded),
                    tooltip: context.tr('print_locations_qr_tooltip'),
                    onPressed: () => shareLocationLabels(
                        context, inv.locations, restaurant.name),
                  )
                : const SizedBox.shrink(),
          ),
          if (canManage)
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: context.tr('new_location_title'),
              onPressed: () => _showAddLocationDialog(restaurant.id),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Consumer<InventoryManagementProvider>(
              builder: (context, inventory, _) {
                final locations = inventory.locations;

                return RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color:
                              theme.colorScheme.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: theme.colorScheme.primary
                                .withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          children: [
                            const TintedIcon(
                              icon: Icons.kitchen_outlined,
                              size: 48,
                              iconSize: 24,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.tr('locations_banner_title'),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    context.tr('locations_banner_sub'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: muted,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (canManage) ...[
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.auto_awesome_outlined,
                                    size: 18),
                                label: Text(context.tr('add_suggested_btn')),
                                onPressed: () =>
                                    _addSuggestedLocations(restaurant.id),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.add_rounded, size: 19),
                                label: Text(context.tr('new_short_btn')),
                                onPressed: () =>
                                    _showAddLocationDialog(restaurant.id),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      SectionHeader(
                        title: context.tr('locations'),
                        subtitle: locations.isEmpty
                            ? context.tr('locations_empty_sub')
                            : context.trPlural(
                                'locations_count_sub', locations.length),
                      ),
                      if (locations.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: EmptyState(
                            icon: Icons.kitchen_outlined,
                            title: context.tr('no_fridges_title'),
                            message: context.tr('no_fridges_msg'),
                            action: canManage
                                ? ElevatedButton.icon(
                                    icon: const Icon(
                                        Icons.auto_awesome_outlined,
                                        size: 18),
                                    label: Text(context
                                        .tr('add_suggested_locations_btn')),
                                    onPressed: () =>
                                        _addSuggestedLocations(restaurant.id),
                                  )
                                : null,
                          ),
                        )
                      else
                        (kIsWeb
                            ? Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    const spacing = 8.0;
                                    final cols = constraints.maxWidth >= 1100
                                        ? 3
                                        : constraints.maxWidth >= 680
                                            ? 2
                                            : 1;
                                    final cardWidth = (constraints.maxWidth -
                                            spacing * (cols - 1)) /
                                        cols;
                                    return Wrap(
                                      spacing: spacing,
                                      runSpacing: spacing,
                                      children: locations.map((location) {
                                        final productCount = inventory
                                            .inventoryItems
                                            .where((i) =>
                                                i.locationId == location.id)
                                            .length;
                                        final accent = _colorFor(location.name);
                                        return SizedBox(
                                          width: cardWidth,
                                          child: Card(
                                            margin: EdgeInsets.zero,
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                      10, 10, 6, 10),
                                              child: Row(
                                                children: [
                                                  TintedIcon(
                                                    icon:
                                                        _iconFor(location.name),
                                                    color: accent,
                                                    size: 32,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          location.name,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 13,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                        Text(
                                                          productCount == 0
                                                              ? context.tr(
                                                                  'no_assigned_products')
                                                              : context.trPlural(
                                                                  'assigned_products_count',
                                                                  productCount),
                                                          style: TextStyle(
                                                              fontSize: 11,
                                                              color: muted),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  if (canManage) ...[
                                                    IconButton(
                                                      icon: const Icon(
                                                          Icons.edit_outlined,
                                                          size: 18),
                                                      tooltip:
                                                          context.tr('edit'),
                                                      onPressed: () =>
                                                          _showEditLocationDialog(
                                                        location,
                                                        restaurant.id,
                                                      ),
                                                    ),
                                                    IconButton(
                                                      icon: const Icon(
                                                          Icons
                                                              .delete_outline_rounded,
                                                          color:
                                                              AppColors.danger,
                                                          size: 18),
                                                      tooltip: context.tr(
                                                          'delete_location_tooltip'),
                                                      onPressed: () =>
                                                          _deleteLocation(
                                                        location,
                                                        productCount,
                                                        restaurant.id,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    );
                                  },
                                ),
                              )
                            : ListView(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                children: [
                                  ...locations.map((location) {
                                    final productCount = inventory
                                        .inventoryItems
                                        .where(
                                            (i) => i.locationId == location.id)
                                        .length;
                                    final accent = _colorFor(location.name);
                                    return Card(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            14, 12, 8, 12),
                                        child: Row(
                                          children: [
                                            TintedIcon(
                                              icon: _iconFor(location.name),
                                              color: accent,
                                              size: 44,
                                            ),
                                            const SizedBox(width: 13),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    location.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 14.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      letterSpacing: -0.2,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    productCount == 0
                                                        ? context.tr(
                                                            'no_assigned_products')
                                                        : context.trPlural(
                                                            'assigned_products_count',
                                                            productCount),
                                                    style: TextStyle(
                                                        fontSize: 12,
                                                        color: muted),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (canManage) ...[
                                              IconButton(
                                                icon: const Icon(
                                                    Icons.edit_outlined,
                                                    size: 21),
                                                tooltip: context.tr('edit'),
                                                onPressed: () =>
                                                    _showEditLocationDialog(
                                                  location,
                                                  restaurant.id,
                                                ),
                                              ),
                                              IconButton(
                                                icon: const Icon(
                                                    Icons
                                                        .delete_outline_rounded,
                                                    color: AppColors.danger,
                                                    size: 21),
                                                tooltip: context.tr(
                                                    'delete_location_tooltip'),
                                                onPressed: () =>
                                                    _deleteLocation(
                                                  location,
                                                  productCount,
                                                  restaurant.id,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                              )),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
