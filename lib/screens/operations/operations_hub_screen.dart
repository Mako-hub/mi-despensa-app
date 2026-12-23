import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/date_ranges.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';
import 'package:mi_despensa_app/widgets/operations_actions.dart';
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

  OperationsActions get _actions => OperationsActions(
      context.read<AppConfigProvider>().selectedRestaurant?.id ?? '');

  /// PDF de temperaturas del período que elija el usuario.
  Future<void> _shareTemperatures() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: DateTimeRange(
          start: DateTime(now.year, now.month, now.day - 29), end: now),
    );
    if (picked == null || !mounted) return;
    await _actions.shareTemperatures(context, fullDays(picked));
  }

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
        appBar: AppBar(title: Text(context.tr('operations'))),
        body: EmptyState(
          icon: Icons.storefront_outlined,
          title: context.tr('select_restaurant_title'),
        ),
      );
    }

    final canAdjust = appConfig.canAdjustStock(restaurant.id);
    final canManage = appConfig.canManageRestaurant(restaurant.id);
    const tabSpecs = <(IconData, String)>[
      (Icons.block_rounded, 'tab_86'),
      (Icons.fact_check_outlined, 'tab_count'),
      (Icons.thermostat_outlined, 'tab_haccp'),
      (Icons.cleaning_services_outlined, 'tab_cleaning'),
      (Icons.build_outlined, 'tab_equipment'),
    ];

    final body = Consumer<InventoryManagementProvider>(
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
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('operations')),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            for (final spec in tabSpecs)
              Tab(
                icon: Icon(spec.$1, size: 18),
                text: context.tr(spec.$2),
              ),
          ],
        ),
      ),
      body: body,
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
    final lang = context.langCode;

    if (items86.isEmpty && lowItems.isEmpty) {
      return EmptyState(
        icon: Icons.check_circle_outline_rounded,
        title: context.tr('service_ok_title'),
        message: context.tr('service_ok_msg'),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        if (items86.isNotEmpty) ...[
          SectionHeader(
            title: context.tr('out_86_section', {'count': items86.length}),
            subtitle: context.tr('out_86_subtitle'),
          ),
          ...[
            for (int i = 0; i < items86.length; i += 2)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Card(
                        margin: EdgeInsets.zero,
                        child: ListTile(
                          leading: const TintedIcon(
                            icon: Icons.block_rounded,
                            color: AppColors.danger,
                          ),
                          title: Text(
                            items86[i].productName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            [
                              context.tr('stock_prefix', {
                                'qty': items86[i].quantity,
                                'unit': items86[i].inventoryUnit
                              }),
                              if (items86[i].station != null)
                                HospitalityPresets.stationLabel(
                                    items86[i].station!, lang),
                            ].join(' · '),
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                          trailing: canAdjust &&
                                  items86[i].isOutOfService86 &&
                                  items86[i].quantity > 0
                              ? TextButton(
                                  onPressed: () => inv.toggleOutOfService86(
                                    item: items86[i],
                                    restaurantId: restaurant.id,
                                    is86: false,
                                  ),
                                  child: Text(context.tr('remove_86_btn')),
                                )
                              : const StatusPill(
                                  label: '86', color: AppColors.danger),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (i + 1 < items86.length)
                      Expanded(
                        child: Card(
                          margin: EdgeInsets.zero,
                          child: ListTile(
                            leading: const TintedIcon(
                              icon: Icons.block_rounded,
                              color: AppColors.danger,
                            ),
                            title: Text(
                              items86[i + 1].productName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              [
                                context.tr('stock_prefix', {
                                  'qty': items86[i + 1].quantity,
                                  'unit': items86[i + 1].inventoryUnit
                                }),
                                if (items86[i + 1].station != null)
                                  HospitalityPresets.stationLabel(
                                      items86[i + 1].station!, lang),
                              ].join(' · '),
                              style: TextStyle(fontSize: 12, color: muted),
                            ),
                            trailing: canAdjust &&
                                    items86[i + 1].isOutOfService86 &&
                                    items86[i + 1].quantity > 0
                                ? TextButton(
                                    onPressed: () => inv.toggleOutOfService86(
                                      item: items86[i + 1],
                                      restaurantId: restaurant.id,
                                      is86: false,
                                    ),
                                    child: Text(context.tr('remove_86_btn')),
                                  )
                                : const StatusPill(
                                    label: '86', color: AppColors.danger),
                          ),
                        ),
                      )
                    else
                      const Expanded(child: SizedBox()),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 16),
        ],
        if (lowItems.isNotEmpty) ...[
          SectionHeader(
            title: context.tr('low_units_section', {'count': lowItems.length}),
            subtitle: context.tr('low_units_subtitle'),
          ),
          ...[
            for (int i = 0; i < lowItems.length; i += 2)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Card(
                        margin: EdgeInsets.zero,
                        child: ListTile(
                          leading: const TintedIcon(
                            icon: Icons.warning_amber_rounded,
                            color: AppColors.amber,
                          ),
                          title: Text(
                            lowItems[i].productName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            context.tr('remaining_stock_line', {
                              'qty': lowItems[i].quantity,
                              'unit': lowItems[i].inventoryUnit,
                              'min': lowItems[i].minimumStockLevel,
                            }),
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                          trailing: canAdjust
                              ? OutlinedButton(
                                  onPressed: () => inv.toggleOutOfService86(
                                    item: lowItems[i],
                                    restaurantId: restaurant.id,
                                    is86: true,
                                  ),
                                  child: Text(context.tr('mark_86_btn')),
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (i + 1 < lowItems.length)
                      Expanded(
                        child: Card(
                          margin: EdgeInsets.zero,
                          child: ListTile(
                            leading: const TintedIcon(
                              icon: Icons.warning_amber_rounded,
                              color: AppColors.amber,
                            ),
                            title: Text(
                              lowItems[i + 1].productName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              context.tr('remaining_stock_line', {
                                'qty': lowItems[i + 1].quantity,
                                'unit': lowItems[i + 1].inventoryUnit,
                                'min': lowItems[i + 1].minimumStockLevel,
                              }),
                              style: TextStyle(fontSize: 12, color: muted),
                            ),
                            trailing: canAdjust
                                ? OutlinedButton(
                                    onPressed: () => inv.toggleOutOfService86(
                                      item: lowItems[i + 1],
                                      restaurantId: restaurant.id,
                                      is86: true,
                                    ),
                                    child: Text(context.tr('mark_86_btn')),
                                  )
                                : null,
                          ),
                        ),
                      )
                    else
                      const Expanded(child: SizedBox()),
                  ],
                ),
              ),
          ],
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
      _countControllers.putIfAbsent(item.id, TextEditingController.new);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: DropdownButtonFormField<String?>(
            value: _stockTakeLocationId,
            decoration: InputDecoration(
              labelText: context.tr('filter_count_by_location'),
              prefixIcon: const Icon(Icons.kitchen_outlined),
            ),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(context.tr('whole_restaurant')),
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
              ? EmptyState(
                  icon: Icons.fact_check_outlined,
                  title: context.tr('no_products_in_location'),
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
                                    '${context.tr('system_stock_line', {
                                          'qty': item.quantity,
                                          'unit': item.inventoryUnit,
                                        })}${item.subLocation != null ? ' · ${item.subLocation}' : ''}',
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
                                      context.tr('count_diff_line', {
                                        'diff':
                                            '${diff > 0 ? '+' : ''}${diff.toStringAsFixed(1)}',
                                        'unit': item.inventoryUnit,
                                      }),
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
                                  labelText: context.tr('real_qty_label'),
                                  // El stock vigente va como guía y no como
                                  // texto: guardarlo pisaría cambios ajenos.
                                  hintText: InventoryItemActions.formatQuantity(
                                      item.quantity),
                                  floatingLabelBehavior:
                                      FloatingLabelBehavior.always,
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
                onPressed:
                    _savingStockTake ? null : () => _submitStockTake(filtered),
                icon: _savingStockTake
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_circle_outline_rounded),
                label: Text(
                    context.tr('save_count_btn', {'count': filtered.length})),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _submitStockTake(List<InventoryItem> items) async {
    // Vacío (null) confirma el stock vigente sin escribirlo.
    final counts = <String, double?>{};
    for (final item in items) {
      final text = _countControllers[item.id]?.text.trim() ?? '';
      final parsed = FormValidators.parseLocalizedDouble(text);
      if (text.isEmpty || parsed != null) counts[item.id] = parsed;
    }

    setState(() => _savingStockTake = true);
    final saved = await _actions.saveCount(context, counts);
    if (!mounted) return;
    setState(() => _savingStockTake = false);
    if (!saved) return;
    for (final id in counts.keys) {
      _countControllers[id]?.clear();
    }
  }

  // ==================== TAB 3: FRÍO HACCP ====================

  Widget _buildHaccpTab(
    InventoryManagementProvider inv,
    Restaurant restaurant,
    bool canAdjust,
  ) {
    final coldLocations = inv.locations.where((l) => l.isColdStorage).toList();
    final logs = inv.temperatureLogs;
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);
    final lang = context.langCode;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: SectionHeader(
                title: context.tr('cold_equipment_title'),
                subtitle: context.tr('cold_equipment_subtitle'),
              ),
            ),
            if (logs.isNotEmpty)
              OutlinedButton.icon(
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                label: Text(context.tr('pdf_haccp_btn')),
                onPressed: _shareTemperatures,
              ),
          ],
        ),
        if (coldLocations.isEmpty)
          EmptyState(
            icon: Icons.ac_unit_rounded,
            title: context.tr('no_cold_units_title'),
            message: context.tr('no_cold_units_msg'),
          )
        else
          ...coldLocations.map((loc) {
            final last = loc.lastTempCelsius;
            final inRange =
                last == null ? true : loc.isTemperatureInRange(last);
            final accent = last == null
                ? AppColors.info
                : (inRange ? AppColors.forestMid : AppColors.danger);

            final safeLine = context.tr('safe_range_line', {
              'min': loc.minTempCelsius ?? '-',
              'max': loc.maxTempCelsius ?? '-',
            });
            final lastLine = last != null
                ? context.tr('last_temp_line', {
                    'temp': last.toStringAsFixed(1),
                    'date': DateFormat.Md(lang)
                        .add_Hm()
                        .format(loc.lastTempAt!.toDate()),
                  })
                : context.tr('no_records_yet');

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
                  '$safeLine\n$lastLine',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                isThreeLine: true,
                trailing: canAdjust
                    ? ElevatedButton(
                        onPressed: () => _actions.measure(context, loc),
                        child: Text(context.tr('measure_btn')),
                      )
                    : null,
              ),
            );
          }),
        if (logs.isNotEmpty) ...[
          const SizedBox(height: 16),
          SectionHeader(title: context.tr('last_measurements')),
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
                  '${log.recordedBy} · ${DateFormat.Md(lang).add_Hm().format(log.timestamp.toDate())}'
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

  // ==================== TAB 4: LIMPIEZA / STEWARDING ====================

  Widget _buildCleaningTab(
    InventoryManagementProvider inv,
    Restaurant restaurant,
    bool canAdjust,
    bool canManage,
  ) {
    final tasks = inv.cleaningTasks;
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);
    final lang = context.langCode;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        if (canManage)
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                  label: Text(context.tr('load_suggested_tasks')),
                  onPressed: () => _actions.loadSuggestedTasks(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(context.tr('new_task_btn')),
                  onPressed: () => _actions.addCleaningTask(context),
                ),
              ),
            ],
          ),
        const SizedBox(height: 12),
        if (tasks.isEmpty)
          EmptyState(
            icon: Icons.cleaning_services_outlined,
            title: context.tr('no_cleaning_tasks_title'),
            message: context.tr('no_cleaning_tasks_msg'),
          )
        else
          ...tasks.map((task) {
            final done = task.isDoneAt(DateTime.now());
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
                              ? () => _actions.completeTask(context, task)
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
                                  decoration:
                                      done ? TextDecoration.lineThrough : null,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Wrap(
                                spacing: 6,
                                children: [
                                  StatusPill(
                                    label: HospitalityPresets.stationLabel(
                                        task.zone, lang),
                                    color: AppColors.info,
                                  ),
                                  StatusPill(
                                    label: HospitalityPresets
                                        .cleaningFrequencyLabel(
                                            task.frequency, lang),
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
                            onPressed: () => _actions.deleteTask(context, task),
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
                          context.tr('chemical_notes_line',
                              {'notes': task.chemicalNotes}),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                    if (task.lastCompletedAt != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        context.tr('last_completed_line', {
                          'user': task.lastCompletedBy ?? '',
                          'date': DateFormat.Md(lang)
                              .add_Hm()
                              .format(task.lastCompletedAt!.toDate()),
                        }),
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
    final lang = context.langCode;

    if (assets.isEmpty) {
      return EmptyState(
        icon: Icons.build_outlined,
        title: context.tr('no_equipment_title'),
        message: context.tr('no_equipment_msg'),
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
                                HospitalityPresets.stationLabel(
                                    item.station!, lang),
                            ].join(' · '),
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                    StatusPill(
                      label:
                          HospitalityPresets.equipmentStatusLabel(status, lang),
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
                          label: Text(context.tr('transfer_move_btn')),
                          onPressed: () =>
                              _actions.transfer(this.context, item),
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
                                ? context.tr('mark_ok_btn')
                                : context.tr('report_issue_btn'),
                          ),
                          onPressed: () =>
                              _actions.changeStatus(this.context, item),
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
}
