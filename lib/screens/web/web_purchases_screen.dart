import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_purchase_group_card.dart';
import 'package:mi_despensa_app/screens/web/web_purchase_orders.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:mi_despensa_app/widgets/order_actions.dart';
import 'package:mi_despensa_app/widgets/purchase_actions.dart';

enum _Tab { list, open, done }

/// Compras de la consola web: lo que hay que pedir a cada proveedor, los
/// pedidos en camino y los ya recibidos.
class WebPurchasesScreen extends StatefulWidget {
  final String restaurantId;

  const WebPurchasesScreen({super.key, required this.restaurantId});

  @override
  State<WebPurchasesScreen> createState() => _WebPurchasesScreenState();
}

class _WebPurchasesScreenState extends State<WebPurchasesScreen> {
  static const _inventoryPageIndex = 1;

  /// Por debajo, imprimir muestra solo el ícono.
  static const double _labelsMinWidth = 960;

  _Tab _tab = _Tab.list;
  bool _grouped = true;
  bool _busy = false;

  PurchaseActions get _actions => PurchaseActions(widget.restaurantId);

  /// Evita registrar dos veces la misma compra con un doble clic.
  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfigProvider>();
    final canAdjust = config.canAdjustStock(widget.restaurantId);
    final canOrder =
        _grouped && config.canManageRestaurant(widget.restaurantId);
    final inventory = context.watch<InventoryManagementProvider>();
    final items = [
      for (final item in inventory.inventoryItems)
        if (item.onShoppingList) item,
    ];
    final all = PurchaseGroup.all(items);
    final groups =
        _grouped ? PurchaseGroup.bySupplier(items, inventory.suppliers) : [all];
    final onTheWay = inventory.orders.where((order) => order.isOpen).length;
    String tab(String key, int count) =>
        count == 0 ? context.tr(key) : '${context.tr(key)} ($count)';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (_, constraints) => WebSheetHeader(
              title: context.tr('nav_purchases'),
              count:
                  _tab != _Tab.list || items.isEmpty ? null : _summaryOf(all),
              actions: [
                if (_tab == _Tab.list && items.isNotEmpty) ...[
                  WebSegmentedControl<bool>(
                    segments: [
                      WebSegment(
                          value: true,
                          label: context.tr('web_buy_by_supplier')),
                      WebSegment(
                          value: false, label: context.tr('web_buy_one_list')),
                    ],
                    selected: _grouped,
                    onChanged: (grouped) => setState(() => _grouped = grouped),
                  ),
                  WebButton(
                    icon: Icons.picture_as_pdf_outlined,
                    label: 'PDF',
                    enabled: !_busy,
                    onPressed: () =>
                        _run(() => _actions.sharePdf(context, all.items)),
                  ),
                  WebPrintButton(
                    iconOnly: constraints.maxWidth < _labelsMinWidth,
                    dense: false,
                    enabled: all.receivable.isNotEmpty,
                    sheet: () => purchasePrintSheet(
                      groups: groups,
                      lang: context.langCodeRead,
                      titleOf: _grouped ? _titleOf : null,
                      showCosts: context.read<AppConfigProvider>().canSeeCosts,
                    ),
                  ),
                  if (canAdjust)
                    WebPrimaryButton(
                      icon: Icons.inventory_rounded,
                      label: context.tr('web_buy_receive_all'),
                      enabled: !_busy && all.receivable.isNotEmpty,
                      onPressed: () =>
                          _run(() => _actions.receiveAll(context, all.items)),
                    ),
                ],
              ],
            ),
          ),
          WebTabBar<_Tab>(
            tabs: {
              _Tab.list: tab('orders_tab_list', items.length),
              _Tab.open: tab('orders_tab_open', onTheWay),
              _Tab.done: context.tr('orders_tab_done'),
            },
            selected: _tab,
            onChanged: (tab) => setState(() => _tab = tab),
          ),
          if (_tab != _Tab.list)
            Expanded(
              child: WebPurchaseOrders(
                key: ValueKey(_tab),
                restaurantId: widget.restaurantId,
                open: _tab == _Tab.open,
              ),
            )
          else if (items.isEmpty)
            Padding(
              padding: WebColors.pagePadding,
              child: _buildEmpty(inventory),
            )
          else
            Expanded(
              child: ColoredBox(
                color: WebPalette.surface(context),
                child: WebSheetRules(
                  child: ListView.builder(
                    itemCount: groups.length,
                    // Sin tapar el context de la pantalla: la tarjeta desaparece al
                    // recibir su pedido y el aviso se perdería.
                    itemBuilder: (_, index) {
                      final group = groups[index];
                      return WebPurchaseGroupCard(
                        key: ValueKey('group_${group.supplier?.id}_$_grouped'),
                        group: group,
                        title: _titleOf(group),
                        actions: _actions,
                        canAdjust: canAdjust,
                        canSeeCosts:
                            context.read<AppConfigProvider>().canSeeCosts,
                        busy: _busy,
                        onReceiveAll: () => _run(
                            () => _actions.receiveAll(context, group.items)),
                        onPlaceOrder: !canOrder
                            ? null
                            : () => _run(() => OrderActions(widget.restaurantId)
                                .place(context, group)),
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _titleOf(PurchaseGroup group) {
    if (!_grouped) return context.tr('general');
    return group.supplier?.name ?? context.trRead('unassigned_supplier');
  }

  String _summaryOf(PurchaseGroup all) => [
        context.trPlural('assigned_products_count', all.items.length),
        if (context.watch<AppConfigProvider>().canSeeCosts)
          '${context.tr('web_buy_estimated')}: ${webPurchaseTotal(context, all)}',
      ].join(' · ');

  Widget _buildEmpty(InventoryManagementProvider inventory) {
    if (inventory.isLoading) return const WebSkeleton(height: 140);
    final error = inventory.error;
    if (error != null) {
      return WebEmptyPanel(icon: Icons.cloud_off_rounded, title: error);
    }
    final navigate = WebShellScope.maybeOf(context)?.onNavigate;
    return WebEmptyPanel(
      icon: Icons.shopping_basket_outlined,
      title: context.tr('shopping_empty_title'),
      message: context.tr('web_buy_empty_msg'),
      action: navigate == null
          ? null
          : WebButton(
              label: context.tr('web_go_inventory'),
              onPressed: () => navigate(_inventoryPageIndex),
            ),
    );
  }
}
