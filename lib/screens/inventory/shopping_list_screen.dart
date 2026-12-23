import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class ShoppingListScreen extends StatefulWidget {
  const ShoppingListScreen({super.key});

  @override
  State<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends State<ShoppingListScreen> {
  bool _isProcessing = false;
  bool _groupBySupplier = true;

  void _updateQuantityToBuy(InventoryItem item, double newQuantity) {
    if (newQuantity >= 0) {
      final inventoryProvider =
          Provider.of<InventoryManagementProvider>(context, listen: false);
      final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
      final restaurantId = appConfig.selectedRestaurant?.id;

      if (restaurantId != null && appConfig.canAdjustStock(restaurantId)) {
        final updatedItem = item.copyWith(quantityToBuy: newQuantity);
        inventoryProvider.updateInventoryItem(
          updatedItem,
          restaurantId,
          userEmail: appConfig.currentUser?.email,
          userId: appConfig.currentUser?.uid,
          logActivity: false,
        );
      }
    }
  }

  Future<void> _shareAsTextOrder(
    String groupTitle,
    List<InventoryItem> items,
  ) async {
    final lang = context.langCodeRead;
    final restaurantName =
        Provider.of<AppConfigProvider>(context, listen: false)
                .selectedRestaurant
                ?.name ??
            AppStrings.translate(lang, 'app_name');
    final buffer = StringBuffer()
      ..writeln(AppStrings.translate(
          lang, 'purchase_order_share_header', {'restaurant': restaurantName}))
      ..writeln(
          AppStrings.translate(lang, 'supplier_line', {'name': groupTitle}))
      ..writeln(AppStrings.translate(lang, 'date_line',
          {'date': DateFormat.yMd(lang).format(DateTime.now())}))
      ..writeln('---');
    for (final item in items) {
      final qty = item.quantityToBuy ?? 0;
      buffer.writeln('• ${item.productName}: $qty ${item.inventoryUnit}');
    }
    await SharePlus.instance.share(ShareParams(text: buffer.toString()));
  }

  Future<void> _receiveSingleItem(InventoryItem item) async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final resId = appConfig.selectedRestaurant?.id;
    if (resId == null || !appConfig.canAdjustStock(resId)) return;

    final qtyCtrl = TextEditingController(
      text:
          ((item.quantityToBuy ?? 0) > 0 ? item.quantityToBuy! : 1).toString(),
    );
    final priceCtrl = TextEditingController(
      text: item.lastPurchasePrice?.toString() ?? '',
    );
    DateTime? newExpiry;
    bool clearList = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(ctx.tr('receive_item_title', {'name': item.productName})),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (item.conversionFactorToProductUnit != null &&
                    item.conversionFactorToProductUnit! > 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      ctx.tr('conversion_hint', {
                        'factor': item.conversionFactorToProductUnit,
                        'unit': item.inventoryUnit,
                      }),
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                TextField(
                  controller: qtyCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: ctx
                        .tr('received_qty_label', {'unit': item.inventoryUnit}),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: priceCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: ctx.tr('unit_purchase_price_optional'),
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(ctx.tr('new_expiry_optional'),
                      style: const TextStyle(fontSize: 13.5)),
                  subtitle: Text(newExpiry == null
                      ? ctx.tr('keep_current')
                      : DateFormat.yMd(ctx.langCode).format(newExpiry!)),
                  trailing: const Icon(Icons.calendar_today, size: 19),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime.now().add(const Duration(days: 30)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setLocal(() => newExpiry = d);
                  },
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(ctx.tr('remove_from_list_full'),
                      style: const TextStyle(fontSize: 13)),
                  value: clearList,
                  onChanged: (v) => setLocal(() => clearList = v ?? true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(ctx.tr('cancel'))),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(ctx.tr('stock_in_btn'))),
          ],
        ),
      ),
    );

    if (ok == true && mounted) {
      final qty = FormValidators.parseLocalizedDouble(qtyCtrl.text) ?? 0;
      final price = FormValidators.parseLocalizedDouble(priceCtrl.text);
      if (qty > 0) {
        final inv =
            Provider.of<InventoryManagementProvider>(context, listen: false);
        final user = appConfig.currentUser;
        await inv.receivePurchaseItem(
          item: item,
          restaurantId: resId,
          receivedOrderQty: qty,
          unitPurchasePrice: price,
          newExpiryDate: newExpiry,
          clearFromShoppingList: clearList,
          userEmail: user?.email ?? context.trRead('unknown'),
          userId: user?.uid,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(context
                  .trRead('stock_in_recorded', {'name': item.productName})),
            ),
          );
        }
      }
    }
    qtyCtrl.dispose();
    priceCtrl.dispose();
  }

  Future<void> _executePurchase(List<InventoryItem> items) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('confirm_full_purchase_title')),
        content: Text(
          ctx.tr('confirm_full_purchase_msg', {'count': items.length}),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('cancel'))),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tr('confirm'))),
        ],
      ),
    );

    if (confirm != true) return;
    if (!mounted) return;

    setState(() => _isProcessing = true);
    try {
      final inventoryProvider =
          Provider.of<InventoryManagementProvider>(context, listen: false);
      final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
      final restaurantId = appConfig.selectedRestaurant?.id;
      final user = appConfig.currentUser;
      final userEmail = user?.email ?? context.trRead('unknown');

      if (restaurantId == null || !appConfig.canAdjustStock(restaurantId)) {
        return;
      }

      for (var item in items) {
        final buyQty = item.quantityToBuy ?? 0;
        if (buyQty > 0) {
          await inventoryProvider.receivePurchaseItem(
            item: item,
            restaurantId: restaurantId,
            receivedOrderQty: buyQty,
            clearFromShoppingList: true,
            userEmail: userEmail,
            userId: user?.uid,
          );
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.trRead('purchase_registered_ok'))),
        );
        if (Navigator.of(context).canPop()) {
          Navigator.pop(context);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context.trRead('error_with_detail', {'error': e}))),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _generatePdf(List<InventoryItem> items) async {
    setState(() => _isProcessing = true);
    try {
      final lang = context.langCodeRead;
      final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
      final restaurantName = appConfig.selectedRestaurant?.name ??
          AppStrings.translate(lang, 'app_name');
      final pdfBytes = await PdfService.generatePurchaseOrderPdf(
        items,
        AppStrings.translate(lang, 'purchase_order_pdf_title'),
        restaurantName,
        lang: lang,
      );
      await Printing.sharePdf(bytes: pdfBytes, filename: 'orden_compra.pdf');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.trRead('pdf_error', {'error': e}))),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<InventoryManagementProvider>(
      builder: (context, inventoryProvider, child) {
        final shoppingListItems = inventoryProvider.inventoryItems
            .where((item) => item.onShoppingList)
            .toList();
        final supplierNames = {
          for (final s in inventoryProvider.suppliers) s.id: s.name
        };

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
                child: _groupBySupplier && supplierNames.isNotEmpty
                    ? _buildGroupedList(shoppingListItems, supplierNames)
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

        return Scaffold(
          appBar: AppBar(
            title: Text(context.tr('shopping_list')),
            actions: [
              if (hasActions) ...[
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
          body: bodyContent,
        );
      },
    );
  }

  Widget _buildGroupedList(
    List<InventoryItem> items,
    Map<String, String> supplierNames,
  ) {
    final embedded = WebShellScope.isEmbedded(context);
    final grouped = <String, List<InventoryItem>>{};
    final fallback = context.tr('unassigned_supplier');
    for (final item in items) {
      final key = supplierNames[item.supplierId] ?? fallback;
      grouped.putIfAbsent(key, () => []).add(item);
    }

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      children: grouped.entries.map((entry) {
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
                      '${entry.key} (${entry.value.length})',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.send_rounded, size: 15),
                    label: Text(context.tr('send')),
                    onPressed: () => _shareAsTextOrder(entry.key, entry.value),
                  ),
                ],
              ),
            ),
            if (embedded)
              ...[
                for (int i = 0; i < entry.value.length; i += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _buildShoppingItem(entry.value[i])),
                        const SizedBox(width: 6),
                        if (i + 1 < entry.value.length)
                          Expanded(child: _buildShoppingItem(entry.value[i + 1]))
                        else
                          const Expanded(child: SizedBox()),
                      ],
                    ),
                  ),
              ]
            else
              ...entry.value.map(_buildShoppingItem),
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
                      Row(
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
                          if (isLow) ...[
                            const SizedBox(width: 8),
                            StatusPill(
                              label: context.tr('low_pill'),
                              color: AppColors.amber,
                            ),
                          ],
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
                    onPressed: () => _receiveSingleItem(item),
                  ),
                if (canAdjust)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 19),
                    tooltip: context.tr('remove_from_list_tooltip'),
                    color: muted,
                    onPressed: () => _toggleShoppingList(item, false),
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

  void _toggleShoppingList(InventoryItem item, bool value) {
    final inventoryProvider =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final restaurantId = appConfig.selectedRestaurant?.id;
    if (restaurantId != null && appConfig.canAdjustStock(restaurantId)) {
      final updatedItem = item.copyWith(onShoppingList: value);
      inventoryProvider.updateInventoryItem(
        updatedItem,
        restaurantId,
        userEmail: appConfig.currentUser?.email,
        userId: appConfig.currentUser?.uid,
        logActivity: false,
      );
    }
  }
}
