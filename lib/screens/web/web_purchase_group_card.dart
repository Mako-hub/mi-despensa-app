import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_stock_stepper.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';
import 'package:mi_despensa_app/widgets/purchase_actions.dart';

/// Costo estimado; con "+" cuando falta el precio de algún producto.
String purchaseTotalText(String lang, PurchaseGroup group) =>
    '${moneyText(lang, group.cost)}${group.hasUnpriced ? ' +' : ''}';

String webPurchaseTotal(BuildContext context, PurchaseGroup group) =>
    purchaseTotalText(context.langCode, group);

/// Teléfono, correo y notas, en un renglón.
String supplierContact(Supplier? supplier) => [
      supplier?.phone,
      supplier?.email,
      supplier?.notes,
    ].where((text) => text != null && text.isNotEmpty).join(' · ');

/// Pedido a un proveedor: encabezado con acciones y una fila por producto.
class WebPurchaseGroupCard extends StatelessWidget {
  static const double _quantityWidth = 190;
  static const double _stockWidth = 110;
  static const double _costWidth = 104;
  static const double _actionsWidth = 120;

  /// Por debajo se omite el mínimo para que el nombre se pueda leer.
  static const double _minimumMinWidth = 960;

  final PurchaseGroup group;
  final String title;
  final PurchaseActions actions;
  final bool canAdjust;
  final bool canSeeCosts;
  final bool busy;
  final VoidCallback onReceiveAll;

  /// Anota y manda el pedido. Sin permiso, o sin separar por proveedor, es null
  /// y solo se puede copiar o enviar el texto.
  final VoidCallback? onPlaceOrder;

  const WebPurchaseGroupCard({
    super.key,
    required this.group,
    required this.title,
    required this.actions,
    required this.canAdjust,
    required this.canSeeCosts,
    required this.busy,
    required this.onReceiveAll,
    this.onPlaceOrder,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _minimumMinWidth;
          return Column(
            children: [
              _buildHeader(context, wide),
              _buildColumnTitles(context, wide),
              for (final (index, item) in group.items.indexed)
                _buildRow(context, item, index, wide),
            ],
          );
        },
      );

  Widget _buildHeader(BuildContext context, bool wide) {
    final sendable = group.receivable.isNotEmpty;

    return WebSheetSection(
      title: title,
      subtitle: supplierContact(group.supplier),
      // Dos renglones, para que los de abajo sigan alineados.
      height: WebSheet.rowHeight * 2,
      color: WebSheet.groupColor(context),
      actions: [
        if (canSeeCosts)
          Text(
            webPurchaseTotal(context, group),
            style: webMono(
              context,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: WebPalette.title(context),
            ),
          ),
        const SizedBox(width: 4),
        if (onPlaceOrder == null) ...[
          WebButton(
            dense: true,
            icon: Icons.copy_rounded,
            label: context.tr('web_buy_copy'),
            enabled: sendable,
            onPressed: () => actions.copyOrder(context, title, group.items),
          ),
          WebButton(
            dense: true,
            icon: Icons.send_rounded,
            label: context.tr('send'),
            enabled: sendable,
            onPressed: () => actions.shareOrder(context, title, group.items),
          ),
        ],
        WebPrintButton(
          iconOnly: !wide,
          enabled: sendable,
          sheet: () => purchasePrintSheet(
            groups: [group],
            lang: context.langCodeRead,
            titleOf: (_) => title,
            showCosts: canSeeCosts,
          ),
        ),
        if (canAdjust)
          WebButton(
            dense: true,
            icon: Icons.inventory_rounded,
            label: context.tr('web_buy_receive_order'),
            enabled: !busy && sendable,
            onPressed: onReceiveAll,
          ),
        if (onPlaceOrder case final placeOrder?)
          WebPrimaryButton(
            dense: true,
            icon: Icons.send_rounded,
            label: context.tr('order_make_btn'),
            enabled: !busy && sendable,
            onPressed: placeOrder,
          ),
      ],
    );
  }

  /// Las mismas columnas para los títulos y las filas.
  List<Widget> _layout({
    required bool wide,
    required Widget product,
    required Widget stock,
    required Widget minimum,
    required Widget quantity,
    required Widget cost,
    Widget? trailing,
  }) {
    Widget end(double width, Widget child) => SizedBox(
          width: width,
          child: WebSheetCell.text(alignEnd: true, child: child),
        );
    return [
      Expanded(child: WebSheetCell.text(child: product)),
      end(_stockWidth, stock),
      if (wide) end(_stockWidth, minimum),
      SizedBox(
        width: _quantityWidth,
        child: WebSheetCell(
          padding: WebSheetCell.textPadding,
          child: quantity,
        ),
      ),
      if (canSeeCosts) end(_costWidth, cost),
      if (canAdjust) SizedBox(width: _actionsWidth, child: trailing),
    ];
  }

  Widget _buildColumnTitles(BuildContext context, bool wide) {
    Widget label(String key) => WebSheetHeaderLabel(context.tr(key));
    return WebSheetHeaderRow(
      children: _layout(
        wide: wide,
        product: label('web_inv_col_product'),
        stock: label('web_inv_col_stock'),
        minimum: label('web_inv_col_min'),
        quantity: label('quantity_to_buy_label'),
        cost: label('web_buy_estimated'),
      ),
    );
  }

  Widget _buildRow(
    BuildContext context,
    InventoryItem item,
    int index,
    bool wide,
  ) {
    // La fila deja de existir al recibir o quitar; la pantalla no.
    BuildContext screen() => Scaffold.of(context).context;
    final quantity = item.quantityToBuy ?? 0;
    final cost = purchaseCost(item);
    final low = item.quantity < item.minimumStockLevel;
    String amount(double value) =>
        '${InventoryItemActions.formatQuantity(value)} ${item.inventoryUnit}';

    return Container(
      key: ValueKey(item.id),
      height: WebSheet.rowHeight,
      decoration: BoxDecoration(
        color: WebSheet.rowColor(context, index),
        border: Border(bottom: BorderSide(color: WebSheet.rowLine(context))),
      ),
      // Los toques dentro de la fila se dibujan sobre su fondo.
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _layout(
            wide: wide,
            product: WebCellText(item.productName, strong: true, tooltip: true),
            stock: WebCellText(
              amount(item.quantity),
              mono: true,
              color: low ? WebPalette.warning(context) : null,
            ),
            minimum: WebCellText(amount(item.minimumStockLevel), mono: true),
            quantity: WebQuantityStepper(
              quantity: quantity,
              unit: purchaseUnit(item),
              enabled: canAdjust && !busy,
              dense: true,
              onAdjust: (delta) =>
                  actions.setQuantity(context, item, quantity + delta),
              onSet: (value) => actions.setQuantity(context, item, value),
            ),
            cost: WebCellText(
              cost == null ? null : webMoney(context, cost),
              mono: true,
            ),
            trailing: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: WebRowButton(
                    label: context.tr('receive'),
                    onPressed:
                        busy ? null : () => actions.receive(screen(), item),
                  ),
                ),
                const SizedBox(width: 4),
                WebRowIconButton(
                  icon: Icons.close_rounded,
                  tooltip: context.tr('remove_from_list_tooltip'),
                  onPressed: busy ? null : () => actions.remove(screen(), item),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
