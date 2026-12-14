import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';
import 'package:printing/printing.dart';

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
    final restaurantName =
        Provider.of<AppConfigProvider>(context, listen: false)
                .selectedRestaurant
                ?.name ??
            'Mi Despensa';
    final buffer = StringBuffer()
      ..writeln('Pedido de compra · $restaurantName')
      ..writeln('Proveedor: $groupTitle')
      ..writeln('Fecha: ${DateFormat('dd/MM/yyyy').format(DateTime.now())}')
      ..writeln('---');
    for (final item in items) {
      final qty = item.quantityToBuy ?? 0;
      buffer.writeln('• ${item.productName}: $qty ${item.inventoryUnit}');
    }
    await SharePlus.instance.share(ShareParams(text: buffer.toString()));
  }

  /// Recepción individual con entrega parcial, precio de compra y vencimiento.
  Future<void> _receiveSingleItem(InventoryItem item) async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final resId = appConfig.selectedRestaurant?.id;
    if (resId == null || !appConfig.canAdjustStock(resId)) return;

    final qtyCtrl = TextEditingController(
      text: ((item.quantityToBuy ?? 0) > 0 ? item.quantityToBuy! : 1)
          .toString(),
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
          title: Text('Recibir · ${item.productName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (item.conversionFactorToProductUnit != null &&
                    item.conversionFactorToProductUnit! > 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Conversión: 1 bulto = ${item.conversionFactorToProductUnit} ${item.inventoryUnit}',
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                TextField(
                  controller: qtyCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Cantidad recibida (${item.inventoryUnit})',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: priceCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Precio unitario de compra (opcional)',
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Nuevo vencimiento (opcional)',
                      style: TextStyle(fontSize: 13.5)),
                  subtitle: Text(newExpiry == null
                      ? 'Mantener actual'
                      : DateFormat('dd/MM/yyyy').format(newExpiry!)),
                  trailing: const Icon(Icons.calendar_today, size: 19),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate:
                          DateTime.now().add(const Duration(days: 30)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setLocal(() => newExpiry = d);
                  },
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Quitar de la lista (entrega completa)',
                      style: TextStyle(fontSize: 13)),
                  value: clearList,
                  onChanged: (v) => setLocal(() => clearList = v ?? true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Ingresar stock')),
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
          userEmail: user?.email ?? 'Desconocido',
          userId: user?.uid,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Ingreso registrado para ${item.productName}.')),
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
        title: const Text('¿Registrar toda la compra?'),
        content: Text(
            'Se sumarán las cantidades al stock de ${items.length} productos (aplicando factores de conversión si existen) y se limpiará la lista.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirmar')),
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
      final userEmail = user?.email ?? 'Desconocido';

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
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('¡Compra registrada y stock actualizado!')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _generatePdf(List<InventoryItem> items) async {
    setState(() => _isProcessing = true);
    try {
      final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
      final restaurantName =
          appConfig.selectedRestaurant?.name ?? 'Mi Despensa';
      final pdfFile = await PdfService.generatePurchaseOrderPdf(
          items, 'Orden de Compra', restaurantName);
      await Printing.sharePdf(
          bytes: await pdfFile.readAsBytes(), filename: 'orden_compra.pdf');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error al generar PDF: $e')));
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

        return Scaffold(
          appBar: AppBar(
            title: const Text('Lista de compras'),
            actions: [
              if (shoppingListItems.isNotEmpty) ...[
                IconButton(
                  icon: Icon(_groupBySupplier
                      ? Icons.view_list_rounded
                      : Icons.local_shipping_outlined),
                  tooltip: _groupBySupplier
                      ? 'Ver lista simple'
                      : 'Agrupar por proveedor',
                  onPressed: () =>
                      setState(() => _groupBySupplier = !_groupBySupplier),
                ),
                IconButton(
                  icon: const Icon(Icons.share_outlined),
                  tooltip: 'Enviar pedido por WhatsApp / texto',
                  onPressed: _isProcessing
                      ? null
                      : () => _shareAsTextOrder('General', shoppingListItems),
                ),
                IconButton(
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  tooltip: 'Generar orden de compra PDF',
                  onPressed: _isProcessing
                      ? null
                      : () => _generatePdf(shoppingListItems),
                ),
              ],
            ],
          ),
          body: _isProcessing
              ? const Center(child: CircularProgressIndicator())
              : shoppingListItems.isEmpty
                  ? const EmptyState(
                      icon: Icons.shopping_basket_outlined,
                      title: 'Tu lista de compras está vacía',
                      message:
                          'Marca productos con el botón "Pedir" en el inventario para verlos aquí.',
                    )
                  : Column(
                      children: [
                        Expanded(
                          child: _groupBySupplier && supplierNames.isNotEmpty
                              ? _buildGroupedList(
                                  shoppingListItems, supplierNames)
                              : ListView.builder(
                                  padding: const EdgeInsets.only(top: 10),
                                  itemCount: shoppingListItems.length,
                                  itemBuilder: (context, index) =>
                                      _buildShoppingItem(
                                          shoppingListItems[index]),
                                ),
                        ),
                        _buildBottomBar(shoppingListItems),
                      ],
                    ),
        );
      },
    );
  }

  Widget _buildGroupedList(
    List<InventoryItem> items,
    Map<String, String> supplierNames,
  ) {
    final grouped = <String, List<InventoryItem>>{};
    for (final item in items) {
      final key = supplierNames[item.supplierId] ?? 'Sin proveedor asignado';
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
                    label: const Text('Enviar'),
                    onPressed: () =>
                        _shareAsTextOrder(entry.key, entry.value),
                  ),
                ],
              ),
            ),
            ...entry.value.map(_buildShoppingItem),
          ],
        );
      }).toList(),
    );
  }

  Widget _buildShoppingItem(InventoryItem item) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final canAdjust =
        appConfig.canAdjustStock(appConfig.selectedRestaurant?.id ?? '');
    final qtyToBuy = item.quantityToBuy ?? 0;
    final isLow = item.quantity < item.minimumStockLevel;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 10, 10),
        child: Column(
          children: [
            Row(
              children: [
                TintedIcon(
                  icon: Icons.shopping_basket_outlined,
                  size: 44,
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
                            'Stock: ${item.quantity} ${item.inventoryUnit}',
                            style: TextStyle(
                              fontSize: 12,
                              color: isLow ? AppColors.amber : muted,
                              fontWeight:
                                  isLow ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                          if (isLow) ...[
                            const SizedBox(width: 8),
                            const StatusPill(
                              label: 'Bajo',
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
                    tooltip: 'Quitar de la lista',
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
                    'Cantidad a comprar',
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
                          onFieldSubmitted: (v) => _updateQuantityToBuy(
                              item,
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
                  '${items.length} ${items.length == 1 ? 'producto' : 'productos'}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  canAdjust
                      ? 'Se sumará al stock actual'
                      : 'Modo solo lectura',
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
              label:
                  Text(canAdjust ? 'Registrar compra completa' : 'Solo lectura'),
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
