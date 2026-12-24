import 'dart:async';

import 'package:flutter/material.dart';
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

/// Acciones de Operaciones, compartidas por Android y la consola web.
///
/// El [BuildContext] que reciben debe ser el de la pantalla: el de una fila
/// puede desaparecer antes del aviso.
class OperationsActions {
  final String restaurantId;

  const OperationsActions(this.restaurantId);

  /// Cuánto se espera al servidor antes de avisar que no hay conexión.
  static const _slowAfter = Duration(seconds: 3);

  /// Ejecuta [task] y avisa lo que devuelva, o el error. Sin conexión lo
  /// guardado queda en cola: con [pendingKey] se avisa, o lo repetirían.
  Future<bool> run(
    BuildContext context,
    Future<String?> Function() task, {
    String errorKey = 'error_with_detail',
    String? pendingKey,
  }) async {
    // Se toman antes: el aviso debe salir aunque se haya cambiado de pestaña.
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    void notify(String message) =>
        messenger.showSnackBar(SnackBar(content: Text(message)));
    final slow = pendingKey == null
        ? null
        : Timer(
            _slowAfter, () => notify(AppStrings.translate(lang, pendingKey)));
    try {
      final message = await task();
      if (message != null) notify(message);
      return true;
    } catch (e) {
      notify(AppStrings.translate(lang, errorKey, {'error': e}));
      return false;
    } finally {
      slow?.cancel();
    }
  }

  String staffName(BuildContext context) {
    final user = context.read<AppConfigProvider>().currentUser;
    final name = user?.name ?? '';
    return name.isNotEmpty
        ? name
        : user?.email ?? context.trRead('staff_fallback');
  }

  // --- Conteo ---

  /// Guarda el conteo; un valor null confirma el stock vigente.
  Future<bool> saveCount(BuildContext context, Map<String, double> counts) {
    final user = context.read<AppConfigProvider>().currentUser;
    final inventory = context.read<InventoryManagementProvider>();
    final lang = context.langCodeRead;
    return run(context, () async {
      final count = await inventory.applyStockTake(
        restaurantId: restaurantId,
        countedQuantities: counts,
        userEmail: user?.email ?? AppStrings.translate(lang, 'unknown'),
        userId: user?.uid,
      );
      return AppStrings.translate(lang, 'count_saved_msg', {'count': count});
    }, errorKey: 'count_save_error');
  }

  // --- Frío ---

  /// Pide una temperatura y la registra. Devuelve si quedó guardada.
  Future<bool> measure(BuildContext context, InventoryLocation location) async {
    final measure = await showDialog<_Measure>(
      context: context,
      builder: (_) => _MeasureDialog(location: location),
    );
    if (measure == null || !context.mounted) return false;
    final inventory = context.read<InventoryManagementProvider>();
    final lang = context.langCodeRead;
    final staff = staffName(context);
    return run(context, () async {
      final log = await inventory.recordTemperature(
        location: location,
        temperatureCelsius: measure.celsius,
        recordedBy: staff,
        notes: measure.notes,
      );
      return AppStrings.translate(
        lang,
        log.isInRange ? 'temp_in_range_msg' : 'temp_out_range_msg',
        {
          'temp': measure.celsius.toStringAsFixed(1),
          'name': location.name,
        },
      );
    });
  }

  /// PDF con todas las mediciones de [range].
  Future<void> shareTemperatures(BuildContext context, DateTimeRange range) {
    final inventory = context.read<InventoryManagementProvider>();
    final lang = context.langCodeRead;
    final restaurant =
        context.read<AppConfigProvider>().selectedRestaurant?.name ??
            AppStrings.translate(lang, 'app_name');
    return run(context, () async {
      final logs = await inventory.temperatureLogsBetween(
          restaurantId, range.start, range.end);
      if (logs.isEmpty) {
        return AppStrings.translate(lang, 'temperatures_empty_range');
      }
      final bytes = await PdfService.generateTemperatureHaccpPdf(
        logs,
        AppStrings.translate(lang, 'pdf_haccp_title'),
        restaurant,
        lang: lang,
        range: range,
      );
      await Printing.sharePdf(bytes: bytes, filename: 'temperaturas_haccp.pdf');
      return null;
    }, errorKey: 'pdf_error');
  }

  // --- Limpieza ---

  Future<void> loadSuggestedTasks(BuildContext context) {
    final inventory = context.read<InventoryManagementProvider>();
    final lang = context.langCodeRead;
    return run(context, () async {
      final added =
          await inventory.seedDefaultCleaningTasks(restaurantId, lang: lang);
      return added == 0
          ? AppStrings.translate(lang, 'suggested_tasks_exist')
          : AppStrings.translate(
              lang, 'suggested_tasks_added', {'count': added});
    });
  }

  Future<void> addCleaningTask(BuildContext context) async {
    final task = await showDialog<CleaningTask>(
      context: context,
      builder: (_) => _CleaningTaskDialog(restaurantId: restaurantId),
    );
    if (task == null || !context.mounted) return;
    final inventory = context.read<InventoryManagementProvider>();
    await run(context, () async {
      await inventory.saveCleaningTask(task);
      return null;
    });
  }

  Future<void> completeTask(BuildContext context, CleaningTask task) {
    final inventory = context.read<InventoryManagementProvider>();
    final staff = staffName(context);
    final user = context.read<AppConfigProvider>().currentUser;
    return run(context, () async {
      await inventory.completeCleaningTask(task, staff,
          userEmail: user?.email, userId: user?.uid);
      return null;
    });
  }

  Future<void> deleteTask(BuildContext context, CleaningTask task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('delete_task_title')),
        content: Text(ctx.tr('delete_task_msg', {'name': task.title})),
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
    if (confirmed != true || !context.mounted) return;
    final inventory = context.read<InventoryManagementProvider>();
    await run(context, () async {
      await inventory.deleteCleaningTask(task.id, restaurantId);
      return null;
    });
  }

  // --- Equipos ---

  Future<void> transfer(BuildContext context, InventoryItem item) async {
    final inventory = context.read<InventoryManagementProvider>();
    final locations = inventory.locations;
    final target = await showDialog<_Transfer>(
      context: context,
      builder: (_) => _TransferDialog(item: item, locations: locations),
    );
    if (target == null || !context.mounted) return;
    final user = context.read<AppConfigProvider>().currentUser;
    final lang = context.langCodeRead;
    await run(context, () async {
      await inventory.transferItem(
        item: item,
        restaurantId: restaurantId,
        toLocationId: target.locationId,
        toLocationName: locations
            .where((location) => location.id == target.locationId)
            .firstOrNull
            ?.name,
        toSubLocation: target.subLocation,
        toStation: target.station,
        // Llevar un equipo al taller no lo da por reparado.
        newStatus: item.equipmentStatus == EquipmentStatus.maintenance
            ? null
            : EquipmentStatus.inUse,
        userEmail: user?.email ?? AppStrings.translate(lang, 'unknown'),
        userId: user?.uid,
      );
      return AppStrings.translate(lang, 'transfer_recorded_msg');
    });
  }

  Future<void> changeStatus(BuildContext context, InventoryItem item) async {
    final change = await showDialog<_StatusChange>(
      context: context,
      builder: (_) => _StatusDialog(item: item),
    );
    if (change == null || !context.mounted) return;
    final inventory = context.read<InventoryManagementProvider>();
    final user = context.read<AppConfigProvider>().currentUser;
    final fallback = context.trRead('unknown');
    await run(context, () async {
      await inventory.updateEquipmentStatus(
        item: item,
        restaurantId: restaurantId,
        status: change.status,
        userEmail: user?.email ?? fallback,
        userId: user?.uid,
        issueNotes: change.notes,
      );
      return null;
    });
  }
}

// Los diálogos son dueños de sus campos de texto: se liberan recién cuando
// terminaron de cerrarse, no durante la animación.

/// Diálogo con campos, cancelar y confirmar.
Widget operationDialog(
  BuildContext context, {
  required String title,
  required List<Widget> fields,
  required String confirmLabel,
  required VoidCallback? onConfirm,
}) =>
    AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, field) in fields.indexed) ...[
                if (index > 0) const SizedBox(height: 12),
                field,
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('cancel')),
        ),
        ElevatedButton(onPressed: onConfirm, child: Text(confirmLabel)),
      ],
    );

typedef _Measure = ({double celsius, String notes});

class _MeasureDialog extends StatefulWidget {
  final InventoryLocation location;

  const _MeasureDialog({required this.location});

  @override
  State<_MeasureDialog> createState() => _MeasureDialogState();
}

class _MeasureDialogState extends State<_MeasureDialog> {
  final _temperature = TextEditingController();
  final _notes = TextEditingController();
  bool _invalid = false;

  @override
  void dispose() {
    _temperature.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _submit() {
    final celsius = FormValidators.parseLocalizedDouble(_temperature.text);
    if (celsius == null) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.pop<_Measure>(context, (celsius: celsius, notes: _notes.text));
  }

  @override
  Widget build(BuildContext context) => operationDialog(
        context,
        title: context
            .tr('temperature_modal_title', {'name': widget.location.name}),
        fields: [
          TextField(
            controller: _temperature,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(
                decimal: true, signed: true),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: context.tr('temperature_celsius_label'),
              helperText: context.tr('range_hint', {
                'min': widget.location.minTempCelsius ?? '-',
                'max': widget.location.maxTempCelsius ?? '-',
              }),
              errorText: _invalid ? context.tr('invalid_number') : null,
            ),
          ),
          TextField(
            controller: _notes,
            onSubmitted: (_) => _submit(),
            decoration:
                InputDecoration(labelText: context.tr('observation_optional')),
          ),
        ],
        confirmLabel: context.tr('register_btn'),
        onConfirm: _submit,
      );
}

class _CleaningTaskDialog extends StatefulWidget {
  final String restaurantId;

  const _CleaningTaskDialog({required this.restaurantId});

  @override
  State<_CleaningTaskDialog> createState() => _CleaningTaskDialogState();
}

class _CleaningTaskDialogState extends State<_CleaningTaskDialog> {
  final _title = TextEditingController();
  final _chemicals = TextEditingController();
  String _zone = HospitalityPresets.stations.first;
  String _frequency = 'daily';

  @override
  void dispose() {
    _title.dispose();
    _chemicals.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _title.text.trim();
    final chemicals = _chemicals.text.trim();
    if (title.isEmpty) return;
    Navigator.pop(
      context,
      CleaningTask(
        id: const Uuid().v4(),
        title: title,
        zone: _zone,
        frequency: _frequency,
        chemicalNotes: chemicals.isEmpty ? null : chemicals,
        restaurantId: widget.restaurantId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.langCode;
    return operationDialog(
      context,
      title: context.tr('new_cleaning_task_title'),
      fields: [
        TextField(
          controller: _title,
          autofocus: true,
          decoration:
              InputDecoration(labelText: context.tr('task_required_label')),
        ),
        DropdownButtonFormField<String>(
          value: _zone,
          isExpanded: true,
          decoration: InputDecoration(labelText: context.tr('zone_label')),
          items: [
            for (final station in HospitalityPresets.stations)
              DropdownMenuItem(
                value: station,
                child: Text(HospitalityPresets.stationLabel(station, lang)),
              ),
          ],
          onChanged: (zone) => setState(() => _zone = zone ?? _zone),
        ),
        DropdownButtonFormField<String>(
          value: _frequency,
          isExpanded: true,
          decoration: InputDecoration(labelText: context.tr('frequency_label')),
          items: [
            for (final frequency in HospitalityPresets.cleaningFrequencies)
              DropdownMenuItem(
                value: frequency,
                child: Text(
                    HospitalityPresets.cleaningFrequencyLabel(frequency, lang)),
              ),
          ],
          onChanged: (frequency) =>
              setState(() => _frequency = frequency ?? _frequency),
        ),
        TextField(
          controller: _chemicals,
          maxLines: 2,
          decoration:
              InputDecoration(labelText: context.tr('chemical_safety_field')),
        ),
      ],
      confirmLabel: context.tr('create'),
      onConfirm: _submit,
    );
  }
}

typedef _Transfer = ({
  String? locationId,
  String subLocation,
  String? station,
});

class _TransferDialog extends StatefulWidget {
  final InventoryItem item;
  final List<InventoryLocation> locations;

  const _TransferDialog({required this.item, required this.locations});

  @override
  State<_TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<_TransferDialog> {
  late final _subLocation =
      TextEditingController(text: widget.item.subLocation ?? '');
  late String? _locationId = widget.item.locationId;
  late String? _station = widget.item.station;

  @override
  void dispose() {
    _subLocation.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop<_Transfer>(context, (
        locationId: _locationId,
        subLocation: _subLocation.text.trim(),
        station: _station,
      ));

  @override
  Widget build(BuildContext context) {
    const stations = HospitalityPresets.stations;
    return operationDialog(
      context,
      title: context.tr('transfer_title', {'name': widget.item.productName}),
      fields: [
        DropdownButtonFormField<String>(
          value: widget.locations.any((location) => location.id == _locationId)
              ? _locationId
              : null,
          isExpanded: true,
          decoration:
              InputDecoration(labelText: context.tr('new_location_label')),
          items: [
            for (final location in widget.locations)
              DropdownMenuItem(value: location.id, child: Text(location.name)),
          ],
          onChanged: (id) => setState(() => _locationId = id),
        ),
        TextField(
          controller: _subLocation,
          decoration: InputDecoration(
              labelText: context.tr('sub_location_transfer_label')),
        ),
        DropdownButtonFormField<String>(
          value: stations.contains(_station) ? _station : null,
          isExpanded: true,
          decoration: InputDecoration(
              labelText: context.tr('destination_station_label')),
          items: [
            for (final station in stations)
              DropdownMenuItem(
                value: station,
                child: Text(
                    HospitalityPresets.stationLabel(station, context.langCode)),
              ),
          ],
          onChanged: (station) => setState(() => _station = station),
        ),
      ],
      confirmLabel: context.tr('confirm_transfer_btn'),
      onConfirm: _submit,
    );
  }
}

typedef _StatusChange = ({EquipmentStatus status, String notes});

class _StatusDialog extends StatefulWidget {
  final InventoryItem item;

  const _StatusDialog({required this.item});

  @override
  State<_StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends State<_StatusDialog> {
  final _notes = TextEditingController();
  late EquipmentStatus _status =
      widget.item.equipmentStatus == EquipmentStatus.maintenance
          ? EquipmentStatus.available
          : EquipmentStatus.maintenance;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => operationDialog(
        context,
        title: context
            .tr('equipment_status_title', {'name': widget.item.productName}),
        fields: [
          DropdownButtonFormField<EquipmentStatus>(
            value: _status,
            isExpanded: true,
            decoration:
                InputDecoration(labelText: context.tr('new_status_label')),
            items: [
              for (final status in EquipmentStatus.values)
                DropdownMenuItem(
                  value: status,
                  child: Text(HospitalityPresets.equipmentStatusLabel(
                      status, context.langCode)),
                ),
            ],
            onChanged: (status) => setState(() => _status = status ?? _status),
          ),
          TextField(
            controller: _notes,
            maxLines: 2,
            decoration:
                InputDecoration(labelText: context.tr('technical_issue_label')),
          ),
        ],
        confirmLabel: context.tr('save'),
        onConfirm: () => Navigator.pop<_StatusChange>(
            context, (status: _status, notes: _notes.text)),
      );
}
