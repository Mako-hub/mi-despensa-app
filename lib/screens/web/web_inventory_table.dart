import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/screens/web/web_stock_stepper.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';

/// Badge de situación; null cuando el stock está normal.
Widget? webStockBadge(BuildContext context, InventoryItem item) {
  final status = StockStatus.of(item);
  final label = switch (status) {
    StockStatus.maintenance => context.tr('status_in_maintenance'),
    StockStatus.outOfStock => context.tr('status_out_of_stock'),
    StockStatus.outOfService86 => '86',
    StockStatus.low => context.tr('status_low_stock'),
    StockStatus.ok => null,
  };
  if (label == null) return null;
  final warning = status == StockStatus.low;
  return WebBadge(
    text: label,
    dot: false,
    fill: warning
        ? WebPalette.warningSoft(context)
        : WebPalette.dangerSoft(context),
    textColor:
        warning ? WebPalette.warning(context) : WebPalette.danger(context),
  );
}

/// Color del vencimiento: rojo si pasó, ámbar si es en los próximos días.
Color webExpiryColor(BuildContext context, InventoryItem item, DateTime now) {
  final days = daysToExpiry(item, now);
  if (days == null || days > InventoryQuery.expiringDays) {
    return WebPalette.ink2(context);
  }
  return days < 0 ? WebPalette.danger(context) : WebPalette.warning(context);
}

String webMoney(BuildContext context, double value) =>
    '\$${NumberFormat('#,##0', context.langCode).format(value)}';

/// Con signo adelante del símbolo: −$120, +$80.
String webSignedMoney(BuildContext context, double value) {
  final amount = webMoney(context, value.abs());
  if (value == 0) return amount;
  return '${value < 0 ? '−' : '+'}$amount';
}

class _Column {
  final InventorySort sort;
  final String label;
  final int flex;
  final double? width;
  final bool alignEnd;

  const _Column(
    this.sort,
    this.label, {
    this.flex = 0,
    this.width,
    this.alignEnd = false,
  });

  Widget wrap(Widget child) {
    final cell = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Align(
        alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
        child: child,
      ),
    );
    return width == null
        ? Expanded(flex: flex, child: cell)
        : SizedBox(width: width, child: cell);
  }
}

class WebInventoryTable extends StatelessWidget {
  static const double _rowHeight = 46;
  static const double _checkboxWidth = 40;
  static const double _menuWidth = 40;

  /// Por debajo, categoría y proveedor quedan solo en el panel de detalle.
  static const double _allColumnsMinWidth = 960;

  static const _columns = [
    _Column(InventorySort.product, 'web_inv_col_product', flex: 5),
    _Column(InventorySort.stock, 'web_inv_col_stock', width: 176),
    _Column(InventorySort.minimum, 'web_inv_col_min',
        width: 84, alignEnd: true),
    _Column(InventorySort.location, 'filter_location', flex: 3),
    _Column(InventorySort.category, 'filter_category', flex: 2),
    _Column(InventorySort.supplier, 'web_inv_col_supplier', flex: 2),
    _Column(InventorySort.expiry, 'expiry_date_label', width: 108),
    _Column(InventorySort.value, 'web_inv_col_value',
        width: 86, alignEnd: true),
  ];

  final List<InventoryItem> items;
  final InventoryNames names;
  final DateTime now;
  final InventoryQuery query;
  final Set<String> selectedIds;
  final String? openItemId;
  final bool canAdjust;
  final bool canManage;
  final InventoryItemActions Function(InventoryItem item) actionsFor;
  final ValueChanged<InventorySort> onSort;
  final ValueChanged<String> onToggle;
  final ValueChanged<bool> onToggleAll;
  final ValueChanged<InventoryItem> onOpen;

  const WebInventoryTable({
    super.key,
    required this.items,
    required this.names,
    required this.now,
    required this.query,
    required this.selectedIds,
    required this.openItemId,
    required this.canAdjust,
    required this.canManage,
    required this.actionsFor,
    required this.onSort,
    required this.onToggle,
    required this.onToggleAll,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) => WebCard(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(WebColors.radius - 1),
          child: Material(
            type: MaterialType.transparency,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final columns = [
                  for (final column in _columns)
                    if (constraints.maxWidth >= _allColumnsMinWidth ||
                        (column.sort != InventorySort.category &&
                            column.sort != InventorySort.supplier))
                      column,
                ];
                return Column(
                  children: [
                    _buildHeader(context, columns),
                    Expanded(
                      child: ListView.builder(
                        itemExtent: _rowHeight,
                        itemCount: items.length,
                        itemBuilder: (context, index) =>
                            _buildRow(context, columns, items[index]),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

  Widget _buildHeader(BuildContext context, List<_Column> columns) {
    final count = items.where((item) => selectedIds.contains(item.id)).length;
    return Container(
      height: 36,
      color: WebPalette.surface2(context),
      child: Row(
        children: [
          SizedBox(
            width: _checkboxWidth,
            child: canAdjust
                ? Tooltip(
                    message: context.tr('web_inv_select_all'),
                    child: Checkbox(
                      tristate: true,
                      value: count == 0
                          ? false
                          : count == items.length
                              ? true
                              : null,
                      onChanged: (_) => onToggleAll(count < items.length),
                    ),
                  )
                : null,
          ),
          for (final column in columns)
            column.wrap(_buildHeaderLabel(context, column)),
          const SizedBox(width: _menuWidth),
        ],
      ),
    );
  }

  Widget _buildHeaderLabel(BuildContext context, _Column column) {
    final active = query.sort == column.sort;
    final color =
        active ? WebPalette.title(context) : WebPalette.muted(context);
    return InkWell(
      onTap: () => onSort(column.sort),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              context.tr(column.label),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: webSans(
                context,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          if (active)
            Icon(
              query.ascending
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 13,
              color: color,
            ),
        ],
      ),
    );
  }

  Widget _buildRow(
      BuildContext context, List<_Column> columns, InventoryItem item) {
    final selected = selectedIds.contains(item.id);
    return Material(
      key: ValueKey(item.id),
      color: item.id == openItemId || selected
          ? WebPalette.primarySoft(context)
          : Colors.transparent,
      shape: Border(bottom: BorderSide(color: WebPalette.border(context))),
      child: InkWell(
        onTap: () => onOpen(item),
        hoverColor: WebPalette.primary(context).withValues(alpha: 0.05),
        child: Row(
          children: [
            SizedBox(
              width: _checkboxWidth,
              child: canAdjust
                  ? Checkbox(
                      value: selected,
                      onChanged: (_) => onToggle(item.id),
                    )
                  : null,
            ),
            for (final column in columns)
              column.wrap(_buildCell(context, column.sort, item)),
            SizedBox(
              width: _menuWidth,
              child: _RowMenu(
                item: item,
                actions: actionsFor(item),
                canAdjust: canAdjust,
                canManage: canManage,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCell(
      BuildContext context, InventorySort column, InventoryItem item) {
    final expiry = item.expiryDate?.toDate();
    final value = stockValue(item);
    return switch (column) {
      InventorySort.product => _buildProduct(context, item),
      InventorySort.stock => WebStockStepper(
          item: item,
          actions: actionsFor(item),
          enabled: canAdjust,
        ),
      InventorySort.minimum => _text(
          context, InventoryItemActions.formatQuantity(item.minimumStockLevel)),
      InventorySort.location => _text(context, names.location(item)),
      InventorySort.category => _text(context, names.category(item)),
      InventorySort.supplier => _text(context, names.supplier(item)),
      InventorySort.expiry => _text(
          context,
          expiry == null
              ? null
              : DateFormat.yMd(context.langCode).format(expiry),
          color: webExpiryColor(context, item, now),
        ),
      InventorySort.value =>
        _text(context, value == null ? null : webMoney(context, value)),
    };
  }

  Widget _buildProduct(BuildContext context, InventoryItem item) {
    final badge = webStockBadge(context, item);
    return Row(
      children: [
        Flexible(
          child: Tooltip(
            message: item.productName,
            waitDuration: const Duration(milliseconds: 600),
            child: Text(
              item.productName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: webSans(
                context,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: WebPalette.title(context),
              ),
            ),
          ),
        ),
        if (badge != null) ...[const SizedBox(width: 8), badge],
        if (item.onShoppingList) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: context.tr('on_shopping_list_check'),
            child: Icon(Icons.shopping_bag_outlined,
                size: 15, color: WebPalette.primary(context)),
          ),
        ],
      ],
    );
  }

  Widget _text(BuildContext context, String? text, {Color? color}) => Text(
        text ?? '—',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: webTabular(webSans(
          context,
          fontSize: 12.5,
          color: text == null
              ? WebPalette.muted(context)
              : color ?? WebPalette.ink2(context),
        )),
      );
}

class _RowMenu extends StatelessWidget {
  final InventoryItem item;
  final InventoryItemActions actions;
  final bool canAdjust;
  final bool canManage;

  const _RowMenu({
    required this.item,
    required this.actions,
    required this.canAdjust,
    required this.canManage,
  });

  @override
  Widget build(BuildContext context) {
    PopupMenuItem<void Function(BuildContext)> entry(
            String label, void Function(BuildContext) action,
            {Color? color}) =>
        PopupMenuItem(
          value: action,
          child: Text(context.trRead(label), style: TextStyle(color: color)),
        );

    return PopupMenuButton<void Function(BuildContext)>(
      tooltip: context.tr('web_inv_more_actions'),
      icon: Icon(Icons.more_horiz_rounded,
          size: 18, color: WebPalette.muted(context)),
      // El de la pantalla: el de la fila deja de existir si se elimina el ítem.
      onSelected: (action) => action(Scaffold.of(context).context),
      itemBuilder: (_) => [
        if (canAdjust) ...[
          entry(item.onShoppingList ? 'remove_from_list_tooltip' : 'order_btn',
              (c) => actions.toggleShoppingList(c, !item.onShoppingList)),
          entry('action_record_waste', actions.recordWaste),
          entry(item.isOutOfService86 ? 'action_unmark_86' : 'action_mark_86',
              actions.toggle86),
        ],
        entry('action_print_qr', actions.printQr),
        if (canManage) ...[
          entry('action_edit_item', actions.edit),
          entry('action_delete_item', actions.delete,
              color: WebPalette.danger(context)),
        ],
      ],
    );
  }
}
