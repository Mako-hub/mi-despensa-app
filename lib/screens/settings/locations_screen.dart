import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/validators.dart';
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
          inventory.loadInventoryItems(restaurantId),
      ]);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudieron cargar las ubicaciones: $e')),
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
        n.contains('nevera')) {
      return Icons.kitchen_outlined;
    }
    if (n.contains('freezer') || n.contains('congel')) {
      return Icons.ac_unit_rounded;
    }
    if (n.contains('dep') || n.contains('almac') || n.contains('seco')) {
      return Icons.warehouse_outlined;
    }
    if (n.contains('barra') || n.contains('bar')) {
      return Icons.local_bar_outlined;
    }
    if (n.contains('cocina')) {
      return Icons.restaurant_outlined;
    }
    return Icons.place_outlined;
  }

  Color _colorFor(String name) {
    final n = name.toLowerCase();
    if (n.contains('heladera') ||
        n.contains('refriger') ||
        n.contains('nevera') ||
        n.contains('freezer') ||
        n.contains('congel')) {
      return AppColors.info;
    }
    if (n.contains('dep') || n.contains('almac') || n.contains('seco')) {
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
                ? 'Las ubicaciones sugeridas ya existen.'
                : 'Se añadieron $added ubicaciones sugeridas.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al añadir ubicaciones: $e')),
      );
    }
  }

  Future<void> _printLocationQrs(
      List<InventoryLocation> locations, String restaurantName) async {
    if (locations.isEmpty) return;
    final labels = locations
        .map((l) => QrLabelSpec(
              code: 'LOC:${l.id}',
              title: l.name,
              subtitle: l.isColdStorage
                  ? 'Frío HACCP (${l.minTempCelsius ?? 0} a ${l.maxTempCelsius ?? 4} °C)'
                  : 'Escanear para ver artículos guardados aquí',
            ))
        .toList();
    final file = await PdfService.generateQrLabelsPdf(
      labels,
      'Etiquetas QR de Ubicaciones',
      restaurantName,
    );
    await Printing.sharePdf(
      bytes: await file.readAsBytes(),
      filename: 'qr_ubicaciones.pdf',
    );
  }

  Future<void> _showAddLocationDialog(String restaurantId) async {
    final inventory =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final controller = TextEditingController();
    final minCtrl = TextEditingController(text: '0');
    final maxCtrl = TextEditingController(text: '4');
    bool isCold = false;
    String? error;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: const Text('Nueva ubicación'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: 'Nombre',
                    hintText: 'Ej. Heladera 2, Depósito barra',
                    errorText: error,
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Equipo de frío (control HACCP)',
                      style: TextStyle(fontSize: 13.5)),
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
                          decoration:
                              const InputDecoration(labelText: 'Mín °C'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: maxCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true, signed: true),
                          decoration:
                              const InputDecoration(labelText: 'Máx °C'),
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
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isEmpty) {
                  setLocalState(() => error = 'Escribe un nombre');
                  return;
                }
                final exists = inventory.locations.any(
                  (l) => l.name.trim().toLowerCase() == value.toLowerCase(),
                );
                if (exists) {
                  setLocalState(() => error = 'Ya existe una ubicación así');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Crear'),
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
        SnackBar(content: Text('Ubicación "$name" creada.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo crear la ubicación: $e')),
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
            'No puedes eliminar "${location.name}": tiene $productCount '
            '${productCount == 1 ? 'producto asignado' : 'productos asignados'}. '
            'Reasígnalos primero.',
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
        title: const Text('¿Eliminar ubicación?'),
        content: Text('Se eliminará "${location.name}" del establecimiento.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await inventory.deleteLocation(location.id, restaurantId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ubicación "${location.name}" eliminada.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo eliminar: $e')),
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
        appBar: AppBar(title: const Text('Ubicaciones')),
        body: const EmptyState(
          icon: Icons.storefront_outlined,
          title: 'Selecciona un establecimiento',
          message:
              'Necesitas un establecimiento para gestionar sus ubicaciones.',
        ),
      );
    }

    final canManage = appConfig.canManageRestaurant(restaurant.id);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ubicaciones'),
        actions: [
          Consumer<InventoryManagementProvider>(
            builder: (context, inv, _) => inv.locations.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.qr_code_2_rounded),
                    tooltip: 'Imprimir QRs de ubicaciones',
                    onPressed: () =>
                        _printLocationQrs(inv.locations, restaurant.name),
                  )
                : const SizedBox.shrink(),
          ),
          if (canManage)
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: 'Nueva ubicación',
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
                                  const Text(
                                    'Dónde guardas cada producto',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Heladeras, freezers, depósitos y más. '
                                    'Así sabes dónde buscar cada artículo.',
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
                                label: const Text('Añadir sugeridas'),
                                onPressed: () =>
                                    _addSuggestedLocations(restaurant.id),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.add_rounded, size: 19),
                                label: const Text('Nueva'),
                                onPressed: () =>
                                    _showAddLocationDialog(restaurant.id),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      SectionHeader(
                        title: 'Ubicaciones',
                        subtitle: locations.isEmpty
                            ? 'Aún no hay ubicaciones registradas.'
                            : '${locations.length} ${locations.length == 1 ? 'ubicación disponible' : 'ubicaciones disponibles'}',
                      ),
                      if (locations.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: EmptyState(
                            icon: Icons.kitchen_outlined,
                            title: 'No hay heladeras ni ubicaciones',
                            message:
                                'Añade las ubicaciones sugeridas (Heladera, Freezer, '
                                'Depósito seco, Barra y Cocina) o crea las tuyas.',
                            action: canManage
                                ? ElevatedButton.icon(
                                    icon: const Icon(
                                        Icons.auto_awesome_outlined,
                                        size: 18),
                                    label: const Text(
                                        'Añadir ubicaciones sugeridas'),
                                    onPressed: () =>
                                        _addSuggestedLocations(restaurant.id),
                                  )
                                : null,
                          ),
                        )
                      else
                        ...locations.map((location) {
                          final productCount = inventory.inventoryItems
                              .where((i) => i.locationId == location.id)
                              .length;
                          final accent = _colorFor(location.name);

                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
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
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          productCount == 0
                                              ? 'Sin productos asignados'
                                              : '$productCount ${productCount == 1 ? 'producto' : 'productos'}',
                                          style: TextStyle(
                                              fontSize: 12, color: muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (canManage)
                                    IconButton(
                                      icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: AppColors.danger,
                                          size: 21),
                                      tooltip: 'Eliminar ubicación',
                                      onPressed: () => _deleteLocation(
                                        location,
                                        productCount,
                                        restaurant.id,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
