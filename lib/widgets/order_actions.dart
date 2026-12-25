import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:mi_despensa_app/widgets/operations_actions.dart';
import 'package:mi_despensa_app/widgets/order_receive_dialog.dart';
import 'package:mi_despensa_app/widgets/purchase_actions.dart';

/// "3 kg", o "2 × 12 botella" si se compra por bulto.
String lineQuantity(OrderLine line, double quantity) =>
    '${formatQuantity(quantity)} ${bulkUnit(line.factor, line.unit)}';

String orderSupplier(SupplierOrder order, String lang) =>
    order.supplierName.isEmpty
        ? AppStrings.translate(lang, 'unassigned_supplier')
        : order.supplierName;

/// Situación del pedido, en pocas palabras.
String orderStatusLabel(SupplierOrder order, String lang, DateTime now) =>
    AppStrings.translate(
      lang,
      switch (order.status) {
        OrderStatus.cancelled => 'order_cancelled',
        OrderStatus.received =>
          order.hasMissing ? 'order_short' : 'order_complete',
        OrderStatus.sent when order.isLate(now) => 'order_late',
        OrderStatus.sent when order.daysToArrive(now) == 0 => 'order_today',
        OrderStatus.sent when order.isPartial => 'order_partial',
        OrderStatus.sent => 'orders_tab_open',
      },
    );

/// Lo pedido de una línea y lo que pasó con eso.
String orderLineStatus(OrderLine line, String lang) {
  String part(String key, double quantity) => AppStrings.translate(
      lang, key, {'quantity': lineQuantity(line, quantity)});
  return [
    part('order_line_ordered', line.ordered),
    if (line.received > 0) part('order_line_received', line.received),
    if (line.received > 0 && line.remaining > 0)
      part('order_line_left', line.remaining),
    if (line.missing > 0) part('order_line_missing', line.missing),
  ].join(' · ');
}

/// "+12 %"
String riseText(double change) => '+${(change * 100).round()} %';

enum _SendBy {
  share('order_send_share', Icons.send_rounded),
  copy('order_send_copy', Icons.copy_rounded),
  pdf('order_send_pdf', Icons.picture_as_pdf_outlined),
  none('order_send_none', Icons.check_rounded);

  final String label;
  final IconData icon;

  const _SendBy(this.label, this.icon);
}

typedef _NewOrder = ({DateTime? expectedAt, String? note, _SendBy sendBy});

/// Pedidos a proveedores, en Android y en la web.
class OrderActions extends OperationsActions {
  const OrderActions(super.restaurantId);

  /// Anota el pedido de [group] y se lo manda al proveedor.
  Future<void> place(BuildContext context, PurchaseGroup group) async {
    final lang = context.langCodeRead;
    final supplier =
        group.supplier?.name ?? context.trRead('unassigned_supplier');
    final data = await showDialog<_NewOrder>(
      context: context,
      builder: (_) =>
          _PlaceOrderDialog(supplier: supplier, count: group.receivable.length),
    );
    final user =
        context.mounted ? context.read<AppConfigProvider>().currentUser : null;
    if (data == null || user == null || !context.mounted) return;
    final purchases = PurchaseActions(restaurantId);
    final items = group.receivable;
    final text = purchases.orderText(context, supplier, items,
        expectedAt: data.expectedAt, note: data.note);
    final inventory = context.read<InventoryManagementProvider>();
    final name = staffName(context);
    // El navegador solo deja compartir o copiar enseguida después del toque:
    // no se espera a que se guarde.
    final saving = run(context, () async {
      final (:order, :saved) = inventory.placeOrder(
        restaurantId: restaurantId,
        supplier: group.supplier,
        items: items,
        user: user,
        userName: name,
        expectedAt: data.expectedAt,
        note: data.note,
      );
      await saved;
      return AppStrings.translate(
          lang, 'order_saved_msg', {'number': order.number});
    }, pendingKey: 'order_pending_msg');
    await switch (data.sendBy) {
      _SendBy.share => purchases.shareText(context, text),
      _SendBy.copy => purchases.copyText(context, text),
      _SendBy.pdf => purchases.sharePdf(context, items),
      _SendBy.none => Future<void>.value(),
    };
    await saving;
  }

  /// El pedido como está ahora, o null si cambió desde que se abrió.
  SupplierOrder? _unchanged(BuildContext context, SupplierOrder order) {
    final current = context
        .read<InventoryManagementProvider>()
        .orders
        .where((other) => other.id == order.id)
        .firstOrNull;
    if (current == null || !current.isOpen) return null;
    final before = {for (final line in order.lines) line.itemId: line};
    final same = current.lines.every((line) =>
        before[line.itemId]?.received == line.received &&
        before[line.itemId]?.closed == line.closed);
    return same ? current : null;
  }

  Future<void> receive(BuildContext context, SupplierOrder order) async {
    final receipts = await showDialog<List<LineReceipt>>(
      context: context,
      builder: (_) => OrderReceiveDialog(order: order),
    );
    if (receipts == null || !context.mounted) return;
    await _receive(context, order, receipts);
  }

  Future<void> _receive(BuildContext context, SupplierOrder order,
      List<LineReceipt> receipts) async {
    final user = context.read<AppConfigProvider>().currentUser;
    if (user == null) return;
    // Otra persona pudo recibirlo con el diálogo abierto: se sumaría dos veces.
    if (_unchanged(context, order) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.trRead('order_changed_msg'))));
      return;
    }
    final inventory = context.read<InventoryManagementProvider>();
    final lang = context.langCodeRead;
    final name = staffName(context);
    final settled = {
      for (final receipt in receipts)
        if (receipt.settles) receipt.line.itemId,
    };
    final done =
        order.pendingLines.every((line) => settled.contains(line.itemId));
    await run(context, () async {
      await inventory.receiveOrder(
        order: order,
        restaurantId: restaurantId,
        receipts: receipts,
        user: user,
        userName: name,
      );
      return AppStrings.translate(
          lang,
          done ? 'order_received_msg' : 'order_part_received_msg',
          {'number': order.number});
    }, pendingKey: 'order_pending_msg');
  }

  /// Cancela el pedido. Si ya llegó una parte, da por no entregado el resto.
  Future<void> cancel(BuildContext context, SupplierOrder order) async {
    final backToList = await showDialog<bool>(
      context: context,
      builder: (_) => _CancelOrderDialog(order: order),
    );
    if (backToList == null || !context.mounted) return;
    if (order.isPartial) {
      return _receive(context, order, [
        for (final line in order.pendingLines)
          LineReceipt(line: line, closeRest: true),
      ]);
    }
    final user = context.read<AppConfigProvider>().currentUser;
    if (user == null) return;
    final inventory = context.read<InventoryManagementProvider>();
    final lang = context.langCodeRead;
    final name = staffName(context);
    await run(context, () async {
      await inventory.cancelOrder(
        order: order,
        restaurantId: restaurantId,
        backToList: backToList,
        user: user,
        userName: name,
      );
      return AppStrings.translate(
          lang, 'order_cancelled_msg', {'number': order.number});
    }, pendingKey: 'order_pending_msg');
  }
}

class _PlaceOrderDialog extends StatefulWidget {
  final String supplier;
  final int count;

  const _PlaceOrderDialog({required this.supplier, required this.count});

  @override
  State<_PlaceOrderDialog> createState() => _PlaceOrderDialogState();
}

class _PlaceOrderDialogState extends State<_PlaceOrderDialog> {
  final _note = TextEditingController();
  DateTime? _expectedAt;
  _SendBy _sendBy = _SendBy.share;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expectedAt ?? now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _expectedAt = picked);
  }

  void _submit() {
    final note = _note.text.trim();
    Navigator.pop<_NewOrder>(context, (
      expectedAt: _expectedAt,
      note: note.isEmpty ? null : note,
      sendBy: _sendBy,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final day = _expectedAt;
    return operationDialog(
      context,
      title: context.tr('order_make_title', {'supplier': widget.supplier}),
      fields: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child:
              Text(context.trPlural('assigned_products_count', widget.count)),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: Text(context.tr('order_delivery_label')),
          subtitle: Text(day == null
              ? context.tr('order_delivery_none')
              : DateFormat.yMMMEd(context.langCode).format(day)),
          trailing: day == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  tooltip: context.tr('order_delivery_clear'),
                  onPressed: () => setState(() => _expectedAt = null),
                ),
          onTap: _pickDay,
        ),
        TextField(
          controller: _note,
          maxLength: 300,
          decoration: InputDecoration(
            labelText: context.tr('order_note_label'),
            counterText: '',
          ),
        ),
        DropdownButtonFormField<_SendBy>(
          value: _sendBy,
          isExpanded: true,
          decoration: InputDecoration(labelText: context.tr('order_send_how')),
          items: [
            for (final way in _SendBy.values)
              DropdownMenuItem(
                value: way,
                child: Row(
                  children: [
                    Icon(way.icon, size: 18),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        context.tr(way.label),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: (way) => setState(() => _sendBy = way ?? _sendBy),
        ),
      ],
      confirmLabel: context.tr('order_make_btn'),
      onConfirm: _submit,
    );
  }
}

/// Devuelve si los productos vuelven a la lista, o null si no se cancela.
class _CancelOrderDialog extends StatefulWidget {
  final SupplierOrder order;

  const _CancelOrderDialog({required this.order});

  @override
  State<_CancelOrderDialog> createState() => _CancelOrderDialogState();
}

class _CancelOrderDialogState extends State<_CancelOrderDialog> {
  bool _backToList = true;

  @override
  Widget build(BuildContext context) {
    final partial = widget.order.isPartial;
    return AlertDialog(
      title: Text(
          context.tr('order_cancel_title', {'number': widget.order.number})),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (partial) ...[
              Text(context.tr('order_cancel_rest_msg')),
              const SizedBox(height: 8),
            ],
            Text(context.tr('order_cancel_msg')),
            if (!partial)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(context.tr('order_cancel_to_list')),
                value: _backToList,
                onChanged: (value) =>
                    setState(() => _backToList = value ?? _backToList),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('order_keep')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _backToList),
          child: Text(context.tr('order_cancel_btn')),
        ),
      ],
    );
  }
}
