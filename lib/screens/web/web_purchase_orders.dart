import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_purchase_order_panel.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_side_panel.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/order_actions.dart';

enum _Filter {
  all('web_inv_tile_total'),
  late('orders_late'),
  today('orders_today'),
  short('order_short'),
  rises('orders_rises');

  final String label;

  const _Filter(this.label);

  bool matches(SupplierOrder order, DateTime now) => switch (this) {
        all => true,
        late => order.isLate(now),
        today => order.daysToArrive(now) == 0,
        short => order.hasMissing,
        rises => order.biggestRise != null,
      };
}

/// Pedidos a proveedores: los que están en camino o, si no, los ya cerrados.
class WebPurchaseOrders extends StatefulWidget {
  final String restaurantId;
  final bool open;
  final DateTime Function() now;

  const WebPurchaseOrders({
    super.key,
    required this.restaurantId,
    required this.open,
    this.now = DateTime.now,
  });

  @override
  State<WebPurchaseOrders> createState() => _WebPurchaseOrdersState();
}

class _WebPurchaseOrdersState extends State<WebPurchaseOrders> {
  static const double _sidePanelMinWidth = 1040;

  final _table = WebTableController<SupplierOrder>();
  _Filter _filter = _Filter.all;
  String? _openId;

  OrderActions get _actions => OrderActions(widget.restaurantId);

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfigProvider>();
    final inventory = context.watch<InventoryManagementProvider>();
    final canReceive = config.canAdjustStock(widget.restaurantId);
    final canSeeCosts = config.canSeeCosts;
    final now = widget.now();
    final all = [
      for (final order in inventory.orders)
        if (order.isOpen == widget.open) order,
    ];
    if (all.isEmpty) return _buildEmpty(inventory.ordersError);

    final visible = [
      for (final order in all)
        if (_filter.matches(order, now)) order,
    ];
    final selected = all.where((order) => order.id == _openId).firstOrNull;
    final filters = [
      (_Filter.all, null),
      if (widget.open) ...[
        (_Filter.late, WebPalette.danger(context)),
        (_Filter.today, WebPalette.info(context)),
      ] else ...[
        (_Filter.short, WebPalette.warning(context)),
        if (canSeeCosts) (_Filter.rises, WebPalette.danger(context)),
      ],
    ];
    final title =
        context.tr(widget.open ? 'orders_tab_open' : 'orders_tab_done');

    return WebTablePage(
      tiles: [
        for (final (filter, color) in filters)
          WebSheetTile(
            label: context.tr(filter.label),
            value: '${all.where((o) => filter.matches(o, now)).length}',
            color: color,
            active: _filter == filter,
            onTap: () => setState(() => _filter = filter),
          ),
      ],
      toolbar: [
        WebStat(label: context.tr('web_showing'), value: '${visible.length}'),
        WebPrintButton(
          enabled: visible.isNotEmpty,
          sheet: () => PrintSheet(
            title: '${context.trRead('nav_purchases')} · $title',
            note: _filter == _Filter.all ? null : context.trRead(_filter.label),
            sections: [_table.printSection()],
          ),
        ),
      ],
      child: WebSidePanelLayout(
        sideBySideMinWidth: _sidePanelMinWidth,
        panel: selected == null
            ? null
            : WebPurchaseOrderPanel(
                key: ValueKey(selected.id),
                order: selected,
                now: now,
                actions: _actions,
                canReceive: canReceive,
                canCancel: config.canManageRestaurant(widget.restaurantId),
                canSeeCosts: canSeeCosts,
                onClose: () => setState(() => _openId = null),
              ),
        child: visible.isEmpty
            ? WebTableEmpty(
                icon: Icons.search_off_rounded,
                title: context.tr('no_results_title'),
              )
            : _buildTable(visible, now, canReceive, canSeeCosts),
      ),
    );
  }

  Widget _buildEmpty(String? error) => WebTablePage(
        child: WebTableEmpty(
          icon: error != null
              ? Icons.cloud_off_rounded
              : widget.open
                  ? Icons.local_shipping_outlined
                  : Icons.receipt_long_outlined,
          title: context.tr(error != null
              ? 'orders_load_error'
              : widget.open
                  ? 'orders_open_empty_title'
                  : 'orders_done_empty_title'),
          message: error != null
              ? null
              : context.tr(widget.open
                  ? 'orders_open_empty_msg'
                  : 'orders_done_empty_msg'),
        ),
      );

  Widget _buildTable(List<SupplierOrder> orders, DateTime now, bool canReceive,
      bool canSeeCosts) {
    final lang = context.langCode;
    final date = DateFormat.yMd(lang);
    String? day(DateTime? value) => value == null ? null : date.format(value);
    String status(SupplierOrder order) => orderStatusLabel(order, lang, now);
    String? rise(SupplierOrder order) => switch (order.biggestRise) {
          final change? => riseText(change),
          null => null,
        };
    final open = widget.open;
    DateTime? arrival(SupplierOrder order) => switch (order.status) {
          OrderStatus.sent => order.expectedAt,
          OrderStatus.received => order.closedAt,
          OrderStatus.cancelled => null,
        }
            ?.toDate();

    return WebDataTable<SupplierOrder>(
      controller: _table,
      rows: orders,
      idOf: (order) => order.id,
      openId: _openId,
      onRowTap: (order) =>
          setState(() => _openId = _openId == order.id ? null : order.id),
      // En camino, primero lo que llega antes; cerrados, lo último.
      initialSort: open ? 4 : 0,
      initialAscending: open,
      columns: [
        WebColumn(
          label: context.tr('order_col_number'),
          width: 64,
          sortKey: (order) => order.number,
          text: (order) => '${order.number}',
          cell: (context, order) => WebCellText('${order.number}', mono: true),
        ),
        WebColumn(
          label: context.tr('web_inv_col_supplier'),
          flex: 3,
          sortKey: (order) => InventoryQuery.fold(orderSupplier(order, lang)),
          text: (order) => orderSupplier(order, lang),
          cell: (context, order) => WebCellText(orderSupplier(order, lang),
              strong: true, tooltip: true),
        ),
        WebColumn(
          label: context.tr('order_col_products'),
          width: 90,
          alignEnd: true,
          sortKey: (order) => order.lines.length,
          text: (order) => '${order.lines.length}',
          cell: (context, order) =>
              WebCellText('${order.lines.length}', mono: true),
        ),
        WebColumn(
          label: context.tr('order_col_ordered'),
          width: 110,
          minTableWidth: 880,
          sortKey: (order) => order.createdAt.millisecondsSinceEpoch,
          text: (order) => day(order.createdAt.toDate()),
          cell: (context, order) =>
              WebCellText(day(order.createdAt.toDate()), mono: true),
        ),
        WebColumn(
          label: context.tr(open ? 'order_col_arrives' : 'order_col_closed'),
          width: 110,
          // Lo que no tiene fecha va al final.
          sortKey: (order) =>
              arrival(order)?.millisecondsSinceEpoch ?? 8640000000000000,
          text: (order) => day(arrival(order)),
          cell: (context, order) => WebCellText(
            day(arrival(order)),
            mono: true,
            color: order.isLate(now) ? WebPalette.danger(context) : null,
          ),
        ),
        WebColumn(
          label: context.tr('web_col_status'),
          width: 150,
          sortKey: status,
          text: status,
          cell: (context, order) =>
              WebToneText(status(order), tone: orderTone(order, now)),
        ),
        if (canSeeCosts) ...[
          WebColumn(
            label: context.tr(open ? 'web_buy_estimated' : 'order_col_paid'),
            width: 110,
            alignEnd: true,
            sortKey: (order) => order.total,
            text: (order) => orderTotalText(lang, order),
            cell: (context, order) =>
                WebCellText(orderTotalText(lang, order), mono: true),
          ),
          if (!open)
            WebColumn(
              label: context.tr('order_col_rise'),
              width: 124,
              alignEnd: true,
              minTableWidth: 860,
              sortKey: (order) => order.biggestRise ?? 0,
              text: rise,
              cell: (context, order) => WebCellText(rise(order),
                  mono: true, color: WebPalette.danger(context)),
            ),
        ],
        WebColumn(
          label: context.tr(open ? 'order_by' : 'order_closed_by'),
          flex: 2,
          minTableWidth: 960,
          text: (order) => open
              ? order.createdByName
              : order.status == OrderStatus.received
                  ? order.closedByName
                  : null,
          cell: (context, order) => WebCellText(
            open
                ? order.createdByName
                : order.status == OrderStatus.received
                    ? order.closedByName
                    : null,
            tooltip: true,
          ),
        ),
        if (open && canReceive)
          WebColumn(
            label: '',
            width: 104,
            alignEnd: true,
            // Con el contexto de la pantalla: la fila desaparece al recibir.
            cell: (_, order) => WebRowButton(
              label: context.tr('receive'),
              onPressed: () => _actions.receive(context, order),
            ),
          ),
      ],
    );
  }
}
