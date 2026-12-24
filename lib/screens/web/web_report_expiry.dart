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
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:provider/provider.dart';

/// Lo vencido y lo que vence dentro del plazo elegido.
class WebReportExpiry extends StatefulWidget {
  final List<InventoryItem> items;
  final InventoryNames names;
  final DateTime Function() now;

  const WebReportExpiry({
    super.key,
    required this.items,
    required this.names,
    required this.now,
  });

  @override
  State<WebReportExpiry> createState() => _WebReportExpiryState();
}

class _WebReportExpiryState extends State<WebReportExpiry> {
  static const _horizons = [7, 15, 30, 60];

  int _days = 15;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final now = widget.now();
    final canSeeCosts = context.watch<AppConfigProvider>().canSeeCosts;
    final names = widget.names;
    int daysOf(InventoryItem item) => daysToExpiry(item, now) ?? _days + 1;

    final rows = [
      for (final item
          in InventoryQuery(search: _search).apply(widget.items, names, now))
        if (daysOf(item) <= _days) item,
    ]..sort((a, b) => daysOf(a).compareTo(daysOf(b)));
    final expired = rows.where((item) => daysOf(item) < 0).length;
    final value =
        rows.fold<double>(0, (sum, item) => sum + (stockValue(item) ?? 0));

    return WebTablePage(
      tiles: [
        WebSheetTile(
          label: context.tr('web_rep_expired'),
          value: '$expired',
          color: expired == 0 ? null : WebPalette.danger(context),
        ),
        WebSheetTile(
          label: context.tr('web_rep_expiring'),
          value: '${rows.length - expired}',
          color: WebPalette.warning(context),
        ),
        if (canSeeCosts)
          WebSheetTile(
            label: context.tr('web_inv_col_value'),
            value: webMoney(context, value),
          ),
      ],
      toolbar: [
        WebSearchField(onChanged: (text) => setState(() => _search = text)),
        WebSegmentedControl<int>(
          dense: true,
          segments: [
            for (final days in _horizons)
              WebSegment(
                value: days,
                label: context.tr('days_suffix', {'days': days}),
              ),
          ],
          selected: _days,
          onChanged: (days) => setState(() => _days = days),
        ),
        WebExportButtons(
          export: rows.isEmpty
              ? null
              : () => ReportExport(
                    type: ReportType.expiry,
                    titleKey: 'expiry_report_title',
                    titleParams: {'days': _days},
                    items: rows,
                  ),
        ),
      ],
      child: rows.isEmpty
          ? WebTableEmpty(
              icon: Icons.event_available_outlined,
              title: context.tr('no_expiring_title'),
              message: context.tr('no_expiring_msg', {'days': _days}),
            )
          : WebDataTable<InventoryItem>(
              rows: rows,
              idOf: (item) => item.id,
              initialSort: 1,
              columns: [
                WebColumn(
                  label: context.tr('web_inv_col_product'),
                  flex: 4,
                  sortKey: (item) => InventoryQuery.fold(item.productName),
                  cell: (context, item) => WebCellText(item.productName,
                      strong: true, tooltip: true),
                ),
                WebColumn(
                  label: context.tr('expiry_date_label'),
                  width: 120,
                  sortKey: (item) => item.expiryDate?.millisecondsSinceEpoch,
                  cell: (context, item) => WebCellText(
                    switch (item.expiryDate) {
                      final date? =>
                        DateFormat.yMd(context.langCode).format(date.toDate()),
                      null => null,
                    },
                    color: webExpiryColor(context, item, now),
                    mono: true,
                  ),
                ),
                WebColumn(
                  label: context.tr('web_col_status'),
                  width: 130,
                  cell: (context, item) => _daysText(daysOf(item)),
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
                  label: context.tr('filter_location'),
                  flex: 3,
                  sortKey: names.location,
                  cell: (context, item) =>
                      WebCellText(names.location(item), tooltip: true),
                ),
                if (canSeeCosts)
                  WebColumn(
                    label: context.tr('web_inv_col_value'),
                    width: 110,
                    alignEnd: true,
                    sortKey: stockValue,
                    cell: (context, item) => WebCellText(
                      switch (stockValue(item)) {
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

  Widget _daysText(int days) => switch (days) {
        < 0 => WebToneText(context.tr('expired_days_ago', {'days': -days}),
            tone: WebTone.danger),
        <= InventoryQuery.expiringDays => WebToneText(
            days == 0
                ? context.tr('web_rep_today')
                : context.tr('expires_in_days', {'days': days}),
            tone: WebTone.warning),
        _ => WebToneText(context.tr('expires_in_days', {'days': days}),
            tone: WebTone.neutral),
      };
}
