import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class OperationsHubScreen extends StatefulWidget {
  final int initialTab;

  const OperationsHubScreen({super.key, this.initialTab = 0});

  @override
  State<OperationsHubScreen> createState() => _OperationsHubScreenState();
}

class _OperationsHubScreenState extends State<OperationsHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Estado del conteo guiado (Stock-take)
  String? _stockTakeLocationId;
  final Map<String, TextEditingController> _countControllers = {};
  bool _savingStockTake = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 5,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 4),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAll());
  }

  @override
  void dispose() {
    _tabController.dispose();
    for (final c in _countControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadAll() async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final inv =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final resId = appConfig.selectedRestaurant?.id;
    if (resId == null) return;

    await Future.wait([
      inv.loadLocationsForRestaurant(resId),
      inv.loadTemperatureLogs(resId),
      inv.loadCleaningTasks(resId),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final restaurant = appConfig.selectedRestaurant;

    if (restaurant == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Operaciones')),
        body: const EmptyState(
          icon: Icons.storefront_outlined,
          title: 'Selecciona un establecimiento',
        ),
      );
    }

    final canAdjust = appConfig.canAdjustStock(restaurant.id);
    final canManage = appConfig.canManageRestaurant(restaurant.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('operations')),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(
                icon: const Icon(Icons.block_rounded, size: 18),
                text: context.tr('tab_86')),
            Tab(
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                text: context.tr('tab_count')),
            Tab(
                icon: const Icon(Icons.thermostat_outlined, size: 18),
                text: context.tr('tab_haccp')),
            Tab(
                icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                text: context.tr('tab_cleaning')),
            Tab(
                icon: const Icon(Icons.build_outlined, size: 18),
                text: context.tr('tab_equipment')),
          ],
        ),
      ),
      body: Consumer<InventoryManagementProvider>(
        builder: (context, inv, _) {
          return TabBarView(
            controller: _tabController,
            children: [
              _buildBoard86Tab(inv, restaurant, canAdjust),
              _buildStockTakeTab(inv, restaurant, canAdjust),
              _buildHaccpTab(inv, restaurant, canAdjust),
              _buildCleaningTab(inv, restaurant, canAdjust, canManage),
              _buildEquipmentTab(inv, restaurant, canAdjust),
            ],
          );
        },
      ),
    );
  }

  // ==================== TAB 1: TABLERO 86 ====================

  Widget _buildBoard86Tab(
    InventoryManagementProvider inv,
    Restaurant restaurant,
    bool canAdjust,
  ) {
    final items86 = inv.inventoryItems
        .where((i) => i.isOutOfService86 || i.quantity <= 0)
        .toList();
    final lowItems = inv.inventoryItems
        .where((i) =>
            !i.isOutOfService86 &&
            i.quantity > 0 &&
            i.quantity < i.minimumStockLevel)
        .toList();
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

    if (items86.isEmpty && lowItems.isEmpty) {
      return const EmptyState(
        icon: Icons.check_circle_outline_rounded,
        title: 'Servicio completo · Sin 86',
        message:
            'Todos los insumos y platos clave tienen stock disponible en cocina y barra.',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        if (items86.isNotEmpty) ...[
          SectionHeader(
            title: 'Agotados / 86 (${items86.length})',
            subtitle: 'No ofrecer en salón hasta reponer.',
          ),
          ...items86.map((item) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const TintedIcon(
                    icon: Icons.block_rounded,
                    color: AppColors.danger,
                  ),
                  title: Text(
                    item.productName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      'Stock: ${item.quantity} ${item.inventoryUnit}',
                      if (item.station != null) item.station!,
                    ].join(' · '),
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  trailing: canAdjust && item.isOutOfService86 && item.quantity > 0
                      ? TextButton(
                          onPressed: () => inv.toggleOutOfService86(
                            item: item,
                            restaurantId: restaurant.id,
                            is86: false,
                          ),
                          child: const Text('Quitar 86'),
                        )
                      : const StatusPill(label: '86', color: AppColors.danger),
                ),
              )),
          const SizedBox(height: 16),
        ],
        if (lowItems.isNotEmpty) ...[
          SectionHeader(
            title: 'Últimas unidades (${lowItems.length})',
            subtitle: 'Avisar a cocina o barra antes de tomar pedidos grandes.',
          ),
          ...lowItems.map((item) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const TintedIcon(
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.amber,
                  ),
                  title: Text(
                    item.productName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    'Quedan ${item.quantity} ${item.inventoryUnit} (mín ${item.minimumStockLevel})',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  trailing: canAdjust
                      ? OutlinedButton(
                          onPressed: () => inv.toggleOutOfService86(
                            item: item,
                            restaurantId: restaurant.id,
                            is86: true,
                          ),
                          child: const Text('Marcar 86'),
                        )
                      : null,
                ),
              )),
        ],
      ],
    );
  }

  // ==================== TAB 2: CONTEO GUIADO ====================

  Widget _buildStockTakeTab(
    InventoryManagementProvider inv,
    Restaurant restaurant,
    bool canAdjust,
  ) {
    final locations = inv.locations;
    final filtered = _stockTakeLocationId == null
        ? inv.inventoryItems
        : inv.inventoryItems
            .where((i) => i.locationId == _stockTakeLocationId)
            .toList();

    for (final item in filtered) {
      _countControllers.putIfAbsent(
        item.id,
        () => TextEditingController(
          text: item.quantity.truncateToDouble() == item.quantity
              ? item.quantity.toInt().toString()
              : item.quantity.toString(),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: DropdownButtonFormField<String?>(
            value: _stockTakeLocationId,
            decoration: const InputDecoration(
              labelText: 'Filtrar conteo por ubicación',
              prefixIcon: Icon(Icons.kitchen_outlined),
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Todo el establecimiento'),
              ),
              ...locations.map(
                (l) => DropdownMenuItem<String?>(
                  value: l.id,
                  child: Text(l.name),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _stockTakeLocationId = v),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const EmptyState(
                  icon: Icons.fact_check_outlined,
                  title: 'Sin productos en esta ubicación',
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final controller = _countControllers[item.id]!;
                    final typed =
                        FormValidators.parseLocalizedDouble(controller.text);
                    final diff = typed != null ? typed - item.quantity : 0.0;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.productName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Sistema: ${item.quantity} ${item.inventoryUnit}'
                                    '${item.subLocation != null ? ' · ${item.subLocation}' : ''}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.55),
                                    ),
                                  ),
                                  if (diff != 0)
                                    Text(
                                      'Diferencia: ${diff > 0 ? '+' : ''}${diff.toStringAsFixed(1)} ${item.inventoryUnit}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: diff > 0
                                            ? AppColors.forestMid
                                            : AppColors.danger,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 92,
                              child: TextField(
                                controller: controller,
                                enabled: canAdjust,
                                textAlign: TextAlign.center,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: InputDecoration(
                                  isDense: true,
                                  labelText: 'Real',
                                  suffixText: item.inventoryUnit.length <= 3
                                      ? item.inventoryUnit
                                      : null,
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (filtered.isNotEmpty && canAdjust)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: _savingStockTake
                    ? null
                    : () => _submitStockTake(inv, restaurant.id, filtered),
                icon: _savingStockTake
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_circle_outline_rounded),
                label: Text('Guardar conteo (${filtered.length} ítems)'),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _submitStockTake(
    InventoryManagementProvider inv,
    String restaurantId,
    List<InventoryItem> items,
  ) async {
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;
    final counts = <String, double>{};
    for (final item in items) {
      final parsed =
          FormValidators.parseLocalizedDouble(_countControllers[item.id]?.text);
      if (parsed != null) counts[item.id] = parsed;
    }

    setState(() => _savingStockTake = true);
    try {
      final count = await inv.applyStockTake(
        restaurantId: restaurantId,
        countedQuantities: counts,
        userEmail: user?.email ?? 'Desconocido',
        userId: user?.uid,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Conteo registrado para $count productos.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar conteo: $e')),
      );
    } finally {
      if (mounted) setState(() => _savingStockTake = false);
    }
  }

  // ==================== TAB 3: FRÍO HACCP ====================

  Widget _buildHaccpTab(
    InventoryManagementProvider inv,
    Restaurant restaurant,
    bool canAdjust,
  ) {
    final coldLocations =
        inv.locations.where((l) => l.isColdStorage).toList();
    final logs = inv.temperatureLogs;
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          children: [
            const Expanded(
              child: SectionHeader(
                title: 'Equipos de frío',
                subtitle: 'Control bromatológico (HACCP).',
              ),
            ),
            if (logs.isNotEmpty)
              OutlinedButton.icon(
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                label: const Text('PDF HACCP'),
                onPressed: () async {
                  final file = await PdfService.generateTemperatureHaccpPdf(
                    logs,
                    'Registro de Temperaturas HACCP',
                    restaurant.name,
                  );
                  await Printing.sharePdf(
                    bytes: await file.readAsBytes(),
                    filename: 'temperaturas_haccp.pdf',
                  );
                },
              ),
          ],
        ),
        if (coldLocations.isEmpty)
          const EmptyState(
            icon: Icons.ac_unit_rounded,
            title: 'No hay heladeras ni freezers registrados',
            message:
                'Crea una ubicación con "Heladera", "Freezer" o "Cámara" en Ajustes → Ubicaciones.',
          )
        else
          ...coldLocations.map((loc) {
            final last = loc.lastTempCelsius;
            final inRange = last == null ? true : loc.isTemperatureInRange(last);
            final accent = last == null
                ? AppColors.info
                : (inRange ? AppColors.forestMid : AppColors.danger);

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: TintedIcon(
                  icon: Icons.thermostat_outlined,
                  color: accent,
                ),
                title: Text(
                  loc.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Rango seguro: ${loc.minTempCelsius ?? '-'}°C a ${loc.maxTempCelsius ?? '-'}°C'
                  '${last != null ? '\nÚltima: ${last.toStringAsFixed(1)} °C (${DateFormat('dd/MM HH:mm').format(loc.lastTempAt!.toDate())})' : '\nSin registros aún'}',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                isThreeLine: true,
                trailing: canAdjust
                    ? ElevatedButton(
                        onPressed: () => _showRecordTempDialog(inv, loc),
                        child: const Text('Medir'),
                      )
                    : null,
              ),
            );
          }),
        if (logs.isNotEmpty) ...[
          const SizedBox(height: 16),
          const SectionHeader(title: 'Últimas mediciones'),
          ...logs.take(15).map((log) {
            final accent =
                log.isInRange ? AppColors.forestMid : AppColors.danger;
            return Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: StatusPill(
                  label: '${log.temperatureCelsius.toStringAsFixed(1)} °C',
                  color: accent,
                ),
                title: Text(
                  log.locationName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${log.recordedBy} · ${DateFormat('dd/MM HH:mm').format(log.timestamp.toDate())}'
                  '${log.notes != null ? ' · ${log.notes}' : ''}',
                  style: TextStyle(fontSize: 11.5, color: muted),
                ),
                trailing: log.isInRange
                    ? const Icon(Icons.check_circle_outline,
                        color: AppColors.forestMid, size: 18)
                    : const Icon(Icons.warning_amber_rounded,
                        color: AppColors.danger, size: 20),
              ),
            );
          }),
        ],
      ],
    );
  }

  Future<void> _showRecordTempDialog(
    InventoryManagementProvider inv,
    InventoryLocation location,
  ) async {
    final tempController = TextEditingController();
    final notesController = TextEditingController();
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Temperatura · ${location.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: tempController,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                  decimal: true, signed: true),
              decoration: InputDecoration(
                labelText: 'Temperatura (°C)',
                hintText:
                    'Rango: ${location.minTempCelsius ?? 0} a ${location.maxTempCelsius ?? 4} °C',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notesController,
              decoration:
                  const InputDecoration(labelText: 'Observación (opcional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Registrar'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final temp = FormValidators.parseLocalizedDouble(tempController.text);
      if (temp != null) {
        final log = await inv.recordTemperature(
          location: location,
          temperatureCelsius: temp,
          recordedBy: user?.name?.isNotEmpty == true
              ? user!.name!
              : (user?.email ?? 'Personal'),
          notes: notesController.text,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              log.isInRange
                  ? 'Temperatura ${temp.toStringAsFixed(1)} °C registrada (en rango).'
                  : 'ALERTA: ${temp.toStringAsFixed(1)} °C está FUERA DE RANGO en ${location.name}.',
            ),
          ),
        );
      }
    }
    tempController.dispose();
    notesController.dispose();
  }

  // ==================== TAB 4: LIMPIEZA / STEWARDING ====================

  Widget _buildCleaningTab(
    InventoryManagementProvider inv,
    Restaurant restaurant,
    bool canAdjust,
    bool canManage,
  ) {
    final tasks = inv.cleaningTasks;
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;
    final userName = user?.name?.isNotEmpty == true
        ? user!.name!
        : (user?.email ?? 'Personal');
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        if (canManage)
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                  label: const Text('Cargar sugeridas'),
                  onPressed: () async {
                    final added =
                        await inv.seedDefaultCleaningTasks(restaurant.id);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(added == 0
                            ? 'Las tareas sugeridas ya existen.'
                            : 'Se añadieron $added tareas de limpieza.'),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Nueva tarea'),
                  onPressed: () => _showAddCleaningDialog(inv, restaurant.id),
                ),
              ),
            ],
          ),
        const SizedBox(height: 12),
        if (tasks.isEmpty)
          const EmptyState(
            icon: Icons.cleaning_services_outlined,
            title: 'Sin checklist de limpieza',
            message:
                'Carga las tareas sugeridas de cocina/bacha o crea las de tu establecimiento.',
          )
        else
          ...tasks.map((task) {
            final done = task.isCompletedToday;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          icon: Icon(
                            done
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: done ? AppColors.forestMid : muted,
                          ),
                          onPressed: canAdjust
                              ? () => inv.completeCleaningTask(task, userName)
                              : null,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                task.title,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  decoration: done
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Wrap(
                                spacing: 6,
                                children: [
                                  StatusPill(
                                    label: task.zone,
                                    color: AppColors.info,
                                  ),
                                  StatusPill(
                                    label: HospitalityPresets
                                        .cleaningFrequencyLabel(task.frequency),
                                    color: AppColors.forestMid,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (canManage)
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded,
                                color: AppColors.danger, size: 20),
                            onPressed: () =>
                                inv.deleteCleaningTask(task.id, restaurant.id),
                          ),
                      ],
                    ),
                    if (task.chemicalNotes != null &&
                        task.chemicalNotes!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.amber.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Seguridad / Químico: ${task.chemicalNotes}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                    if (task.lastCompletedAt != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Último cumplimiento: ${task.lastCompletedBy ?? ''} · ${DateFormat('dd/MM HH:mm').format(task.lastCompletedAt!.toDate())}',
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> _showAddCleaningDialog(
    InventoryManagementProvider inv,
    String restaurantId,
  ) async {
    final titleCtrl = TextEditingController();
    final chemCtrl = TextEditingController();
    String zone = HospitalityPresets.stations.first;
    String freq = 'daily';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Nueva tarea de limpieza'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Tarea *'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: zone,
                  decoration: const InputDecoration(labelText: 'Sector / Zona'),
                  items: HospitalityPresets.stations
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) => setLocal(() => zone = v ?? zone),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: freq,
                  decoration: const InputDecoration(labelText: 'Frecuencia'),
                  items: const [
                    DropdownMenuItem(value: 'shift', child: Text('Por turno')),
                    DropdownMenuItem(value: 'daily', child: Text('Diario')),
                    DropdownMenuItem(value: 'weekly', child: Text('Semanal')),
                  ],
                  onChanged: (v) => setLocal(() => freq = v ?? freq),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: chemCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Químico / Dilución / Seguridad',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () {
                if (titleCtrl.text.trim().isNotEmpty) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Crear'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      await inv.saveCleaningTask(CleaningTask(
        id: const Uuid().v4(),
        title: titleCtrl.text.trim(),
        zone: zone,
        frequency: freq,
        chemicalNotes:
            chemCtrl.text.trim().isNotEmpty ? chemCtrl.text.trim() : null,
        restaurantId: restaurantId,
      ));
    }
    titleCtrl.dispose();
    chemCtrl.dispose();
  }

  // ==================== TAB 5: EQUIPOS Y UTENSILIOS ====================

  Widget _buildEquipmentTab(
    InventoryManagementProvider inv,
    Restaurant restaurant,
    bool canAdjust,
  ) {
    final assets = inv.inventoryItems.where((i) => i.isAsset).toList()
      ..sort((a, b) {
        final aMaint = a.equipmentStatus == EquipmentStatus.maintenance ? 0 : 1;
        final bMaint = b.equipmentStatus == EquipmentStatus.maintenance ? 0 : 1;
        return aMaint.compareTo(bMaint);
      });
    final locNames = {for (final l in inv.locations) l.id: l.name};
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

    if (assets.isEmpty) {
      return const EmptyState(
        icon: Icons.build_outlined,
        title: 'Sin utensilios ni equipamiento',
        message:
            'Al crear un artículo, elige tipo "Utensilio / Vajilla" o "Equipamiento" para rastrear ollas, placas GN, batidoras y hornos.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: assets.length,
      itemBuilder: (context, index) {
        final item = assets[index];
        final status = item.equipmentStatus ?? EquipmentStatus.available;
        final color = status == EquipmentStatus.maintenance ||
                status == EquipmentStatus.retired
            ? AppColors.danger
            : status == EquipmentStatus.inUse
                ? AppColors.amber
                : AppColors.forestMid;

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    TintedIcon(
                      icon: item.itemType == ItemType.equipment
                          ? Icons.precision_manufacturing_outlined
                          : Icons.soup_kitchen_outlined,
                      color: color,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.productName,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              if (locNames[item.locationId] != null)
                                locNames[item.locationId]!,
                              if (item.subLocation != null &&
                                  item.subLocation!.isNotEmpty)
                                item.subLocation!,
                              if (item.station != null &&
                                  item.station!.isNotEmpty)
                                item.station!,
                            ].join(' · '),
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                    StatusPill(
                      label: HospitalityPresets.equipmentStatusLabel(status),
                      color: color,
                    ),
                  ],
                ),
                if (item.technicalNotes != null &&
                    item.technicalNotes!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    item.technicalNotes!,
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
                if (canAdjust) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                          label: const Text('Prestar / Mover'),
                          onPressed: () =>
                              _showTransferDialog(inv, item, restaurant.id),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: Icon(
                            status == EquipmentStatus.maintenance
                                ? Icons.check_circle_outline
                                : Icons.build_circle_outlined,
                            size: 17,
                          ),
                          label: Text(
                            status == EquipmentStatus.maintenance
                                ? 'Marcar OK'
                                : 'Reportar falla',
                          ),
                          onPressed: () =>
                              _showStatusDialog(inv, item, restaurant.id),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showTransferDialog(
    InventoryManagementProvider inv,
    InventoryItem item,
    String restaurantId,
  ) async {
    String? toLocId = item.locationId;
    String? toStation = item.station;
    final subCtrl = TextEditingController(text: item.subLocation ?? '');
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Trasladar · ${item.productName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String?>(
                  value: inv.locations.any((l) => l.id == toLocId)
                      ? toLocId
                      : null,
                  decoration: const InputDecoration(labelText: 'Nueva ubicación'),
                  items: inv.locations
                      .map((l) =>
                          DropdownMenuItem(value: l.id, child: Text(l.name)))
                      .toList(),
                  onChanged: (v) => setLocal(() => toLocId = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: subCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Estante / Mesada / Sector exacto',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  value: HospitalityPresets.stations.contains(toStation)
                      ? toStation
                      : null,
                  decoration:
                      const InputDecoration(labelText: 'Estación destino'),
                  items: HospitalityPresets.stations
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) => setLocal(() => toStation = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Confirmar traslado')),
          ],
        ),
      ),
    );

    if (ok == true) {
      String? locName;
      for (final l in inv.locations) {
        if (l.id == toLocId) locName = l.name;
      }
      await inv.transferItem(
        item: item,
        restaurantId: restaurantId,
        toLocationId: toLocId,
        toLocationName: locName,
        toSubLocation: subCtrl.text.trim(),
        toStation: toStation,
        newStatus: EquipmentStatus.inUse,
        userEmail: user?.email ?? 'Desconocido',
        userId: user?.uid,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Traslado registrado en el historial.')),
        );
      }
    }
    subCtrl.dispose();
  }

  Future<void> _showStatusDialog(
    InventoryManagementProvider inv,
    InventoryItem item,
    String restaurantId,
  ) async {
    final isCurrentlyMaint =
        item.equipmentStatus == EquipmentStatus.maintenance;
    EquipmentStatus nextStatus = isCurrentlyMaint
        ? EquipmentStatus.available
        : EquipmentStatus.maintenance;
    final notesCtrl = TextEditingController();
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Estado · ${item.productName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<EquipmentStatus>(
                value: nextStatus,
                decoration: const InputDecoration(labelText: 'Nuevo estado'),
                items: EquipmentStatus.values
                    .map((s) => DropdownMenuItem(
                          value: s,
                          child: Text(
                              HospitalityPresets.equipmentStatusLabel(s)),
                        ))
                    .toList(),
                onChanged: (v) => setLocal(() => nextStatus = v ?? nextStatus),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Detalle técnico / falla',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Guardar')),
          ],
        ),
      ),
    );

    if (ok == true) {
      await inv.updateEquipmentStatus(
        item: item,
        restaurantId: restaurantId,
        status: nextStatus,
        userEmail: user?.email ?? 'Desconocido',
        userId: user?.uid,
        issueNotes: notesCtrl.text,
      );
    }
    notesCtrl.dispose();
  }
}
