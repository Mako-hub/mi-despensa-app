import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/currency.dart';
import 'package:mi_despensa_app/widgets/order_actions.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

/// Pedidos a proveedores en Android: los que están en camino o, si no, los ya
/// cerrados.
class PurchaseOrdersTab extends StatelessWidget {
  final bool open;

  const PurchaseOrdersTab({super.key, required this.open});

  /// Primero lo que llega antes; sin fecha, al final.
  static int _byArrival(SupplierOrder a, SupplierOrder b) {
    final first = a.expectedAt;
    final second = b.expectedAt;
    if (first == null || second == null) {
      return first == second
          ? 0
          : first == null
              ? 1
              : -1;
    }
    return first.compareTo(second);
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryManagementProvider>();
    final orders = [
      for (final order in inventory.orders)
        if (order.isOpen == open) order,
    ];
    if (open) orders.sort(_byArrival);
    if (orders.isEmpty) {
      final failed = inventory.ordersError != null;
      return EmptyState(
        icon: failed
            ? Icons.cloud_off_rounded
            : open
                ? Icons.local_shipping_outlined
                : Icons.receipt_long_outlined,
        title: context.tr(failed
            ? 'orders_load_error'
            : open
                ? 'orders_open_empty_title'
                : 'orders_done_empty_title'),
        message: failed
            ? null
            : context
                .tr(open ? 'orders_open_empty_msg' : 'orders_done_empty_msg'),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: orders.length,
      itemBuilder: (_, index) => _OrderCard(
        key: ValueKey(orders[index].id),
        order: orders[index],
        screen: context,
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final SupplierOrder order;

  /// Para los avisos: la tarjeta desaparece al recibir el pedido.
  final BuildContext screen;

  const _OrderCard({super.key, required this.order, required this.screen});

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfigProvider>();
    final venueId = config.selectedRestaurant?.id ?? '';
    final canSeeCosts = config.canSeeCosts;
    final lang = context.langCode;
    final now = DateTime.now();
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    final received = order.status == OrderStatus.received;
    final color = switch (order.status) {
      OrderStatus.cancelled => muted,
      OrderStatus.received =>
        order.hasMissing ? AppColors.amber : AppColors.forestMid,
      OrderStatus.sent =>
        order.isLate(now) ? AppColors.danger : AppColors.amber,
    };
    String day(DateTime value) => DateFormat.MMMEd(lang).format(value);
    final total = withCurrency(NumberFormat('#,##0', lang).format(order.total));
    final arrival =
        (order.isOpen ? order.expectedAt : order.closedAt)?.toDate();
    final actions = OrderActions(venueId);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text(
                orderSupplier(order, lang),
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        context.tr('order_number', {'number': order.number}),
                        context.trPlural(
                            'assigned_products_count', order.lines.length),
                        if (canSeeCosts)
                          '$total${order.hasUnpriced ? ' +' : ''}',
                      ].join(' · '),
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusPill(
                          label: orderStatusLabel(order, lang, now),
                          color: color,
                        ),
                        if (arrival != null)
                          Text(day(arrival),
                              style: TextStyle(fontSize: 12, color: muted)),
                      ],
                    ),
                  ],
                ),
              ),
              children: [
                for (final line in order.lines)
                  _buildLine(context, line, muted, canSeeCosts),
                if (order.note case final note?)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(context.tr('order_note_line', {'note': note}),
                        style: TextStyle(fontSize: 12, color: muted)),
                  ),
                const SizedBox(height: 6),
                Text(
                  [
                    '${context.tr('order_by')}: ${order.createdByName}, '
                        '${day(order.createdAt.toDate())}',
                    if (!order.isOpen)
                      '${context.tr(received ? 'order_closed_by' : 'order_cancelled_by')}: '
                          '${order.closedByName ?? '—'}',
                  ].join(' · '),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                if (order.isOpen && config.canManageRestaurant(venueId))
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: () => actions.cancel(screen, order),
                      child: Text(context.tr('order_cancel_btn')),
                    ),
                  ),
              ],
            ),
          ),
          if (order.isOpen && config.canAdjustStock(venueId))
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46)),
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: Text(context.tr('receive')),
                onPressed: () => actions.receive(screen, order),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLine(
      BuildContext context, OrderLine line, Color muted, bool canSeeCosts) {
    final change = line.priceChange;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.productName,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w600)),
                Text(orderLineStatus(line, context.langCode),
                    style: TextStyle(fontSize: 12, color: muted)),
              ],
            ),
          ),
          if (canSeeCosts && change != null && change >= 0.005) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: context.tr('order_col_rise'),
              child: Text(
                riseText(change),
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.danger),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
