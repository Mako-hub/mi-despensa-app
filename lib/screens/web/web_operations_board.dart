import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';

/// Tablero 86: lo agotado y lo que está por agotarse.
class WebOperationsBoard extends StatefulWidget {
  final String restaurantId;

  const WebOperationsBoard({super.key, required this.restaurantId});

  @override
  State<WebOperationsBoard> createState() => _WebOperationsBoardState();
}

class _WebOperationsBoardState extends State<WebOperationsBoard> {
  Set<String> _selected = const {};
  bool _busy = false;

  /// null = todo, true = agotado o 86, false = stock bajo.
  bool? _out;

  static bool _isOut(InventoryItem item) =>
      item.isOutOfService86 || item.quantity <= 0;

  Future<void> _sendToPurchases(List<InventoryItem> items) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final count = await context
          .read<InventoryManagementProvider>()
          .addItemsToShoppingList(widget.restaurantId, items);
      if (!mounted) return;
      setState(() => _selected = const {});
      messenger.showSnackBar(SnackBar(
          content: Text(context.trPluralRead('menus_missing_sent', count))));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
          content: Text(
              context.trRead('shopping_list_update_error', {'error': e}))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
        if (_isOut(item) || item.quantity < item.minimumStockLevel) item,
    ]..sort((a, b) => a.productName.compareTo(b.productName));
    if (rows.isEmpty) {
      return WebTablePage(
        child: inventory.isLoading
            ? const WebTableLoading()
            : WebTableEmpty(
                icon: inventory.error == null
                    ? Icons.check_circle_outline_rounded
                    : Icons.cloud_off_rounded,
                title: inventory.error ?? context.tr('service_ok_title'),
                message: inventory.error == null
                    ? context.tr('service_ok_msg')
                    : null,
              ),
      );
    }
    final selected = [
      for (final item in rows)
        if (_selected.contains(item.id)) item,
    ];
    final outCount = rows.where(_isOut).length;
    final visible = [
      for (final item in rows)
        if (_out == null || _isOut(item) == _out) item,
    ];
    WebSheetTile tile(bool? out, String label, int count, Color? color) =>
        WebSheetTile(
          label: context.tr(label),
          value: '$count',
          color: color,
          active: _out == out,
          // Lo marcado que se dejara de ver se mandaría a Compras sin querer.
          onTap: () => setState(() {
            _out = out;
            _selected = const {};
          }),
        );

    return WebTablePage(
      tiles: [
        tile(null, 'web_inv_tile_total', rows.length, null),
        tile(true, 'web_inv_tile_out', outCount, WebPalette.danger(context)),
        tile(false, 'low_stock_report', rows.length - outCount,
            WebPalette.warning(context)),
      ],
      toolbar: [
        if (selected.isEmpty)
          // Mismo alto con y sin selección: la tabla no salta.
          SizedBox(
            height: WebSheet.controlHeight,
            child: Align(
              widthFactor: 1,
              child: WebStat(
                label: context.tr('web_showing'),
                value: '${visible.length}',
              ),
            ),
          )
        else ...[
          Text(
            context.trPlural('web_inv_selected', selected.length),
            style: webMono(
              context,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: WebPalette.primaryInk(context),
            ),
          ),
          WebPrimaryButton(
            dense: true,
            icon: Icons.add_shopping_cart_rounded,
            label: context.tr('web_inv_send_to_purchases'),
            enabled: !_busy,
            onPressed: () => _sendToPurchases(selected),
          ),
          WebButton(
            dense: true,
            label: context.tr('web_inv_clear_selection'),
            onPressed: () => setState(() => _selected = const {}),
          ),
        ],
      ],
      child: visible.isEmpty
          ? WebTableEmpty(
              icon: Icons.search_off_rounded,
              title: context.tr('no_results_title'),
            )
          : WebDataTable<InventoryItem>(
              rows: visible,
              idOf: (item) => item.id,
              initialSort: 1,
              selectedIds: _selected,
              onSelectionChanged:
                  canAdjust ? (ids) => setState(() => _selected = ids) : null,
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
                  sortKey: (item) => _isOut(item) ? 0 : 1,
                  cell: (context, item) => _isOut(item)
                      ? WebToneText(
                          item.quantity <= 0
                              ? context.tr('status_out_of_stock')
                              : '86',
                          tone: WebTone.danger,
                        )
                      : WebToneText(context.tr('status_low_stock'),
                          tone: WebTone.warning),
                ),
                WebColumn(
                  label: context.tr('web_inv_col_stock'),
                  width: 100,
                  alignEnd: true,
                  sortKey: (item) => item.quantity,
                  cell: (context, item) => WebCellText(
                    '${formatQuantity(item.quantity)} ${item.inventoryUnit}',
                    mono: true,
                  ),
                ),
                WebColumn(
                  label: context.tr('web_inv_col_min'),
                  width: 80,
                  alignEnd: true,
                  sortKey: (item) => item.minimumStockLevel,
                  cell: (context, item) => WebCellText(
                    formatQuantity(item.minimumStockLevel),
                    mono: true,
                  ),
                ),
                WebColumn(
                  label: context.tr('web_inv_col_station'),
                  flex: 2,
                  minTableWidth: 900,
                  sortKey: (item) => item.station == null
                      ? null
                      : HospitalityPresets.stationLabel(item.station!, lang),
                  cell: (context, item) => WebCellText(item.station == null
                      ? null
                      : HospitalityPresets.stationLabel(item.station!, lang)),
                ),
                WebColumn(
                  label: context.tr('filter_location'),
                  flex: 3,
                  sortKey: names.location,
                  cell: (context, item) =>
                      WebCellText(names.location(item), tooltip: true),
                ),
                WebColumn(
                  label: context.tr('nav_purchases'),
                  width: 80,
                  cell: (context, item) => item.onShoppingList
                      ? Tooltip(
                          message: context.tr('on_shopping_list_check'),
                          child: Icon(Icons.shopping_bag_outlined,
                              size: 13, color: WebPalette.primary(context)),
                        )
                      : const WebCellText(null),
                ),
                if (canAdjust)
                  WebColumn(
                    label: '',
                    width: 120,
                    alignEnd: true,
                    cell: (_, item) => WebRowButton(
                      label: context.tr(item.isOutOfService86
                          ? 'remove_86_btn'
                          : 'mark_86_btn'),
                      onPressed: () => InventoryItemActions(
                        item: item,
                        restaurantId: widget.restaurantId,
                      ).toggle86(this.context),
                    ),
                  ),
              ],
            ),
    );
  }
}
