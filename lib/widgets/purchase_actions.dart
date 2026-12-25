import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';

/// Acciones sobre los pedidos, compartidas por la lista de compras de Android
/// y la pantalla de la consola web.
class PurchaseActions {
  final String restaurantId;

  const PurchaseActions(this.restaurantId);

  void _notify(BuildContext context, String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  void _notifyError(BuildContext context, Object error) =>
      _notify(context, context.trRead('error_with_detail', {'error': error}));

  Future<void> setQuantity(
          BuildContext context, InventoryItem item, double quantity) =>
      _update(context, item,
          item.copyWith(quantityToBuy: quantity < 0 ? 0 : quantity));

  Future<void> remove(BuildContext context, InventoryItem item) =>
      _update(context, item, item.copyWith(onShoppingList: false));

  Future<void> _update(
      BuildContext context, InventoryItem item, InventoryItem updated) async {
    final user = context.read<AppConfigProvider>().currentUser;
    try {
      await context.read<InventoryManagementProvider>().updateInventoryItem(
            updated,
            restaurantId,
            original: item,
            userEmail: user?.email,
            userId: user?.uid,
            logActivity: false,
          );
    } catch (e) {
      if (context.mounted) _notifyError(context, e);
    }
  }

  /// Texto del pedido para mandar al proveedor. Omite lo que quedó en cero.
  String orderText(
    BuildContext context,
    String supplier,
    List<InventoryItem> items, {
    DateTime? expectedAt,
    String? note,
  }) {
    final lang = context.langCodeRead;
    final restaurant =
        context.read<AppConfigProvider>().selectedRestaurant?.name ??
            AppStrings.translate(lang, 'app_name');
    return [
      AppStrings.translate(
          lang, 'purchase_order_share_header', {'restaurant': restaurant}),
      AppStrings.translate(lang, 'supplier_line', {'name': supplier}),
      AppStrings.translate(lang, 'date_line',
          {'date': DateFormat.yMd(lang).format(DateTime.now())}),
      '---',
      for (final item in items)
        if ((item.quantityToBuy ?? 0) > 0)
          '• ${item.productName}: '
              '${InventoryItemActions.formatQuantity(item.quantityToBuy!)} '
              '${purchaseUnit(item)}',
      if (expectedAt != null || note != null) '---',
      if (expectedAt != null)
        AppStrings.translate(lang, 'order_delivery_line',
            {'date': DateFormat.yMMMEd(lang).format(expectedAt)}),
      if (note != null)
        AppStrings.translate(lang, 'order_note_line', {'note': note}),
    ].join('\n');
  }

  Future<void> shareOrder(
          BuildContext context, String supplier, List<InventoryItem> items) =>
      shareText(context, orderText(context, supplier, items));

  Future<void> shareText(BuildContext context, String text) async {
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (e) {
      if (context.mounted) _notifyError(context, e);
    }
  }

  Future<void> copyOrder(
          BuildContext context, String supplier, List<InventoryItem> items) =>
      copyText(context, orderText(context, supplier, items));

  Future<void> copyText(BuildContext context, String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) {
        _notify(context, context.trRead('web_buy_copied'));
      }
    } catch (e) {
      if (context.mounted) _notifyError(context, e);
    }
  }

  Future<void> sharePdf(BuildContext context, List<InventoryItem> items) async {
    final lang = context.langCodeRead;
    final restaurant =
        context.read<AppConfigProvider>().selectedRestaurant?.name ??
            AppStrings.translate(lang, 'app_name');
    try {
      final bytes = await PdfService.generatePurchaseOrderPdf(
        items,
        AppStrings.translate(lang, 'purchase_order_pdf_title'),
        restaurant,
        lang: lang,
      );
      await Printing.sharePdf(bytes: bytes, filename: 'orden_compra.pdf');
    } catch (e) {
      if (context.mounted) {
        _notify(context, context.trRead('pdf_error', {'error': e}));
      }
    }
  }

  /// Versión vigente de [item], o null si ya no está pedido: otra persona pudo
  /// recibirlo con el diálogo abierto y se sumaría dos veces.
  InventoryItem? _stillOrdered(
      InventoryManagementProvider inventory, InventoryItem item) {
    for (final current in inventory.inventoryItems) {
      if (current.id == item.id) return current.onShoppingList ? current : null;
    }
    return null;
  }

  /// Recepción de un producto: cantidad, precio y vencimiento reales.
  Future<void> receive(BuildContext context, InventoryItem item) async {
    final receipt = await showDialog<_Receipt>(
      context: context,
      builder: (_) => _ReceiveDialog(item: item),
    );
    if (receipt == null || receipt.quantity <= 0 || !context.mounted) return;
    final inventory = context.read<InventoryManagementProvider>();
    final current = _stillOrdered(inventory, item);
    if (current == null) {
      _notify(context, context.trRead('web_buy_already_received'));
      return;
    }
    final user = context.read<AppConfigProvider>().currentUser;
    try {
      await inventory.receivePurchaseItem(
        item: current,
        restaurantId: restaurantId,
        receivedOrderQty: receipt.quantity,
        unitPurchasePrice: receipt.price,
        newExpiryDate: receipt.expiry,
        clearFromShoppingList: receipt.complete,
        userEmail: user?.email ?? context.trRead('unknown'),
        userId: user?.uid,
      );
      if (!context.mounted) return;
      _notify(context,
          context.trRead('stock_in_recorded', {'name': item.productName}));
    } catch (e) {
      if (context.mounted) _notifyError(context, e);
    }
  }

  /// Ingresa al stock todo lo pedido en [items], previa confirmación.
  /// Devuelve true si se registró completo.
  Future<bool> receiveAll(
      BuildContext context, List<InventoryItem> items) async {
    final receivable = PurchaseGroup(null, items).receivable;
    if (receivable.isEmpty) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('confirm_full_purchase_title')),
        content: Text(
            ctx.tr('confirm_full_purchase_msg', {'count': receivable.length})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return false;

    final inventory = context.read<InventoryManagementProvider>();
    final user = context.read<AppConfigProvider>().currentUser;
    final email = user?.email ?? context.trRead('unknown');
    try {
      var received = 0;
      for (final ordered in receivable) {
        final item = _stillOrdered(inventory, ordered);
        if (item == null) continue;
        received++;
        await inventory.receivePurchaseItem(
          item: item,
          restaurantId: restaurantId,
          receivedOrderQty: item.quantityToBuy ?? 0,
          clearFromShoppingList: true,
          userEmail: email,
          userId: user?.uid,
        );
      }
      if (context.mounted) {
        _notify(
            context,
            context.trRead(received == 0
                ? 'web_buy_already_received'
                : 'purchase_registered_ok'));
      }
      return true;
    } catch (e) {
      if (context.mounted) _notifyError(context, e);
      return false;
    }
  }
}

typedef _Receipt = ({
  double quantity,
  double? price,
  DateTime? expiry,
  bool complete,
});

class _ReceiveDialog extends StatefulWidget {
  final InventoryItem item;

  const _ReceiveDialog({required this.item});

  @override
  State<_ReceiveDialog> createState() => _ReceiveDialogState();
}

class _ReceiveDialogState extends State<_ReceiveDialog> {
  late final TextEditingController _quantityController;
  late final TextEditingController _priceController;
  DateTime? _expiry;
  bool _complete = true;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    final ordered = item.quantityToBuy ?? 0;
    _quantityController =
        TextEditingController(text: _plain(ordered > 0 ? ordered : 1));
    // El último precio está guardado por unidad de inventario y acá se carga
    // por unidad de compra.
    final price = item.lastPurchasePrice;
    _priceController = TextEditingController(
        text: price == null ? '' : _plain(price * purchaseFactor(item)));
  }

  static String _plain(double value) =>
      value.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');

  @override
  void dispose() {
    _quantityController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 30)),
      firstDate: now,
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) setState(() => _expiry = picked);
  }

  void _submit() => Navigator.pop<_Receipt>(context, (
        quantity:
            FormValidators.parseLocalizedDouble(_quantityController.text) ?? 0,
        price: FormValidators.parseLocalizedDouble(_priceController.text),
        expiry: _expiry,
        complete: _complete,
      ));

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final expiry = _expiry;
    final keptExpiry = expiryAfterReceipt(item, expiry)?.toDate();
    return AlertDialog(
      title: Text(context.tr('receive_item_title', {'name': item.productName})),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (purchaseFactor(item) > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  context.tr('conversion_hint', {
                    'factor': InventoryItemActions.formatQuantity(
                        purchaseFactor(item)),
                    'unit': item.inventoryUnit,
                  }),
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            TextField(
              controller: _quantityController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: context
                    .tr('received_qty_label', {'unit': purchaseUnit(item)}),
              ),
            ),
            if (context.watch<AppConfigProvider>().canSeeCosts) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _priceController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: context.tr('unit_purchase_price_optional'),
                  suffixText:
                      purchaseFactor(item) == 1 ? null : purchaseUnit(item),
                ),
              ),
            ],
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('new_expiry_optional'),
                  style: const TextStyle(fontSize: 13.5)),
              subtitle: Text(expiry == null
                  ? context.tr('keep_current')
                  : DateFormat.yMd(context.langCode).format(expiry)),
              trailing: const Icon(Icons.calendar_today, size: 19),
              onTap: _pickExpiry,
            ),
            if (expiry != null && keptExpiry != null && keptExpiry != expiry)
              Text(
                context.tr('receive_expiry_kept', {
                  'date': DateFormat.yMd(context.langCode).format(keptExpiry),
                }),
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('remove_from_list_full'),
                  style: const TextStyle(fontSize: 13)),
              value: _complete,
              onChanged: (value) => setState(() => _complete = value ?? true),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('cancel')),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(context.tr('stock_in_btn')),
        ),
      ],
    );
  }
}
