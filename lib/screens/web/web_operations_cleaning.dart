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
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/operations_actions.dart';

/// Limpieza: tareas por zona y frecuencia, con quién las hizo y cuándo.
class WebOperationsCleaning extends StatefulWidget {
  final String restaurantId;
  final DateTime Function() now;

  const WebOperationsCleaning({
    super.key,
    required this.restaurantId,
    required this.now,
  });

  @override
  State<WebOperationsCleaning> createState() => _WebOperationsCleaningState();
}

class _WebOperationsCleaningState extends State<WebOperationsCleaning> {
  final _table = WebTableController<CleaningTask>();

  /// null = todas.
  bool? _done;
  String? _zone;
  String? _frequency;
  bool _busy = false;

  OperationsActions get _actions => OperationsActions(widget.restaurantId);

  /// Evita registrar dos veces lo mismo con un doble clic.
  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    await task();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.langCode;
    final now = widget.now();
    final config = context.watch<AppConfigProvider>();
    final canAdjust = config.canAdjustStock(widget.restaurantId);
    final canManage = config.canManageRestaurant(widget.restaurantId);
    final inventory = context.watch<InventoryManagementProvider>();
    final tasks = inventory.cleaningTasks;
    final error = tasks.isEmpty ? inventory.cleaningError : null;
    final filtered = [
      for (final task in tasks)
        if ((_zone == null || task.zone == _zone) &&
            (_frequency == null || task.frequency == _frequency))
          task,
    ]..sort((a, b) => a.title.compareTo(b.title));
    final rows = [
      for (final task in filtered)
        if (_done == null || task.isDoneAt(now) == _done) task,
    ];

    String zoneOf(CleaningTask task) =>
        HospitalityPresets.stationLabel(task.zone, lang);

    String? lastDoneOf(CleaningTask task) => switch (task.lastCompletedAt) {
          final at? => [
              DateFormat.yMd(lang).add_Hm().format(at.toDate()),
              if (task.lastCompletedBy case final by? when by.isNotEmpty) by,
            ].join(' · '),
          null => null,
        };

    // Cada número es lo que se ve al tocarlo, con los demás filtros puestos.
    WebSheetTile tile(bool? done, String label, Color? color) => WebSheetTile(
          label: context.tr(label),
          value:
              '${filtered.where((task) => done == null || task.isDoneAt(now) == done).length}',
          color: color,
          active: _done == done,
          onTap: () => setState(() => _done = done),
        );

    return WebTablePage(
      tiles: [
        if (tasks.isNotEmpty) ...[
          tile(null, 'web_inv_tile_total', null),
          tile(false, 'web_clean_pending', WebPalette.warning(context)),
          tile(true, 'web_clean_done', WebPalette.success(context)),
        ],
      ],
      toolbar: [
        if (tasks.isNotEmpty) ...[
          WebFilterMenu(
            label: context.tr('zone_label'),
            allLabel: context.tr('web_all_zones'),
            options: {for (final task in tasks) task.zone: zoneOf(task)},
            selected: _zone,
            onSelected: (zone) => setState(() => _zone = zone),
          ),
          WebFilterMenu(
            label: context.tr('frequency_label'),
            allLabel: context.tr('web_all_frequencies'),
            options: {
              for (final frequency in HospitalityPresets.cleaningFrequencies)
                frequency:
                    HospitalityPresets.cleaningFrequencyLabel(frequency, lang),
            },
            selected: _frequency,
            onSelected: (frequency) => setState(() => _frequency = frequency),
          ),
          WebPrintButton(
            enabled: rows.isNotEmpty,
            sheet: () => PrintSheet(
              title: context.trRead('tab_cleaning'),
              note: printNote([
                switch (_done) {
                  null => null,
                  true => context.trRead('web_clean_done'),
                  false => context.trRead('web_clean_pending'),
                },
                if (_zone case final zone?)
                  HospitalityPresets.stationLabel(zone, lang),
                if (_frequency case final frequency?)
                  HospitalityPresets.cleaningFrequencyLabel(frequency, lang),
              ]),
              sections: [
                _table.printSection(blanks: [
                  PrintColumn.blank(context.trRead('print_done'), flex: 1.4),
                  PrintColumn.blank(
                    context.trRead('print_signature'),
                    flex: 3,
                  ),
                ]),
              ],
            ),
          ),
        ],
        if (canManage) ...[
          WebButton(
            dense: true,
            icon: Icons.auto_awesome_outlined,
            label: context.tr('load_suggested_tasks'),
            enabled: !_busy,
            onPressed: () => _run(() => _actions.loadSuggestedTasks(context)),
          ),
          WebPrimaryButton(
            dense: true,
            icon: Icons.add_rounded,
            label: context.tr('new_task_btn'),
            onPressed: () => _actions.addCleaningTask(context),
          ),
        ],
      ],
      child: rows.isEmpty
          ? WebTableEmpty(
              icon: error == null
                  ? Icons.cleaning_services_outlined
                  : Icons.cloud_off_rounded,
              title: error != null
                  ? context.tr('error_with_detail', {'error': error})
                  : context.tr(tasks.isEmpty
                      ? 'no_cleaning_tasks_title'
                      : 'no_results_title'),
              message: tasks.isEmpty && error == null
                  ? context.tr('no_cleaning_tasks_msg')
                  : null,
            )
          : WebDataTable<CleaningTask>(
              controller: _table,
              rows: rows,
              idOf: (task) => task.id,
              initialSort: 3,
              columns: [
                WebColumn(
                  label: context.tr('web_col_task'),
                  flex: 5,
                  sortKey: (task) => InventoryQuery.fold(task.title),
                  text: (task) => [
                    task.title,
                    if (task.chemicalNotes?.trim() case final notes?
                        when notes.isNotEmpty)
                      AppStrings.translate(
                          lang, 'chemical_notes_line', {'notes': notes}),
                  ].join('\n'),
                  cell: (context, task) => _buildTitle(task),
                ),
                WebColumn(
                  label: context.tr('zone_label'),
                  flex: 3,
                  sortKey: (task) => InventoryQuery.fold(zoneOf(task)),
                  text: zoneOf,
                  cell: (context, task) =>
                      WebCellText(zoneOf(task), tooltip: true),
                ),
                WebColumn(
                  label: context.tr('frequency_label'),
                  width: 120,
                  sortKey: (task) => HospitalityPresets.cleaningFrequencies
                      .indexOf(task.frequency),
                  text: (task) => HospitalityPresets.cleaningFrequencyLabel(
                      task.frequency, lang),
                  cell: (context, task) => WebCellText(
                      HospitalityPresets.cleaningFrequencyLabel(
                          task.frequency, lang)),
                ),
                WebColumn(
                  label: context.tr('web_col_status'),
                  width: 110,
                  sortKey: (task) => task.isDoneAt(now) ? 1 : 0,
                  cell: (context, task) => task.isDoneAt(now)
                      ? WebToneText(context.tr('web_clean_is_done'),
                          tone: WebTone.success)
                      : WebToneText(context.tr('web_clean_is_pending'),
                          tone: WebTone.warning),
                ),
                WebColumn(
                  label: context.tr('web_col_last_done'),
                  flex: 4,
                  sortKey: (task) =>
                      task.lastCompletedAt?.millisecondsSinceEpoch,
                  text: lastDoneOf,
                  cell: (context, task) =>
                      WebCellText(lastDoneOf(task), tooltip: true, mono: true),
                ),
                if (canAdjust)
                  WebColumn(
                    label: '',
                    width: 130,
                    alignEnd: true,
                    cell: (_, task) => WebRowButton(
                      label: context.tr('web_clean_mark'),
                      onPressed: _busy
                          ? null
                          : () => _run(
                              () => _actions.completeTask(this.context, task)),
                    ),
                  ),
                if (canManage)
                  WebColumn(
                    label: '',
                    width: 36,
                    cell: (_, task) => WebRowIconButton(
                      icon: Icons.delete_outline_rounded,
                      tooltip: context.tr('delete'),
                      onPressed: () => _actions.deleteTask(this.context, task),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildTitle(CleaningTask task) {
    final notes = task.chemicalNotes?.trim() ?? '';
    return Row(
      children: [
        Flexible(child: WebCellText(task.title, strong: true, tooltip: true)),
        if (notes.isNotEmpty) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: context.tr('chemical_notes_line', {'notes': notes}),
            child: Icon(Icons.science_outlined,
                size: 13, color: WebPalette.warning(context)),
          ),
        ],
      ],
    );
  }
}
