import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_purchase_group_card.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:mi_despensa_app/widgets/purchase_actions.dart';

/// Compras de la consola web: un pedido por proveedor, con cantidades
/// editables, costo estimado y recepción de la mercadería.
class WebPurchasesScreen extends StatefulWidget {
  final String restaurantId;

  const WebPurchasesScreen({super.key, required this.restaurantId});

  @override
  State<WebPurchasesScreen> createState() => _WebPurchasesScreenState();
}

class _WebPurchasesScreenState extends State<WebPurchasesScreen> {
  static const _inventoryPageIndex = 1;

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
    final canAdjust =
        context.watch<AppConfigProvider>().canAdjustStock(widget.restaurantId);
    final inventory = context.watch<InventoryManagementProvider>();
    final items = [
      for (final item in inventory.inventoryItems)
        if (item.onShoppingList) item,
    ];
    final all = PurchaseGroup.all(items);
    final groups =
        _grouped ? PurchaseGroup.bySupplier(items, inventory.suppliers) : [all];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WebPageHeader(
            title: context.tr('nav_purchases'),
            subtitle: context.tr('web_purchases_subtitle'),
            actions: [
              if (items.isNotEmpty) ...[
                WebSegmentedControl<bool>(
                  segments: [
                    WebSegment(
                        value: true, label: context.tr('web_buy_by_supplier')),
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
          if (items.isEmpty)
            Padding(
              padding: WebColors.pagePadding,
              child: _buildEmpty(inventory),
            )
          else ...[
            _buildSummary(all),
            Expanded(
              child: ListView.separated(
                padding: WebColors.pagePadding,
                itemCount: groups.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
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
                    busy: _busy,
                    onReceiveAll: () =>
                        _run(() => _actions.receiveAll(context, group.items)),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _titleOf(PurchaseGroup group) {
    if (!_grouped) return context.tr('general');
    return group.supplier?.name ?? context.tr('unassigned_supplier');
  }

  Widget _buildSummary(PurchaseGroup all) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Text(
          [
            context.trPlural('assigned_products_count', all.items.length),
            '${context.tr('web_buy_estimated')}: ${webPurchaseTotal(context, all)}',
          ].join(' · '),
          style: webTabular(webSans(
            context,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: WebPalette.muted(context),
          )),
        ),
      );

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
