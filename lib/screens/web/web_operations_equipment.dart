import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/operations_actions.dart';

/// Equipos y utensilios: estado, ubicación, traslados y fallas.
class WebOperationsEquipment extends StatefulWidget {
  final String restaurantId;

  const WebOperationsEquipment({super.key, required this.restaurantId});

  @override
  State<WebOperationsEquipment> createState() => _WebOperationsEquipmentState();
}

class _WebOperationsEquipmentState extends State<WebOperationsEquipment> {
  final _table = WebTableController<InventoryItem>();

  /// null = todos.
  EquipmentStatus? _status;

  OperationsActions get _actions => OperationsActions(widget.restaurantId);

  static EquipmentStatus _statusOf(InventoryItem item) =>
      item.equipmentStatus ?? EquipmentStatus.available;

  /// Primero lo que está en el taller.
  static int _urgency(InventoryItem item) => switch (_statusOf(item)) {
        EquipmentStatus.maintenance => 0,
        EquipmentStatus.retired => 1,
        EquipmentStatus.inUse => 2,
        EquipmentStatus.available => 3,
      };

  static WebTone _toneOf(EquipmentStatus status) => switch (status) {
        EquipmentStatus.maintenance => WebTone.danger,
        EquipmentStatus.retired => WebTone.neutral,
        EquipmentStatus.inUse => WebTone.warning,
        EquipmentStatus.available => WebTone.success,
      };

  @override
  Widget build(BuildContext context) {
    final lang = context.langCode;
    final canAdjust =
        context.watch<AppConfigProvider>().canAdjustStock(widget.restaurantId);
    final inventory = context.watch<InventoryManagementProvider>();
    final names = InventoryNames(
        locations: {for (final l in inventory.locations) l.id: l.name});
    final rows = [
      for (final item in inventory.inventoryItems)
        if (item.isAsset) item,
    ]..sort((a, b) => a.productName.compareTo(b.productName));
    if (rows.isEmpty) {
      return WebTablePage(
        child: WebTableEmpty(
          icon: Icons.build_outlined,
          title: context.tr('no_equipment_title'),
          message: context.tr('no_equipment_msg'),
        ),
      );
    }

    String? stationOf(InventoryItem item) {
      final station = item.station ?? '';
      return station.isEmpty
          ? null
          : HospitalityPresets.stationLabel(station, lang);
    }

    final visible = [
      for (final item in rows)
        if (_status == null || _statusOf(item) == _status) item,
    ];
    WebSheetTile tile(EquipmentStatus? status, Color? color) => WebSheetTile(
          label: status == null
              ? context.tr('web_inv_tile_total')
              : HospitalityPresets.equipmentStatusLabel(status, lang),
          value:
              '${rows.where((item) => status == null || _statusOf(item) == status).length}',
          color: color,
          active: _status == status,
          onTap: () => setState(() => _status = status),
        );

    return WebTablePage(
      tiles: [
        tile(null, null),
        tile(EquipmentStatus.maintenance, WebPalette.danger(context)),
        tile(EquipmentStatus.inUse, WebPalette.warning(context)),
        tile(EquipmentStatus.available, WebPalette.success(context)),
        tile(EquipmentStatus.retired, WebPalette.muted(context)),
      ],
      toolbar: [
        WebStat(
          label: context.tr('web_showing'),
          value: '${visible.length}',
        ),
        WebPrintButton(
          enabled: visible.isNotEmpty,
          sheet: () => PrintSheet(
            title: context.trRead('tab_equipment'),
            note: switch (_status) {
              final status? =>
                HospitalityPresets.equipmentStatusLabel(status, lang),
              null => null,
            },
            sections: [_table.printSection()],
          ),
        ),
      ],
      child: visible.isEmpty
          ? WebTableEmpty(
              icon: Icons.search_off_rounded,
              title: context.tr('no_results_title'),
            )
          : WebDataTable<InventoryItem>(
              controller: _table,
              rows: visible,
              idOf: (item) => item.id,
              initialSort: 1,
              columns: [
                WebColumn(
                  label: context.tr('web_col_equipment'),
                  flex: 4,
                  sortKey: (item) => InventoryQuery.fold(item.productName),
                  text: (item) => item.productName,
                  cell: (context, item) => _buildName(item),
                ),
                WebColumn(
                  label: context.tr('web_col_status'),
                  width: 140,
                  sortKey: _urgency,
                  text: (item) => HospitalityPresets.equipmentStatusLabel(
                      _statusOf(item), lang),
                  cell: (context, item) => WebToneText(
                    HospitalityPresets.equipmentStatusLabel(
                        _statusOf(item), lang),
                    tone: _toneOf(_statusOf(item)),
                  ),
                ),
                WebColumn(
                  label: context.tr('filter_location'),
                  flex: 3,
                  sortKey: names.location,
                  text: names.location,
                  cell: (context, item) =>
                      WebCellText(names.location(item), tooltip: true),
                ),
                WebColumn(
                  label: context.tr('web_inv_col_station'),
                  flex: 2,
                  sortKey: stationOf,
                  text: stationOf,
                  cell: (context, item) => WebCellText(stationOf(item)),
                ),
                WebColumn(
                  label: context.tr('web_col_notes'),
                  flex: 3,
                  minTableWidth: 1000,
                  text: (item) => HospitalityPresets.equipmentNotes(item, lang),
                  cell: (context, item) => WebCellText(
                      HospitalityPresets.equipmentNotes(item, lang)
                          ?.replaceAll('\n', ' · '),
                      tooltip: true),
                ),
                if (canAdjust) ...[
                  WebColumn(
                    label: '',
                    width: 124,
                    alignEnd: true,
                    cell: (_, item) => WebRowButton(
                      label: context.tr('transfer_move_btn'),
                      onPressed: () => _actions.transfer(this.context, item),
                    ),
                  ),
                  WebColumn(
                    label: '',
                    width: 124,
                    cell: (_, item) => WebRowButton(
                      label: context.tr(
                          _statusOf(item) == EquipmentStatus.maintenance
                              ? 'mark_ok_btn'
                              : 'report_issue_btn'),
                      onPressed: () =>
                          _actions.changeStatus(this.context, item),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  /// Nombre y, si hay, las notas técnicas: la columna se oculta en angosto.
  Widget _buildName(InventoryItem item) {
    final notes =
        HospitalityPresets.equipmentNotes(item, context.langCode) ?? '';
    return Row(
      children: [
        Flexible(
          child: WebCellText(item.productName, strong: true, tooltip: true),
        ),
        if (notes.isNotEmpty) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: notes,
            child: Icon(Icons.sticky_note_2_outlined,
                size: 13, color: WebPalette.muted(context)),
          ),
        ],
      ],
    );
  }
}
