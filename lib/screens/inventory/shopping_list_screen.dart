import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/inventory/purchase_orders_tab.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:mi_despensa_app/widgets/order_actions.dart';
import 'package:mi_despensa_app/widgets/purchase_actions.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class ShoppingListScreen extends StatefulWidget {
  const ShoppingListScreen({super.key});

  @override
  State<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends State<ShoppingListScreen>
    with SingleTickerProviderStateMixin {
  // Los botones de arriba son solo de la primera pestaña.
  late final _tabs = TabController(length: 3, vsync: this)
    ..addListener(() => setState(() {}));

  bool _isProcessing = false;
  bool _groupBySupplier = true;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _placeOrder(PurchaseGroup group) async {
    final id = context.read<AppConfigProvider>().selectedRestaurant?.id;
    if (_isProcessing || id == null) return;
    await OrderActions(id).place(context, group);
  }

  PurchaseActions? get _actions {
    final config = Provider.of<AppConfigProvider>(context, listen: false);
    final id = config.selectedRestaurant?.id;
    return id != null && config.canAdjustStock(id) ? PurchaseActions(id) : null;
  }

  void _updateQuantityToBuy(InventoryItem item, double newQuantity) =>
      _actions?.setQuantity(context, item, newQuantity);

  // Enviar el pedido no modifica nada: también lo puede hacer un observador.
  void _shareAsTextOrder(String groupTitle, List<InventoryItem> items) =>
      const PurchaseActions('').shareOrder(context, groupTitle, items);

  Future<void> _executePurchase(List<InventoryItem> items) async {
    setState(() => _isProcessing = true);
    final registered = await _actions?.receiveAll(context, items) ?? false;
    if (!mounted) return;
    setState(() => _isProcessing = false);
    if (registered && Navigator.of(context).canPop()) Navigator.pop(context);
  }

  Future<void> _generatePdf(List<InventoryItem> items) async {
    setState(() => _isProcessing = true);
    await const PurchaseActions('').sharePdf(context, items);
    if (mounted) setState(() => _isProcessing = false);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<InventoryManagementProvider>(
      builder: (context, inventoryProvider, child) {
        final shoppingListItems = inventoryProvider.inventoryItems
            .where((item) => item.onShoppingList)
            .toList();
        final embedded = WebShellScope.isEmbedded(context);

        final hasActions = shoppingListItems.isNotEmpty;
        void toggleGroup() =>
            setState(() => _groupBySupplier = !_groupBySupplier);
        VoidCallback? shareAction = _isProcessing
            ? null
            : () =>
                _shareAsTextOrder(context.trRead('general'), shoppingListItems);
        VoidCallback? pdfAction =
            _isProcessing ? null : () => _generatePdf(shoppingListItems);
        final groupIcon = _groupBySupplier
            ? Icons.view_list_rounded
            : Icons.local_shipping_outlined;
        final groupTooltip = _groupBySupplier
            ? context.tr('view_simple_list')
            : context.tr('group_by_supplier');

        Widget bodyContent;
        if (_isProcessing) {
          bodyContent = const Center(child: CircularProgressIndicator());
        } else if (shoppingListItems.isEmpty) {
          bodyContent = embedded
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: WebEmptyPanel(
                        icon: Icons.shopping_basket_outlined,
                        title: context.tr('shopping_empty_title'),
                        message: context.tr('shopping_empty_msg'),
                        minHeight: 220,
                      ),
                    ),
                  ),
                )
              : EmptyState(
                  icon: Icons.shopping_basket_outlined,
                  title: context.tr('shopping_empty_title'),
                  message: context.tr('shopping_empty_msg'),
                );
        } else {
          bodyContent = Column(
            children: [
              Expanded(
                child: _groupBySupplier
                    ? _buildGroupedList(
                        shoppingListItems, inventoryProvider.suppliers)
                    : (embedded
                        ? ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            itemCount: (shoppingListItems.length / 2).ceil(),
                            itemBuilder: (context, rowIndex) {
                              final i = rowIndex * 2;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: _buildShoppingItem(
                                          shoppingListItems[i]),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: i + 1 < shoppingListItems.length
                                          ? _buildShoppingItem(
                                              shoppingListItems[i + 1])
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ),
                              );
                            },
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.only(top: 10),
                            itemCount: shoppingListItems.length,
                            itemBuilder: (context, index) =>
                                _buildShoppingItem(shoppingListItems[index]),
                          )),
              ),
              _buildBottomBar(shoppingListItems),
            ],
          );
        }

        if (embedded) {
          return Scaffold(
            backgroundColor: Colors.transparent,
            body: Column(
              children: [
                WebPageHeader(
                  title: context.tr('shopping_list'),
                  subtitle: context.tr('web_purchases_subtitle'),
                  actions: [
                    if (hasActions) ...[
                      WebIconButton(
                        icon: groupIcon,
                        tooltip: groupTooltip,
                        active: _groupBySupplier,
                        onPressed: toggleGroup,
                      ),
                      WebIconButton(
                        icon: Icons.share_outlined,
                        tooltip: context.tr('send_whatsapp_text'),
                        onPressed: shareAction,
                      ),
                      WebIconButton(
                        icon: Icons.picture_as_pdf_outlined,
                        tooltip: context.tr('generate_po_pdf'),
                        onPressed: pdfAction,
                      ),
                    ],
                  ],
                ),
                Expanded(child: bodyContent),
              ],
            ),
          );
        }

        final onTheWay =
            inventoryProvider.orders.where((order) => order.isOpen).length;
        String tab(String key, int count) =>
            count == 0 ? context.tr(key) : '${context.tr(key)} ($count)';

        return Scaffold(
          appBar: AppBar(
            title: Text(context.tr('nav_purchases')),
            bottom: TabBar(
              controller: _tabs,
              tabs: [
                Tab(text: tab('orders_tab_list', shoppingListItems.length)),
                Tab(text: tab('orders_tab_open', onTheWay)),
                Tab(text: context.tr('orders_tab_done')),
              ],
            ),
            actions: [
              if (hasActions && _tabs.index == 0) ...[
                IconButton(
                  icon: Icon(groupIcon),
                  tooltip: groupTooltip,
                  onPressed: toggleGroup,
                ),
                IconButton(
                  icon: const Icon(Icons.share_outlined),
                  tooltip: context.tr('send_whatsapp_text'),
                  onPressed: shareAction,
                ),
                IconButton(
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  tooltip: context.tr('generate_po_pdf'),
                  onPressed: pdfAction,
                ),
              ],
            ],
          ),
          body: TabBarView(
            controller: _tabs,
            children: [
              bodyContent,
              const PurchaseOrdersTab(open: true),
              const PurchaseOrdersTab(open: false),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGroupedList(
    List<InventoryItem> items,
    List<Supplier> suppliers,
  ) {
    final embedded = WebShellScope.isEmbedded(context);
    final fallback = context.tr('unassigned_supplier');
    final config = context.watch<AppConfigProvider>();
    final canOrder =
        config.canManageRestaurant(config.selectedRestaurant?.id ?? '');

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      children: PurchaseGroup.bySupplier(items, suppliers).map((group) {
        final name = group.supplier?.name ?? fallback;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 12, 4),
              child: Row(
                children: [
                  const Icon(Icons.local_shipping_outlined, size: 17),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$name (${group.items.length})',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.send_rounded, size: 15),
                    label:
                        Text(context.tr(canOrder ? 'order_make_btn' : 'send')),
                    onPressed: group.receivable.isEmpty
                        ? null
                        : canOrder
                            ? () => _placeOrder(group)
                            : () => _shareAsTextOrder(name, group.items),
                  ),
                ],
              ),
            ),
            if (embedded) ...[
              for (int i = 0; i < group.items.length; i += 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildShoppingItem(group.items[i])),
                      const SizedBox(width: 6),
                      if (i + 1 < group.items.length)
                        Expanded(child: _buildShoppingItem(group.items[i + 1]))
                      else
                        const Expanded(child: SizedBox()),
                    ],
                  ),
                ),
            ] else
              ...group.items.map(_buildShoppingItem),
          ],
        );
      }).toList(),
    );
  }

  Widget _buildShoppingItem(InventoryItem item) {
    final embedded = WebShellScope.isEmbedded(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final canAdjust =
        appConfig.canAdjustStock(appConfig.selectedRestaurant?.id ?? '');
    final qtyToBuy = item.quantityToBuy ?? 0;
    final isLow = item.quantity < item.minimumStockLevel;

    return Card(
      margin: embedded
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Padding(
        padding: embedded
            ? const EdgeInsets.fromLTRB(8, 6, 6, 6)
            : const EdgeInsets.fromLTRB(14, 13, 10, 10),
        child: Column(
          children: [
            Row(
              children: [
                TintedIcon(
                  icon: Icons.shopping_basket_outlined,
                  size: embedded ? 28 : 44,
                  color: isLow ? AppColors.amber : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            context.tr('stock_prefix', {
                              'qty': item.quantity,
                              'unit': item.inventoryUnit,
                            }),
                            style: TextStyle(
                              fontSize: 12,
                              color: isLow ? AppColors.amber : muted,
                              fontWeight:
                                  isLow ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                          if (isLow)
                            StatusPill(
                              label: context.tr('low_pill'),
                              color: AppColors.amber,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (canAdjust)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.inventory_outlined, size: 16),
                    label: Text(
                      context.tr('receive'),
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: () => _actions?.receive(context, item),
                  ),
                if (canAdjust)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 19),
                    tooltip: context.tr('remove_from_list_tooltip'),
                    color: muted,
                    onPressed: () => _actions?.remove(context, item),
                  ),
              ],
            ),
            Divider(
              height: 18,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.07),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('quantity_to_buy_label'),
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceAlt
                        : const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color:
                          isDark ? AppColors.darkBorder : AppColors.lightBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _capsuleButton(
                        icon: Icons.remove_rounded,
                        onTap: () => _updateQuantityToBuy(
                            item, (qtyToBuy - 1).clamp(0, 9999)),
                      ),
                      SizedBox(
                        width: 54,
                        child: TextFormField(
                          key: ValueKey('qty_${item.id}_$qtyToBuy'),
                          initialValue: qtyToBuy.toString(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color:
                                isDark ? AppColors.mintSoft : AppColors.forest,
                          ),
                          decoration: const InputDecoration(
                            isDense: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 10),
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          onFieldSubmitted: (v) => _updateQuantityToBuy(item,
                              FormValidators.parseLocalizedDouble(v) ?? 0),
                        ),
                      ),
                      _capsuleButton(
                        icon: Icons.add_rounded,
                        onTap: () => _updateQuantityToBuy(item, qtyToBuy + 1),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _capsuleButton({required IconData icon, required VoidCallback onTap}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Icon(
          icon,
          size: 16,
          color: isDark ? Colors.white : Colors.black87,
        ),
      ),
    );
  }

  Widget _buildBottomBar(List<InventoryItem> items) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final appConfig = Provider.of<AppConfigProvider>(context);
    final canAdjust =
        appConfig.canAdjustStock(appConfig.selectedRestaurant?.id ?? '');

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.07),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  context.trPlural('assigned_products_count', items.length),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  canAdjust
                      ? context.tr('will_add_to_stock')
                      : context.tr('read_only_mode'),
                  style: TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              icon: Icon(
                  canAdjust
                      ? Icons.check_circle_outline_rounded
                      : Icons.lock_outline_rounded,
                  size: 20),
              label: Text(canAdjust
                  ? context.tr('register_full_purchase_btn')
                  : context.tr('read_only_short')),
              onPressed: (_isProcessing || !canAdjust)
                  ? null
                  : () => _executePurchase(items),
            ),
          ],
        ),
      ),
    );
  }
}
