import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/utils/area_usage.dart';
import 'package:mi_despensa_app/utils/date_ranges.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';

/// Qué retiró cada área en un período.
class WebReportAreas extends StatefulWidget {
  final String restaurantId;
  final DateTime Function() now;

  const WebReportAreas({
    super.key,
    required this.restaurantId,
    required this.now,
  });

  @override
  State<WebReportAreas> createState() => _WebReportAreasState();
}

class _WebReportAreasState extends State<WebReportAreas> {
  static const _defaultDays = 30;

  /// Las demás áreas se ven en el filtro y en la planilla.
  static const _maxTiles = 5;

  final _table = WebTableController<AreaUsage>();
  late DateTimeRange _range = lastDays(widget.now(), _defaultDays);
  late Future<List<AreaUsage>> _usage = _load();
  String _search = '';
  String? _areaId;

  Future<List<AreaUsage>> _load() {
    final inventory = context.read<InventoryManagementProvider>();
    return loadAreaUsage(
      context.read<FirestoreService>(),
      restaurantId: widget.restaurantId,
      range: _range,
      areas: inventory.areas,
      items: inventory.inventoryItems,
      withCosts: context.read<AppConfigProvider>().canSeeCosts,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _usage,
        builder: (context, snapshot) => _buildPage(
          context,
          snapshot.connectionState == ConnectionState.done
              ? snapshot.data
              : null,
          snapshot.connectionState == ConnectionState.done
              ? snapshot.error
              : null,
        ),
      );

  /// [loaded] es null mientras carga o si falló.
  Widget _buildPage(
      BuildContext context, List<AreaUsage>? loaded, Object? error) {
    final canSeeCosts = context.watch<AppConfigProvider>().canSeeCosts;
    final all = loaded ?? const <AreaUsage>[];
    final totals = areaTotals(all);
    final areaId = totals.any((area) => area.id == _areaId) ? _areaId : null;
    final search = InventoryQuery.fold(_search.trim());
    final rows = [
      for (final row in all)
        if ((areaId == null || row.areaId == areaId) &&
            InventoryQuery.fold(row.product).contains(search))
          row,
    ];
    final unpriced = canSeeCosts
        ? {
            for (final row in rows)
              if (row.value == null) row.product,
          }.length
        : 0;
    final total = rows.fold<double>(0, (sum, row) => sum + (row.value ?? 0));
    final day = DateFormat.yMd(context.langCode);

    return WebTablePage(
      tiles: [
        if (all.isNotEmpty && canSeeCosts)
          WebSheetTile(
            label: context.tr('web_rep_total'),
            value: webMoney(context, total),
          ),
        for (final area in totals.take(_maxTiles))
          WebSheetTile(
            label: area.name,
            value:
                canSeeCosts ? webMoney(context, area.value) : '${area.times}',
            active: area.id == areaId,
            onTap: () =>
                setState(() => _areaId = area.id == areaId ? null : area.id),
          ),
      ],
      toolbar: [
        WebSearchField(
          width: 220,
          onChanged: (text) => setState(() => _search = text),
        ),
        WebDateRangeButton(
          range: _range,
          now: widget.now(),
          onChanged: (range) => setState(() {
            _range = range;
            _usage = _load();
          }),
        ),
        WebFilterMenu(
          label: context.tr('area_col'),
          allLabel: context.tr('all_areas'),
          options: {for (final area in totals) area.id: area.name},
          selected: areaId,
          onSelected: (id) => setState(() => _areaId = id),
        ),
        WebPrintButton(
          enabled: rows.isNotEmpty,
          sheet: () => PrintSheet(
            title: context.trRead('area_report_title'),
            note: [
              '${day.format(_range.start)} – ${day.format(_range.end)}',
              if (canSeeCosts)
                '${context.trRead('web_rep_total')}: '
                    '${moneyText(context.langCodeRead, total)}',
              if (printSearch(_search) case final text?) text,
            ].join(' · '),
            sections: [_table.printSection()],
          ),
        ),
        if (unpriced > 0)
          Text(context.trPlural('area_unpriced', unpriced),
              style: const TextStyle(fontSize: 12)),
      ],
      child: error != null
          ? WebTableEmpty(
              icon: Icons.cloud_off_rounded,
              title: context.tr('report_failed_title'),
              message: '$error',
            )
          : loaded == null
              ? const WebTableLoading()
              : rows.isEmpty
                  ? WebTableEmpty(
                      icon: Icons.move_down_rounded,
                      title: context.tr(all.isEmpty
                          ? 'area_report_empty'
                          : 'no_results_title'),
                      message: all.isEmpty
                          ? context.tr('area_report_empty_msg')
                          : null,
                    )
                  : _buildTable(context, rows, canSeeCosts),
    );
  }

  Widget _buildTable(
      BuildContext context, List<AreaUsage> rows, bool canSeeCosts) {
    final lang = context.langCode;
    String quantity(AreaUsage row) =>
        '${formatQuantity(row.quantity)} ${row.unit}';
    String? value(AreaUsage row) => switch (row.value) {
          final value? => moneyText(lang, value),
          null => null,
        };
    return WebDataTable<AreaUsage>(
      controller: _table,
      rows: rows,
      idOf: (row) => row.id,
      columns: [
        WebColumn(
          label: context.tr('area_col'),
          flex: 2,
          sortKey: (row) => InventoryQuery.fold(row.area),
          text: (row) => row.area,
          cell: (_, row) => WebCellText(row.area, tooltip: true),
        ),
        WebColumn(
          label: context.tr('web_inv_col_product'),
          flex: 4,
          sortKey: (row) => InventoryQuery.fold(row.product),
          text: (row) => row.product,
          cell: (_, row) =>
              WebCellText(row.product, strong: true, tooltip: true),
        ),
        WebColumn(
          label: context.tr('area_withdrawals'),
          width: 120,
          alignEnd: true,
          sortKey: (row) => row.times,
          text: (row) => '${row.times}',
          cell: (_, row) => WebCellText('${row.times}', mono: true),
        ),
        WebColumn(
          label: context.tr('transfer_quantity'),
          width: 130,
          alignEnd: true,
          sortKey: (row) => row.quantity,
          text: quantity,
          cell: (_, row) => WebCellText(quantity(row), mono: true),
        ),
        if (canSeeCosts)
          WebColumn(
            label: context.tr('web_inv_col_value'),
            width: 130,
            alignEnd: true,
            sortKey: (row) => row.value,
            text: value,
            cell: (_, row) => WebCellText(value(row), strong: true, mono: true),
          ),
      ],
    );
  }
}
