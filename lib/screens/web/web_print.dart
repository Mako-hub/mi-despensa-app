import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/screens/web/web_purchase_group_card.dart';
import 'package:mi_despensa_app/screens/web/web_purchase_order_panel.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';
import 'package:mi_despensa_app/widgets/order_actions.dart';
import 'package:provider/provider.dart';

/// Abre la ventana de impresión con lo que mande [send], o avisa el error.
Future<void> _print(
  BuildContext context,
  Future<void> Function(SharingService sharing, String restaurant, String lang)
      send,
) async {
  final sharing = context.read<SharingService>();
  final messenger = ScaffoldMessenger.of(context);
  final lang = context.langCodeRead;
  final restaurant =
      context.read<AppConfigProvider>().selectedRestaurant?.name ??
          AppStrings.translate(lang, 'app_name');
  try {
    await send(sharing, restaurant, lang);
  } catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text(AppStrings.translate(lang, 'pdf_error', {'error': e})),
    ));
  }
}

/// Imprime una etiqueta QR por cada ítem, todas en la misma hoja.
Future<void> printQrLabels(
  BuildContext context,
  List<InventoryItemActions> items,
) =>
    _print(
      context,
      (sharing, restaurant, lang) => sharing.printLabels(
        [for (final item in items) item.qrLabel(lang)],
        title: items.length == 1
            ? AppStrings.translate(
                lang, 'qr_label_title', {'name': items.first.item.productName})
            : AppStrings.translate(lang, 'print_labels_title'),
        restaurantName: restaurant,
        lang: lang,
      ),
    );

/// Botón "Imprimir". [sheet] se arma recién al tocarlo.
class WebPrintButton extends StatefulWidget {
  final PrintSheet Function() sheet;
  final bool enabled;
  final bool dense;
  final bool iconOnly;

  const WebPrintButton({
    super.key,
    required this.sheet,
    this.enabled = true,
    this.dense = true,
    this.iconOnly = false,
  });

  @override
  State<WebPrintButton> createState() => _WebPrintButtonState();
}

class _WebPrintButtonState extends State<WebPrintButton> {
  bool _busy = false;

  Future<void> _send() async {
    final sheet = widget.sheet();
    setState(() => _busy = true);
    await _print(
      context,
      (sharing, restaurant, lang) =>
          sharing.printSheet(sheet, restaurantName: restaurant, lang: lang),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => WebButton(
        dense: widget.dense,
        iconOnly: widget.iconOnly,
        icon: Icons.print_outlined,
        label: context.tr('print'),
        enabled: widget.enabled && !_busy,
        onPressed: _send,
      );
}

/// Lo que se está filtrando, ej. "Stock bajo · Heladera 1".
String printNote(Iterable<String?> filters) => filters
    .whereType<String>()
    .where((filter) => filter.trim().isNotEmpty)
    .join(' · ');

/// Texto buscado, entre comillas; null si no se busca nada.
String? printSearch(String search) =>
    search.trim().isEmpty ? null : '"${search.trim()}"';

/// [items] tal como se ven en Inventario, con los filtros de [query].
PrintSheet inventoryPrintSheet({
  required List<InventoryItem> items,
  required InventoryNames names,
  required InventoryQuery query,
  required String lang,
  bool showCosts = true,
}) {
  String tr(String key) => AppStrings.translate(lang, key);
  final date = DateFormat.yMd(lang);
  return PrintSheet(
    title: tr('nav_inventory'),
    note: printNote([
      AppStrings.translatePlural(lang, 'items_singular_plural', items.length),
      switch (query.stock) {
        StockFilter.all => null,
        StockFilter.inStock => tr('web_inv_tile_in_stock'),
        StockFilter.low => tr('filter_low'),
        StockFilter.out => tr('web_inv_tile_out'),
        StockFilter.expiring => tr('filter_expiring'),
      },
      if (query.type case final type?)
        HospitalityPresets.itemTypeLabel(type, lang),
      names.locations[query.locationId],
      names.categories[query.categoryId],
      names.suppliers[query.supplierId],
      if (query.station case final station?)
        HospitalityPresets.stationLabel(station, lang),
      printSearch(query.search),
    ]),
    sections: [
      PrintSection(
        columns: [
          PrintColumn(tr('web_inv_col_product'), flex: 5),
          PrintColumn(tr('web_col_status'), flex: 2.4),
          PrintColumn(tr('web_inv_col_stock'), flex: 2, alignEnd: true),
          PrintColumn(tr('web_inv_col_min'), flex: 1.4, alignEnd: true),
          PrintColumn(tr('filter_location'), flex: 3.4),
          PrintColumn(tr('filter_category'), flex: 2.6),
          PrintColumn(tr('web_inv_col_supplier'), flex: 2.8),
          PrintColumn(tr('expiry_date_label'), flex: 2.2),
          if (showCosts)
            PrintColumn(tr('web_inv_col_value'), flex: 2, alignEnd: true),
        ],
        rows: [
          for (final item in items)
            [
              item.productName,
              stockStatusLabel(lang, StockStatus.of(item)),
              '${formatQuantity(item.quantity)} ${item.inventoryUnit}',
              formatQuantity(item.minimumStockLevel),
              names.location(item),
              names.category(item),
              names.supplier(item),
              if (item.expiryDate case final expiry?)
                date.format(expiry.toDate())
              else
                null,
              if (showCosts)
                switch (stockValue(item)) {
                  final value? => moneyText(lang, value),
                  null => null,
                },
            ],
        ],
      ),
    ],
  );
}

/// Un pedido por grupo; lo que quedó en cero no se imprime. [titleOf] es null
/// para la lista única, que no lleva subtítulo.
PrintSheet purchasePrintSheet({
  required List<PurchaseGroup> groups,
  required String lang,
  String Function(PurchaseGroup group)? titleOf,
  bool showCosts = true,
}) {
  String tr(String key) => AppStrings.translate(lang, key);
  return PrintSheet(
    title: tr('purchase_order_pdf_title'),
    sections: [
      for (final group in groups)
        if (group.receivable case final items when items.isNotEmpty)
          PrintSection(
            title: titleOf?.call(group),
            note: supplierContact(group.supplier),
            columns: [
              PrintColumn(tr('web_inv_col_product'), flex: 5),
              PrintColumn(
                tr('quantity_to_buy_label'),
                flex: 2.5,
                alignEnd: true,
              ),
              if (showCosts)
                PrintColumn(tr('web_buy_estimated'), flex: 2, alignEnd: true),
            ],
            rows: [
              for (final item in items)
                [
                  item.productName,
                  '${formatQuantity(item.quantityToBuy ?? 0)} '
                      '${purchaseUnit(item)}',
                  if (showCosts)
                    switch (purchaseCost(item)) {
                      final cost? => moneyText(lang, cost),
                      null => null,
                    },
                ],
            ],
            total: !showCosts
                ? null
                : '${tr('web_buy_estimated')}: '
                    '${purchaseTotalText(lang, group)}',
          ),
    ],
  );
}

/// Un pedido a un proveedor, con lo que llegó y lo que faltó. En camino queda
/// lugar para anotar lo recibido a mano.
PrintSheet orderPrintSheet({
  required SupplierOrder order,
  required String lang,
  required bool showCosts,
}) {
  String tr(String key, [Map<String, Object?> args = const {}]) =>
      AppStrings.translate(lang, key, args);
  final date = DateFormat.yMd(lang);
  final received = order.status == OrderStatus.received;
  final total = tr(received ? 'order_col_paid' : 'web_buy_estimated');
  return PrintSheet(
    title: tr('order_number', {'number': order.number}),
    note: [
      tr('supplier_line', {'name': orderSupplier(order, lang)}),
      tr('date_line', {'date': date.format(order.createdAt.toDate())}),
      if (order.expectedAt?.toDate() case final day?)
        tr('order_delivery_line', {'date': date.format(day)}),
      if (order.note case final note?) tr('order_note_line', {'note': note}),
    ].join(' · '),
    sections: [
      PrintSection(
        columns: [
          PrintColumn(tr('web_inv_col_product'), flex: 4),
          PrintColumn(tr('web_col_status'), flex: 5),
          if (showCosts) PrintColumn(total, flex: 2, alignEnd: true),
          if (order.isOpen)
            PrintColumn.blank(tr('order_quantity_field'), flex: 2),
        ],
        rows: [
          for (final line in order.lines)
            [
              line.productName,
              orderLineStatus(line, lang),
              if (showCosts)
                switch (received ? line.receivedCost : line.orderedCost) {
                  final cost? => moneyText(lang, cost),
                  null => null,
                },
            ],
        ],
        total: showCosts ? '$total: ${orderTotalText(lang, order)}' : null,
      ),
    ],
  );
}
