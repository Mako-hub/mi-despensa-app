import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/screens/web/web_stock_stepper.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';
import 'package:mi_despensa_app/widgets/purchase_actions.dart';

/// Costo estimado; con "+" cuando falta el precio de algún producto.
String webPurchaseTotal(BuildContext context, PurchaseGroup group) =>
    '${webMoney(context, group.cost)}${group.hasUnpriced ? ' +' : ''}';

/// Pedido a un proveedor: encabezado con acciones y una fila por producto.
class WebPurchaseGroupCard extends StatelessWidget {
  static const double _quantityWidth = 190;
  static const double _stockWidth = 110;
  static const double _costWidth = 100;
  static const double _actionsWidth = 172;

  /// Por debajo se omite el mínimo para que el nombre se pueda leer.
  static const double _minimumMinWidth = 960;

  final PurchaseGroup group;
  final String title;
  final PurchaseActions actions;
  final bool canAdjust;
  final bool busy;
  final VoidCallback onReceiveAll;

  const WebPurchaseGroupCard({
    super.key,
    required this.group,
    required this.title,
    required this.actions,
    required this.canAdjust,
    required this.busy,
    required this.onReceiveAll,
  });

  @override
  Widget build(BuildContext context) => WebCard(
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= _minimumMinWidth;
              return Column(
                children: [
                  _buildHeader(context),
                  _buildColumnTitles(context, wide),
                  for (final item in group.items)
                    _buildRow(context, item, wide),
                ],
              );
            },
          ),
        ),
      );

  Widget _buildHeader(BuildContext context) {
    final contact = [
      group.supplier?.phone,
      group.supplier?.email,
      group.supplier?.notes,
    ].where((text) => text != null && text.isNotEmpty).join(' · ');
    final sendable = group.receivable.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: webSans(
                    context,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.title(context),
                  ),
                ),
                if (contact.isNotEmpty)
                  Text(
                    contact,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: webSans(context,
                        fontSize: 12, color: WebPalette.muted(context)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            webPurchaseTotal(context, group),
            style: webTabular(webSans(
              context,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: WebPalette.title(context),
            )),
          ),
          const SizedBox(width: 12),
          WebButton(
            icon: Icons.copy_rounded,
            label: context.tr('web_buy_copy'),
            enabled: sendable,
            onPressed: () => actions.copyOrder(context, title, group.items),
          ),
          const SizedBox(width: 6),
          WebButton(
            icon: Icons.send_rounded,
            label: context.tr('send'),
            enabled: sendable,
            onPressed: () => actions.shareOrder(context, title, group.items),
          ),
          if (canAdjust) ...[
            const SizedBox(width: 6),
            WebButton(
              icon: Icons.inventory_rounded,
              label: context.tr('web_buy_receive_order'),
              enabled: !busy && sendable,
              onPressed: onReceiveAll,
            ),
          ],
        ],
      ),
    );
  }

  Widget _layout({
    required bool wide,
    required Widget product,
    required Widget stock,
    required Widget minimum,
    required Widget quantity,
    required Widget cost,
    Widget? trailing,
  }) =>
      Row(
        children: [
          const SizedBox(width: 16),
          Expanded(child: product),
          SizedBox(width: _stockWidth, child: _end(stock)),
          if (wide) SizedBox(width: _stockWidth, child: _end(minimum)),
          const SizedBox(width: 16),
          SizedBox(width: _quantityWidth, child: quantity),
          SizedBox(width: _costWidth, child: _end(cost)),
          SizedBox(width: _actionsWidth, child: trailing),
        ],
      );

  Widget _end(Widget child) =>
      Align(alignment: Alignment.centerRight, child: child);

  Widget _buildColumnTitles(BuildContext context, bool wide) {
    Widget label(String key) => Text(
          context.tr(key),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: webSans(
            context,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: WebPalette.muted(context),
          ),
        );
    return Container(
      height: 32,
      color: WebPalette.surface2(context),
      child: _layout(
        wide: wide,
        product: label('web_inv_col_product'),
        stock: label('web_inv_col_stock'),
        minimum: label('web_inv_col_min'),
        quantity: Center(child: label('quantity_to_buy_label')),
        cost: label('web_buy_estimated'),
      ),
    );
  }

  Widget _buildRow(BuildContext context, InventoryItem item, bool wide) {
    // La fila deja de existir al recibir o quitar; la pantalla no.
    BuildContext screen() => Scaffold.of(context).context;
    final quantity = item.quantityToBuy ?? 0;
    final cost = purchaseCost(item);
    final low = item.quantity < item.minimumStockLevel;
    Widget text(String value, {Color? color}) => Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: webTabular(webSans(context,
              fontSize: 12.5, color: color ?? WebPalette.ink2(context))),
        );
    String amount(double value) =>
        '${InventoryItemActions.formatQuantity(value)} ${item.inventoryUnit}';

    return Container(
      key: ValueKey(item.id),
      height: 46,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: WebPalette.border(context))),
      ),
      child: _layout(
        wide: wide,
        product: Tooltip(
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
        stock: text(amount(item.quantity),
            color: low ? WebPalette.warning(context) : null),
        minimum: text(amount(item.minimumStockLevel)),
        quantity: WebQuantityStepper(
          quantity: quantity,
          unit: purchaseUnit(item),
          enabled: canAdjust && !busy,
          onAdjust: (delta) =>
              actions.setQuantity(context, item, quantity + delta),
          onSet: (value) => actions.setQuantity(context, item, value),
        ),
        cost: text(cost == null ? '—' : webMoney(context, cost)),
        trailing: canAdjust
            ? Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed:
                          busy ? null : () => actions.receive(screen(), item),
                      child: Text(
                        context.tr('receive'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 17),
                    tooltip: context.tr('remove_from_list_tooltip'),
                    onPressed:
                        busy ? null : () => actions.remove(screen(), item),
                  ),
                ],
              )
            : null,
      ),
    );
  }
}
