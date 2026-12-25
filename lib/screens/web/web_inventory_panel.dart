import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_stock_stepper.dart';
import 'package:mi_despensa_app/screens/web/web_product_form.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/area_actions.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';
import 'package:mi_despensa_app/widgets/transfer_actions.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:provider/provider.dart';

/// Ficha completa de un ítem, al costado de la tabla.
class WebInventoryPanel extends StatelessWidget {
  static const double width = 340;

  final InventoryItem item;
  final InventoryNames names;
  final DateTime now;
  final bool canAdjust;
  final bool canManage;
  final bool canSend;
  final InventoryItemActions actions;
  final VoidCallback onClose;

  const WebInventoryPanel({
    super.key,
    required this.item,
    required this.names,
    required this.now,
    required this.canAdjust,
    required this.canManage,
    this.canSend = false,
    required this.actions,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) => WebCard(
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context),
              Divider(height: 1, color: WebPalette.border(context)),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (item.productImageUrl?.isNotEmpty ?? false) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(WebColors.radiusSm),
                        child: Image.network(
                          item.productImageUrl!,
                          height: 150,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    WebStockStepper(
                      item: item,
                      actions: actions,
                      enabled: canAdjust,
                    ),
                    const SizedBox(height: 14),
                    ..._buildDetails(context),
                  ],
                ),
              ),
              Divider(height: 1, color: WebPalette.border(context)),
              Padding(
                padding: const EdgeInsets.all(12),
                child: _buildActions(context),
              ),
            ],
          ),
        ),
      );

  Widget _buildHeader(BuildContext context) {
    final badge = webStockBadge(context, item);
    final lang = context.langCode;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.productName,
                  style: webSans(
                    context,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.title(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.tr('card_updated_meta', {
                    'type':
                        HospitalityPresets.itemTypeLabel(item.itemType, lang),
                    'date': DateFormat.Md(lang)
                        .add_Hm()
                        .format(item.lastUpdated.toDate()),
                  }),
                  style: webSans(context,
                      fontSize: 11.5, color: WebPalette.muted(context)),
                ),
                if (badge != null) ...[const SizedBox(height: 8), badge],
              ],
            ),
          ),
          WebIconButton(
            icon: Icons.close_rounded,
            tooltip: context.tr('close'),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildDetails(BuildContext context) {
    final lang = context.langCode;
    final unit = item.inventoryUnit;
    String quantity(double value) =>
        '${InventoryItemActions.formatQuantity(value)} $unit';
    final value = stockValue(item);
    final expiry = item.expiryDate?.toDate();
    final station = item.station ?? '';
    final status = item.equipmentStatus;
    final arriving =
        context.watch<InventoryManagementProvider>().onTheWay(item.id);

    final rows = <(String, String?)>[
      if (arriving > 0) ('orders_tab_open', quantity(arriving)),
      ('min_stock', quantity(item.minimumStockLevel)),
      if (item.maximumStockLevel case final max?) ('max_stock', quantity(max)),
      ('where_stored', names.location(item)),
      if (station.isNotEmpty)
        ('station_sector', HospitalityPresets.stationLabel(station, lang)),
      ('category_label', names.category(item)),
      ('web_inv_col_supplier', names.supplier(item)),
      if (context.watch<AppConfigProvider>().canSeeCosts)
        ('stock_value', value == null ? null : webMoney(context, value)),
      if (status != null)
        (
          'technical_status',
          HospitalityPresets.equipmentStatusLabel(status, lang)
        ),
      ('barcode_label', item.productBarcode),
    ];

    return [
      for (final (label, text) in rows) _row(context, label, text),
      _row(
        context,
        'expiry_date_label',
        expiry == null ? null : DateFormat.yMd(lang).format(expiry),
        color: webExpiryColor(context, item, now),
      ),
      if (HospitalityPresets.equipmentNotes(item, lang) case final notes?)
        _note(
          context,
          item.itemType == ItemType.cleaning
              ? 'chemical_safety_label'
              : item.isAsset
                  ? 'technical_sheet_label'
                  : 'allergens_label',
          notes,
        ),
      if (item.inventoryNotes?.isNotEmpty ?? false)
        _note(context, 'notes', item.inventoryNotes!),
    ];
  }

  Widget _row(BuildContext context, String label, String? text,
          {Color? color}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Text(
                context.tr(label),
                style: webSans(context,
                    fontSize: 12, color: WebPalette.muted(context)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: Text(
                text == null || text.isEmpty ? '—' : text,
                textAlign: TextAlign.end,
                style: webTabular(webSans(
                  context,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: color ?? WebPalette.ink(context),
                )),
              ),
            ),
          ],
        ),
      );

  Widget _note(BuildContext context, String label, String text) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr(label),
              style: webSans(context,
                  fontSize: 12, color: WebPalette.muted(context)),
            ),
            const SizedBox(height: 3),
            SelectableText(
              text,
              style: webSans(context, fontSize: 12.5, height: 1.4),
            ),
          ],
        ),
      );

  Widget _buildActions(BuildContext context) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (canManage)
            WebPrimaryButton(
              icon: Icons.edit_outlined,
              label: context.tr('edit'),
              onPressed: () async {
                await showWebProductForm(
                  context,
                  restaurantId: actions.restaurantId,
                  existingItem: item,
                );
                actions.onUpdate?.call();
              },
            ),
          if (AreaActions.isWithdrawable(item) &&
              AreaActions.canWithdraw(context, actions.restaurantId))
            WebButton(
              icon: Icons.move_down_rounded,
              label: context.tr('withdraw_btn'),
              onPressed: () => AreaActions(actions.restaurantId)
                  .withdraw(context, item: item),
            ),
          if (canAdjust) ...[
            WebButton(
              icon: item.onShoppingList
                  ? Icons.shopping_bag_rounded
                  : Icons.add_shopping_cart_rounded,
              label:
                  context.tr(item.onShoppingList ? 'on_list_btn' : 'order_btn'),
              onPressed: () =>
                  actions.toggleShoppingList(context, !item.onShoppingList),
            ),
            WebButton(
              icon: Icons.delete_sweep_outlined,
              label: context.tr('waste_short'),
              onPressed: () => actions.recordWaste(context),
            ),
          ],
          if (canSend && item.quantity > 0)
            WebButton(
              icon: Icons.local_shipping_outlined,
              label: context.tr('transfer_send'),
              onPressed: () =>
                  TransferActions(actions.restaurantId).send(context, [item]),
            ),
          WebButton(
            icon: Icons.qr_code_2_rounded,
            label: 'QR',
            onPressed: () => printQrLabels(context, [actions]),
          ),
        ],
      );
}
