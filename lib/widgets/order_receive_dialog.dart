import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/order_actions.dart';

/// Lo que llegó de un pedido. Viene completado como si hubiera llegado todo:
/// se corrige solo lo distinto.
class OrderReceiveDialog extends StatefulWidget {
  final SupplierOrder order;

  const OrderReceiveDialog({super.key, required this.order});

  @override
  State<OrderReceiveDialog> createState() => _OrderReceiveDialogState();
}

class _LineEntry {
  final OrderLine line;
  final TextEditingController quantity;
  final TextEditingController price;
  final DateTime? expiry;
  final bool closeRest;

  _LineEntry._(
      this.line, this.quantity, this.price, this.expiry, this.closeRest);

  factory _LineEntry(OrderLine line) {
    final price = line.price ?? line.expectedPrice;
    return _LineEntry._(
      line,
      TextEditingController(text: _plain(line.remaining)),
      TextEditingController(text: price == null ? '' : _plain(price)),
      null,
      false,
    );
  }

  _LineEntry withExpiry(DateTime? day) =>
      _LineEntry._(line, quantity, price, day, closeRest);

  _LineEntry withCloseRest(bool close) =>
      _LineEntry._(line, quantity, price, expiry, close);

  static String _plain(double value) =>
      value.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');

  /// Vacío es que no llegó; null si no se entiende.
  double? get arrived => _read(quantity, empty: 0);

  bool get hasValidPrice =>
      price.text.trim().isEmpty || _read(price, empty: 0) != null;

  static double? _read(TextEditingController field, {required double empty}) {
    final text = field.text.trim();
    if (text.isEmpty) return empty;
    final value = FormValidators.parseLocalizedDouble(text);
    return value == null || value < 0 ? null : value;
  }

  LineReceipt? receipt({required bool withPrice}) {
    final arrived = this.arrived;
    if (arrived == null || (withPrice && !hasValidPrice)) return null;
    final paid = _read(price, empty: 0) ?? 0;
    return LineReceipt(
      line: line,
      quantity: arrived,
      price: withPrice && arrived > 0 && paid > 0 ? paid : null,
      expiry: expiry,
      closeRest: closeRest && arrived < line.remaining,
    );
  }

  void dispose() {
    quantity.dispose();
    price.dispose();
  }
}

class _OrderReceiveDialogState extends State<OrderReceiveDialog> {
  late List<_LineEntry> _entries = [
    for (final line in widget.order.pendingLines) _LineEntry(line),
  ];

  @override
  void dispose() {
    for (final entry in _entries) {
      entry.dispose();
    }
    super.dispose();
  }

  void _replace(_LineEntry old, _LineEntry entry) => setState(() => _entries = [
        for (final other in _entries) identical(other, old) ? entry : other,
      ]);

  Future<void> _pickExpiry(_LineEntry entry) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: entry.expiry ?? now.add(const Duration(days: 30)),
      firstDate: now,
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) _replace(entry, entry.withExpiry(picked));
  }

  /// Lo cargado, o null si hay un número mal escrito o nada para guardar.
  List<LineReceipt>? _receipts(bool withPrice) {
    final receipts = [
      for (final entry in _entries) entry.receipt(withPrice: withPrice),
    ];
    if (receipts.contains(null)) return null;
    final valid = receipts.nonNulls.toList();
    return valid.any((receipt) => receipt.hasEffect) ? valid : null;
  }

  @override
  Widget build(BuildContext context) {
    final canSeeCosts = context.watch<AppConfigProvider>().canSeeCosts;
    final receipts = _receipts(canSeeCosts);
    return AlertDialog(
      title: Text(context.tr('receive_item_title', {
        'name': '${context.tr('order_number', {'number': widget.order.number})}'
            ' · ${orderSupplier(widget.order, context.langCode)}',
      })),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('order_receive_hint'),
                style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            Flexible(
              // Todas las líneas quedan armadas: así cada campo conserva lo
              // escrito al desplazarse.
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final entry in _entries) ...[
                      const Divider(height: 20),
                      _buildLine(entry, canSeeCosts),
                    ],
                  ],
                ),
              ),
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
          onPressed:
              receipts == null ? null : () => Navigator.pop(context, receipts),
          child: Text(context.tr('stock_in_btn')),
        ),
      ],
    );
  }

  Widget _buildLine(_LineEntry entry, bool canSeeCosts) {
    final line = entry.line;
    final arrived = entry.arrived;
    final left = arrived == null ? 0.0 : line.remaining - arrived;
    final expiry = entry.expiry;
    final invalid = context.tr('invalid_number');
    const number = TextInputType.numberWithOptions(decimal: true);

    return Column(
      key: ValueKey(line.itemId),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(line.productName,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(orderLineStatus(line, context.langCode),
            style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: entry.quantity,
                keyboardType: number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  labelText: context.tr('order_quantity_field'),
                  suffixText: bulkUnit(line.factor, line.unit),
                  errorText: arrived == null ? invalid : null,
                ),
              ),
            ),
            if (canSeeCosts) ...[
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: entry.price,
                  keyboardType: number,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: context.tr('order_price_field'),
                    suffixText: line.factor == 1
                        ? '/ ${line.unit}'
                        : bulkUnit(line.factor, line.unit),
                    errorText: entry.hasValidPrice ? null : invalid,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 4),
            IconButton(
              icon: Icon(expiry == null
                  ? Icons.event_outlined
                  : Icons.event_available_rounded),
              tooltip: context.tr('order_expiry_btn'),
              onPressed: () => _pickExpiry(entry),
            ),
          ],
        ),
        if (expiry != null)
          InputChip(
            label: Text('${context.tr('order_expiry_btn')}: '
                '${DateFormat.yMd(context.langCode).format(expiry)}'),
            onPressed: () => _pickExpiry(entry),
            onDeleted: () => _replace(entry, entry.withExpiry(null)),
          ),
        if (left > 0) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.tr(
                    'order_line_short', {'quantity': lineQuantity(line, left)}),
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              for (final (key, close) in const [
                ('order_rest_later', false),
                ('order_rest_never', true),
              ])
                ChoiceChip(
                  label: Text(context.tr(key)),
                  selected: entry.closeRest == close,
                  onSelected: (_) =>
                      _replace(entry, entry.withCloseRest(close)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
