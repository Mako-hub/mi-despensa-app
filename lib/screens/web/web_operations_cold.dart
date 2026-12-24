import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/utils/date_ranges.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/operations_actions.dart';

/// Frío: los equipos con su última medición y el historial del período.
class WebOperationsCold extends StatefulWidget {
  final String restaurantId;
  final DateTime Function() now;

  const WebOperationsCold({
    super.key,
    required this.restaurantId,
    required this.now,
  });

  @override
  State<WebOperationsCold> createState() => _WebOperationsColdState();
}

class _WebOperationsColdState extends State<WebOperationsCold> {
  static const _defaultDays = 7;

  final _unitsTable = WebTableController<InventoryLocation>();
  final _logsTable = WebTableController<TemperatureLog>();

  late DateTimeRange _range = lastDays(widget.now(), _defaultDays);

  /// Sin elegir un período, los últimos días se recalculan al recargar.
  bool _customRange = false;
  List<TemperatureLog>? _logs;
  Object? _error;
  int _request = 0;
  bool _sharing = false;

  OperationsActions get _actions => OperationsActions(widget.restaurantId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    if (!_customRange) _range = lastDays(widget.now(), _defaultDays);
    List<TemperatureLog>? logs;
    Object? error;
    try {
      logs = await context
          .read<InventoryManagementProvider>()
          .temperatureLogsBetween(
              widget.restaurantId, _range.start, _range.end);
    } catch (e) {
      error = e;
    }
    // Si se cambió el período mientras cargaba, esta respuesta ya no sirve.
    if (!mounted || request != _request) return;
    setState(() {
      _logs = logs;
      _error = error;
    });
  }

  void _changeRange(DateTimeRange range) {
    setState(() {
      _range = range;
      _customRange = true;
      _logs = null;
      _error = null;
    });
    _load();
  }

  Future<void> _measure(InventoryLocation location) async {
    if (await _actions.measure(context, location) && mounted) await _load();
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    await _actions.shareTemperatures(context, _range);
    if (mounted) setState(() => _sharing = false);
  }

  String _date(DateTime date) =>
      DateFormat.yMd(context.langCodeRead).add_Hm().format(date);

  PrintSheet _sheet({required bool hasUnits}) {
    final day = DateFormat.yMd(context.langCodeRead);
    return PrintSheet(
      title: context.trRead('tab_haccp'),
      sections: [
        if (hasUnits)
          _unitsTable.printSection(
              title: context.trRead('cold_equipment_title')),
        if (_logs?.isNotEmpty ?? false)
          _logsTable.printSection(
            title: context.trRead('last_measurements'),
            note: '${day.format(_range.start)} - ${day.format(_range.end)}',
          ),
      ],
    );
  }

  static String? _celsius(double? celsius) =>
      celsius == null ? null : '${celsius.toStringAsFixed(1)} °C';

  String _rangeStatus({required bool inRange}) =>
      context.trRead(inRange ? 'web_temp_ok' : 'web_temp_out');

  @override
  Widget build(BuildContext context) {
    final canAdjust =
        context.watch<AppConfigProvider>().canAdjustStock(widget.restaurantId);
    final units = [
      for (final location
          in context.watch<InventoryManagementProvider>().locations)
        if (location.isColdStorage) location,
    ];

    return WebTablePage(
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WebSheetSection(
              title: context.tr('cold_equipment_title'),
              count: units.length,
              actions: [
                WebPrintButton(
                  // Mientras cargan las mediciones saldría incompleta.
                  enabled: switch (_logs) {
                    final logs? => units.isNotEmpty || logs.isNotEmpty,
                    null => false,
                  },
                  sheet: () => _sheet(hasUnits: units.isNotEmpty),
                ),
              ],
            ),
            if (units.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: WebEmptyPanel(
                  icon: Icons.ac_unit_rounded,
                  title: context.tr('no_cold_units_title'),
                  message: context.tr('no_cold_units_msg'),
                ),
              )
            else
              ConstrainedBox(
                constraints:
                    BoxConstraints(maxHeight: constraints.maxHeight * 0.42),
                child: _buildUnits(units, canAdjust),
              ),
            const SizedBox(height: 12),
            WebSheetSection(
              title: context.tr('last_measurements'),
              count: _logs?.length,
              actions: [
                WebDateRangeButton(
                  range: _range,
                  now: widget.now(),
                  onChanged: _changeRange,
                ),
                WebButton(
                  dense: true,
                  icon: Icons.picture_as_pdf_outlined,
                  label: context.tr('pdf_haccp_btn'),
                  enabled: !_sharing && (_logs?.isNotEmpty ?? false),
                  onPressed: _share,
                ),
              ],
            ),
            Expanded(child: _buildHistory()),
          ],
        ),
      ),
    );
  }

  Widget _buildUnits(List<InventoryLocation> units, bool canAdjust) =>
      WebDataTable<InventoryLocation>(
        shrinkWrap: true,
        controller: _unitsTable,
        rows: units,
        idOf: (unit) => unit.id,
        columns: [
          WebColumn(
            label: context.tr('web_col_equipment'),
            flex: 3,
            sortKey: (unit) => InventoryQuery.fold(unit.name),
            text: (unit) => unit.name,
            cell: (context, unit) =>
                WebCellText(unit.name, strong: true, tooltip: true),
          ),
          WebColumn(
            label: context.tr('web_col_range'),
            flex: 2,
            text: _rangeOf,
            cell: (context, unit) => WebCellText(
              _rangeOf(unit),
              mono: true,
            ),
          ),
          WebColumn(
            label: context.tr('web_col_temperature'),
            width: 110,
            alignEnd: true,
            sortKey: (unit) => unit.lastTempCelsius,
            text: (unit) => _celsius(unit.lastTempCelsius),
            cell: (context, unit) =>
                _temperature(unit.lastTempCelsius, inRange: _isInRange(unit)),
          ),
          WebColumn(
            label: context.tr('web_col_status'),
            width: 140,
            text: (unit) => unit.lastTempCelsius == null
                ? context.trRead('no_records_short')
                : _rangeStatus(inRange: _isInRange(unit)),
            cell: (context, unit) => unit.lastTempCelsius == null
                ? WebToneText(context.tr('no_records_short'),
                    tone: WebTone.neutral)
                : _rangeBadge(inRange: _isInRange(unit)),
          ),
          WebColumn(
            label: context.tr('web_col_last_measure'),
            flex: 2,
            sortKey: (unit) => unit.lastTempAt?.millisecondsSinceEpoch,
            text: _lastMeasure,
            cell: (context, unit) =>
                WebCellText(_lastMeasure(unit), mono: true),
          ),
          if (canAdjust)
            WebColumn(
              label: '',
              width: 110,
              alignEnd: true,
              cell: (context, unit) => WebRowButton(
                label: context.tr('measure_btn'),
                onPressed: () => _measure(unit),
              ),
            ),
        ],
      );

  String? _lastMeasure(InventoryLocation unit) => switch (unit.lastTempAt) {
        final at? => _date(at.toDate()),
        null => null,
      };

  static bool _isInRange(InventoryLocation unit) =>
      switch (unit.lastTempCelsius) {
        final last? => unit.isTemperatureInRange(last),
        null => true,
      };

  static String? _rangeOf(InventoryLocation unit) {
    final min = unit.minTempCelsius;
    final max = unit.maxTempCelsius;
    if (min == null && max == null) return null;
    String side(double? value) => value == null ? '—' : formatQuantity(value);
    return '${side(min)} … ${side(max)} °C';
  }

  Widget _temperature(double? celsius, {required bool inRange}) => WebCellText(
        _celsius(celsius),
        color: inRange ? null : WebPalette.danger(context),
        mono: true,
      );

  Widget _rangeBadge({required bool inRange}) => WebToneText(
        _rangeStatus(inRange: inRange),
        tone: inRange ? WebTone.success : WebTone.danger,
      );

  Widget _buildHistory() {
    if (_error != null) {
      return WebTableEmpty(
        icon: Icons.cloud_off_rounded,
        title: context.tr('error_with_detail', {'error': _error}),
      );
    }
    final logs = _logs;
    if (logs == null) {
      return const WebTableLoading();
    }
    if (logs.isEmpty) {
      return WebTableEmpty(
        icon: Icons.thermostat_outlined,
        title: context.tr('temperatures_empty_range'),
      );
    }
    return WebDataTable<TemperatureLog>(
      controller: _logsTable,
      rows: logs,
      idOf: (log) => log.id,
      columns: [
        WebColumn(
          label: context.tr('web_col_date'),
          width: 150,
          sortKey: (log) => log.timestamp.millisecondsSinceEpoch,
          text: (log) => _date(log.timestamp.toDate()),
          cell: (context, log) => WebCellText(
            _date(log.timestamp.toDate()),
            mono: true,
          ),
        ),
        WebColumn(
          label: context.tr('web_col_equipment'),
          flex: 3,
          sortKey: (log) => InventoryQuery.fold(log.locationName),
          text: (log) => log.locationName,
          cell: (context, log) =>
              WebCellText(log.locationName, strong: true, tooltip: true),
        ),
        WebColumn(
          label: context.tr('web_col_temperature'),
          width: 110,
          alignEnd: true,
          sortKey: (log) => log.temperatureCelsius,
          text: (log) => _celsius(log.temperatureCelsius),
          cell: (context, log) =>
              _temperature(log.temperatureCelsius, inRange: log.isInRange),
        ),
        WebColumn(
          label: context.tr('web_col_status'),
          width: 140,
          sortKey: (log) => log.isInRange ? 1 : 0,
          text: (log) => _rangeStatus(inRange: log.isInRange),
          cell: (context, log) => _rangeBadge(inRange: log.isInRange),
        ),
        WebColumn(
          label: context.tr('web_col_by'),
          flex: 2,
          sortKey: (log) => InventoryQuery.fold(log.recordedBy),
          text: (log) => log.recordedBy,
          cell: (context, log) => WebCellText(log.recordedBy, tooltip: true),
        ),
        WebColumn(
          label: context.tr('web_col_notes'),
          flex: 3,
          text: (log) => log.notes,
          cell: (context, log) => WebCellText(log.notes, tooltip: true),
        ),
      ],
    );
  }
}
