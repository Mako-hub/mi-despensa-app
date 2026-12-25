import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/screens/web/web_report_export.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/utils/currency.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';

/// Valor del stock, producto por producto.
class WebReportValuation extends StatefulWidget {
  final List<InventoryItem> items;
  final InventoryNames names;
  final DateTime Function() now;

  const WebReportValuation({
    super.key,
    required this.items,
    required this.names,
    required this.now,
  });

  @override
  State<WebReportValuation> createState() => _WebReportValuationState();
}

class _WebReportValuationState extends State<WebReportValuation> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final names = widget.names;
    final found = InventoryQuery(search: _search)
        .apply(widget.items, names, widget.now());
    final rows = [
      for (final item in found)
        if (stockValue(item) != null) item,
    ]..sort((a, b) => (stockValue(b) ?? 0).compareTo(stockValue(a) ?? 0));
    final total =
        rows.fold<double>(0, (sum, item) => sum + (stockValue(item) ?? 0));
    final unpriced = found.length - rows.length;
    final money = NumberFormat('#,##0.00', context.langCode);
    final percent = NumberFormat('0.0', context.langCode);

    return WebTablePage(
      tiles: [
        WebSheetTile(
          label: context.tr('web_rep_total'),
          value: webMoney(context, total),
        ),
        WebSheetTile(
          label: context.tr('valued_products'),
          value: '${rows.length}',
        ),
        WebSheetTile(
            label: context.tr('web_count_unpriced'), value: '$unpriced'),
      ],
      toolbar: [
        WebSearchField(onChanged: (text) => setState(() => _search = text)),
        WebExportButtons(
          export: rows.isEmpty
              ? null
              : () => ReportExport(
                    type: ReportType.inventoryValuation,
                    titleKey: 'valuation_report_title',
                    titleParams: {
                      'date': DateFormat.yMd(context.langCodeRead)
                          .format(widget.now()),
                    },
                    valuation: {
                      'totalValue': total,
                      'itemCount': rows.length,
                      'items': rows,
                    },
                  ),
        ),
      ],
      child: rows.isEmpty
          ? WebTableEmpty(
              icon: Icons.payments_outlined,
              title: context.tr(found.isEmpty
                  ? 'no_results_title'
                  : 'no_priced_products_title'),
              message:
                  found.isEmpty ? null : context.tr('no_priced_products_msg'),
            )
          : WebDataTable<InventoryItem>(
              rows: rows,
              idOf: (item) => item.id,
              initialSort: 5,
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
                  label: context.tr('filter_category'),
                  flex: 2,
                  sortKey: names.category,
                  cell: (context, item) =>
                      WebCellText(names.category(item), tooltip: true),
                ),
                WebColumn(
                  label: context.tr('filter_location'),
                  flex: 3,
                  minTableWidth: 900,
                  sortKey: names.location,
                  cell: (context, item) =>
                      WebCellText(names.location(item), tooltip: true),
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
                  label: context.tr('web_col_unit_cost'),
                  width: 120,
                  alignEnd: true,
                  sortKey: unitCost,
                  cell: (context, item) => WebCellText(
                    withCurrency(money.format(unitCost(item) ?? 0)),
                    mono: true,
                  ),
                ),
                WebColumn(
                  label: context.tr('web_inv_col_value'),
                  width: 120,
                  alignEnd: true,
                  sortKey: stockValue,
                  cell: (context, item) => WebCellText(
                    webMoney(context, stockValue(item) ?? 0),
                    strong: true,
                    mono: true,
                  ),
                ),
                WebColumn(
                  label: '%',
                  width: 80,
                  alignEnd: true,
                  cell: (context, item) => WebCellText(
                    total == 0
                        ? null
                        : '${percent.format((stockValue(item) ?? 0) / total * 100)} %',
                    mono: true,
                  ),
                ),
              ],
            ),
    );
  }
}
