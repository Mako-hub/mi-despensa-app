import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/screens/web/web_report_export.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:provider/provider.dart';

/// Lo que está por debajo del mínimo y cuánto falta para llegar.
class WebReportLowStock extends StatefulWidget {
  final List<InventoryItem> items;
  final InventoryNames names;

  const WebReportLowStock({
    super.key,
    required this.items,
    required this.names,
  });

  @override
  State<WebReportLowStock> createState() => _WebReportLowStockState();
}

class _WebReportLowStockState extends State<WebReportLowStock> {
  String _search = '';

  static double _missing(InventoryItem item) =>
      item.minimumStockLevel - item.quantity;

  static double? _cost(InventoryItem item) {
    final cost = unitCost(item);
    return cost == null ? null : cost * _missing(item);
  }

  @override
  Widget build(BuildContext context) {
    final canSeeCosts = context.watch<AppConfigProvider>().canSeeCosts;
    final names = widget.names;
    final low = [
      for (final item in widget.items)
        if (_missing(item) > 0) item,
    ];
    final rows = InventoryQuery(search: _search)
        .apply(low, names, DateTime.now())
      ..sort((a, b) => _missing(b).compareTo(_missing(a)));
    final cost = rows.fold<double>(0, (sum, item) => sum + (_cost(item) ?? 0));
    final unpriced = rows.where((item) => unitCost(item) == null).length;

    return WebTablePage(
      tiles: [
        WebSheetTile(
          label: context.tr('low_stock_replenish'),
          value: '${rows.length}',
        ),
        if (canSeeCosts) ...[
          WebSheetTile(
            label: context.tr('web_rep_restock_cost'),
            value: webMoney(context, cost),
          ),
          WebSheetTile(
              label: context.tr('web_count_unpriced'), value: '$unpriced'),
        ],
      ],
      toolbar: [
        WebSearchField(onChanged: (text) => setState(() => _search = text)),
        WebExportButtons(
          export: rows.isEmpty
              ? null
              : () => ReportExport(
                    type: ReportType.lowStock,
                    titleKey: 'low_stock_report_title',
                    items: rows,
                  ),
        ),
      ],
      child: rows.isEmpty
          ? WebTableEmpty(
              icon: Icons.check_circle_outline_rounded,
              title: context.tr(
                  low.isEmpty ? 'stock_all_good_title' : 'no_results_title'),
              message: low.isEmpty ? context.tr('stock_all_good_msg') : null,
            )
          : WebDataTable<InventoryItem>(
              rows: rows,
              idOf: (item) => item.id,
              initialSort: 4,
              initialAscending: false,
              columns: [
                WebColumn(
                  label: context.tr('web_inv_col_product'),
                  flex: 4,
                  sortKey: (item) => InventoryQuery.fold(item.productName),
                  cell: (context, item) => WebCellText(item.productName,
                      strong: true, tooltip: true),
                ),
                WebColumn(
                  label: context.tr('web_col_status'),
                  width: 130,
                  sortKey: (item) => StockStatus.of(item).index,
                  cell: (context, item) => webStockStatus(context, item),
                ),
                WebColumn(
                  label: context.tr('web_inv_col_stock'),
                  width: 110,
                  alignEnd: true,
                  sortKey: (item) => item.quantity,
                  cell: (context, item) => WebCellText(
                    '${formatQuantity(item.quantity)} ${item.inventoryUnit}',
                    mono: true,
                  ),
                ),
                WebColumn(
                  label: context.tr('web_inv_col_min'),
                  width: 90,
                  alignEnd: true,
                  sortKey: (item) => item.minimumStockLevel,
                  cell: (context, item) => WebCellText(
                    formatQuantity(item.minimumStockLevel),
                    mono: true,
                  ),
                ),
                WebColumn(
                  label: context.tr('missing_label'),
                  width: 110,
                  alignEnd: true,
                  sortKey: _missing,
                  cell: (context, item) => WebCellText(
                    '${formatQuantity(_missing(item))} ${item.inventoryUnit}',
                    strong: true,
                    mono: true,
                  ),
                ),
                WebColumn(
                  label: context.tr('web_inv_col_supplier'),
                  flex: 3,
                  sortKey: names.supplier,
                  cell: (context, item) =>
                      WebCellText(names.supplier(item), tooltip: true),
                ),
                if (canSeeCosts)
                  WebColumn(
                    label: context.tr('web_buy_estimated'),
                    width: 110,
                    alignEnd: true,
                    sortKey: _cost,
                    cell: (context, item) => WebCellText(
                      switch (_cost(item)) {
                        final value? => webMoney(context, value),
                        null => null,
                      },
                      mono: true,
                    ),
                  ),
              ],
            ),
    );
  }
}
