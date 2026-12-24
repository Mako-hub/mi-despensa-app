import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/widgets/order_actions.dart';

WebTone orderTone(SupplierOrder order, DateTime now) => switch (order.status) {
      OrderStatus.cancelled => WebTone.neutral,
      OrderStatus.received =>
        order.hasMissing ? WebTone.warning : WebTone.success,
      OrderStatus.sent => order.isLate(now) ? WebTone.danger : WebTone.warning,
    };

/// Total del pedido; con "+" cuando falta el precio de algún producto.
String orderTotalText(String lang, SupplierOrder order) =>
    '${moneyText(lang, order.total)}${order.hasUnpriced ? ' +' : ''}';

/// Un pedido completo, al costado de la planilla.
class WebPurchaseOrderPanel extends StatelessWidget {
  final SupplierOrder order;
  final DateTime now;
  final OrderActions actions;
  final bool canReceive;
  final bool canCancel;
  final bool canSeeCosts;
  final VoidCallback onClose;

  const WebPurchaseOrderPanel({
    super.key,
    required this.order,
    required this.now,
    required this.actions,
    required this.canReceive,
    required this.canCancel,
    required this.canSeeCosts,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final border = Divider(height: 1, color: WebPalette.border(context));
    return WebCard(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context),
            border,
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ..._buildDetails(context),
                  const SizedBox(height: 8),
                  for (final line in order.lines) ...[
                    border,
                    _buildLine(context, line),
                  ],
                ],
              ),
            ),
            border,
            Padding(
              padding: const EdgeInsets.all(12),
              child: _buildActions(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    orderSupplier(order, context.langCode),
                    style: webSans(
                      context,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: WebPalette.title(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.tr('order_number', {'number': order.number}),
                    style: webSans(context,
                        fontSize: 12, color: WebPalette.muted(context)),
                  ),
                  const SizedBox(height: 6),
                  WebToneText(
                    orderStatusLabel(order, context.langCode, now),
                    tone: orderTone(order, now),
                  ),
                ],
              ),
            ),
            WebIconButton(
              icon: Icons.close_rounded,
              tooltip: context.tr('close'),
              onPressed: onClose,
            ),
          ],
        ),
      );

  List<Widget> _buildDetails(BuildContext context) {
    final lang = context.langCode;
    final date = DateFormat.yMd(lang);
    final received = order.status == OrderStatus.received;
    final rows = <(String, String?)>[
      ('order_col_ordered', date.format(order.createdAt.toDate())),
      ('order_by', order.createdByName),
      if (order.expectedAt?.toDate() case final day?)
        ('order_col_arrives', date.format(day)),
      if (order.closedAt?.toDate() case final day? when received)
        ('order_col_closed', date.format(day)),
      if (!order.isOpen)
        (
          received ? 'order_closed_by' : 'order_cancelled_by',
          order.closedByName
        ),
      if (canSeeCosts)
        (
          received ? 'order_col_paid' : 'web_buy_estimated',
          orderTotalText(lang, order)
        ),
      if (order.note case final note?) ('web_col_notes', note),
    ];
    return [
      for (final (label, text) in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: Text(
                  context.tr(label),
                  style: webSans(context,
                      fontSize: 12, color: WebPalette.muted(context)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: Text(
                  text == null || text.isEmpty ? '—' : text,
                  textAlign: TextAlign.end,
                  style: webSans(context,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: WebPalette.ink(context)),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _buildLine(BuildContext context, OrderLine line) {
    final lang = context.langCode;
    final cost = order.status == OrderStatus.received
        ? line.receivedCost
        : line.orderedCost;
    final change = line.priceChange;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.productName,
                  style: webSans(context,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: WebPalette.title(context)),
                ),
                const SizedBox(height: 2),
                Text(
                  orderLineStatus(line, lang),
                  style: webSans(
                    context,
                    fontSize: 11.5,
                    color: line.missing > 0
                        ? WebPalette.warning(context)
                        : WebPalette.muted(context),
                  ),
                ),
              ],
            ),
          ),
          if (canSeeCosts) ...[
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  cost == null ? '—' : moneyText(lang, cost),
                  style: webMono(context, fontSize: 12),
                ),
                if (change != null && change >= 0.005)
                  Tooltip(
                    message: context.tr('order_col_rise'),
                    child: Text(
                      riseText(change),
                      style: webMono(context,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: WebPalette.danger(context)),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    // El panel se cierra al recibir o cancelar; la pantalla no.
    BuildContext screen() => Scaffold.of(context).context;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (order.isOpen && canReceive)
          WebPrimaryButton(
            icon: Icons.inventory_rounded,
            label: context.tr('receive'),
            onPressed: () => actions.receive(screen(), order),
          ),
        WebPrintButton(
          dense: false,
          sheet: () => orderPrintSheet(
            order: order,
            lang: context.langCodeRead,
            showCosts: canSeeCosts,
          ),
        ),
        if (order.isOpen && canCancel)
          WebButton(
            icon: Icons.close_rounded,
            label: context.tr('order_cancel_btn'),
            onPressed: () => actions.cancel(screen(), order),
          ),
      ],
    );
  }
}
