import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/inventory/add_edit_product_screen.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart' as quantities;
import 'package:mi_despensa_app/utils/validators.dart';

/// Acciones sobre un ítem del inventario, compartidas por la tarjeta de
/// Android y la tabla de la consola web.
class InventoryItemActions {
  final InventoryItem item;
  final String restaurantId;
  final String? locationName;
  final VoidCallback? onUpdate;

  const InventoryItemActions({
    required this.item,
    required this.restaurantId,
    this.locationName,
    this.onUpdate,
  });

  static String formatQuantity(double q) => quantities.formatQuantity(q);

  /// Stock si la botella abierta quedó en [level] (1 = llena). Con un número
  /// entero, la que se abre es una de las llenas.
  static double withOpenBottleAt(double quantity, double level) {
    final closed = quantity.ceilToDouble() - 1;
    return (closed > 0 ? closed : 0) + level;
  }

  void _notify(BuildContext context, String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  void _notifyError(BuildContext context, Object error) =>
      _notify(context, context.trRead('error_with_detail', {'error': error}));

  /// Suma o resta [delta] sobre el stock que haya en el servidor.
  Future<void> adjustQuantity(BuildContext context, double delta) =>
      _changeQuantity(
          context,
          (inventory, email, uid) => inventory.adjustInventoryQuantity(
              item, restaurantId, delta, email,
              userId: uid));

  /// Fija el stock en un valor contado por el usuario.
  Future<void> setQuantity(BuildContext context, double quantity) =>
      _changeQuantity(
          context,
          (inventory, email, uid) => inventory.updateInventoryQuantity(
              item.id, restaurantId, quantity, email,
              userId: uid));

  Future<void> _changeQuantity(
    BuildContext context,
    Future<void> Function(
            InventoryManagementProvider inventory, String email, String? uid)
        change,
  ) async {
    final inventory =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;
    try {
      await change(
          inventory, user?.email ?? context.trRead('unknown'), user?.uid);
      onUpdate?.call();
    } catch (e) {
      if (context.mounted) _notifyError(context, e);
    }
  }

  Future<void> toggle86(BuildContext context) async {
    try {
      await Provider.of<InventoryManagementProvider>(context, listen: false)
          .toggleOutOfService86(
        item: item,
        restaurantId: restaurantId,
        is86: !item.isOutOfService86,
      );
    } catch (e) {
      if (context.mounted) _notifyError(context, e);
    }
  }

  Future<void> toggleShoppingList(BuildContext context, bool value) async {
    final inventoryProvider =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;
    try {
      final updatedItem = item.copyWith(onShoppingList: value);
      await inventoryProvider.updateInventoryItem(
        updatedItem,
        restaurantId,
        original: item,
        userEmail: user?.email,
        userId: user?.uid,
        logActivity: false,
      );
      onUpdate?.call();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(context.trRead('shopping_list_update_error', {'error': e})),
        ),
      );
    }
  }

  QrLabelSpec qrLabel(String lang) {
    final subtitle = [
      if (locationName != null && locationName!.isNotEmpty) locationName!,
      if (item.subLocation != null && item.subLocation!.isNotEmpty)
        item.subLocation!,
      if (item.station != null && item.station!.isNotEmpty)
        HospitalityPresets.stationLabel(item.station!, lang),
    ].join(' · ');
    return QrLabelSpec(
      code: 'ITEM:${item.id}',
      title: item.productName,
      subtitle: subtitle,
    );
  }

  Future<void> printQr(BuildContext context) async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final lang = context.langCodeRead;
    final pdfBytes = await PdfService.generateQrLabelsPdf(
      [qrLabel(lang)],
      AppStrings.translate(lang, 'qr_label_title', {'name': item.productName}),
      appConfig.selectedRestaurant?.name ??
          AppStrings.translate(lang, 'app_name'),
      lang: lang,
    );
    await Printing.sharePdf(
      bytes: pdfBytes,
      filename: 'qr_${item.id}.pdf',
    );
  }

  void edit(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddEditProductScreen(
          existingItem: item,
          restaurantId: restaurantId,
        ),
      ),
    ).then((_) => onUpdate?.call());
  }

  Future<void> delete(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('delete_product_title')),
        content: Text(
          ctx.tr('delete_product_msg', {'name': item.productName}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('delete')),
          ),
        ],
      ),
    );

    if (confirm != true || !context.mounted) return;

    final inventoryProvider =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;

    try {
      await inventoryProvider.deleteInventoryItem(
        item.id,
        restaurantId,
        userEmail: user?.email,
        userId: user?.uid,
      );
      onUpdate?.call();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context
              .trRead('product_deleted_msg', {'name': item.productName})),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('delete_error', {'error': e}))),
      );
    }
  }

  /// Pide los datos de una merma o rotura y la registra.
  Future<void> recordWaste(BuildContext context) async {
    final waste = await showDialog<_Waste>(
      context: context,
      builder: (_) => _WasteDialog(item: item),
    );
    if (waste == null || waste.quantity <= 0 || !context.mounted) return;

    final inventory =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;
    try {
      final recorded = await inventory.recordWasteOrBreakage(
        item: item,
        restaurantId: restaurantId,
        lostQuantity: waste.quantity,
        reason: waste.reason,
        userEmail: user?.email ?? context.trRead('unknown'),
        userId: user?.uid,
        notes: waste.notes,
      );
      onUpdate?.call();
      if (!context.mounted || recorded <= 0) return;
      _notify(
        context,
        context.trRead('loss_recorded_msg', {
          'qty': formatQuantity(recorded),
          'unit': item.inventoryUnit,
          'reason': HospitalityPresets.wasteReasonLabel(
              waste.reason, context.langCodeRead),
        }),
      );
    } catch (e) {
      if (context.mounted) _notifyError(context, e);
    }
  }
}

typedef _Waste = ({double quantity, String reason, String notes});

/// Dueño de sus campos de texto: se liberan recién cuando el diálogo terminó
/// de cerrarse, no durante la animación.
class _WasteDialog extends StatefulWidget {
  final InventoryItem item;

  const _WasteDialog({required this.item});

  @override
  State<_WasteDialog> createState() => _WasteDialogState();
}

class _WasteDialogState extends State<_WasteDialog> {
  final _quantityController = TextEditingController(text: '1');
  final _notesController = TextEditingController();
  late String _reason = widget.item.isAsset
      ? 'Rotura de vajilla o equipo'
      : HospitalityPresets.wasteReasons.first;

  @override
  void dispose() {
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop<_Waste>(context, (
        quantity:
            FormValidators.parseLocalizedDouble(_quantityController.text) ?? 0,
        reason: _reason,
        notes: _notesController.text,
      ));

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return AlertDialog(
      title: Text(context.tr('record_waste_title')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr('current_stock_summary', {
                'name': item.productName,
                'qty': InventoryItemActions.formatQuantity(item.quantity),
                'unit': item.inventoryUnit,
              }),
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _quantityController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: context
                    .tr('lost_quantity_label', {'unit': item.inventoryUnit}),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _reason,
              decoration:
                  InputDecoration(labelText: context.tr('reason_label')),
              items: [
                for (final reason in HospitalityPresets.wasteReasons)
                  DropdownMenuItem(
                    value: reason,
                    child: Text(HospitalityPresets.wasteReasonLabel(
                        reason, context.langCode)),
                  ),
              ],
              onChanged: (value) => setState(() => _reason = value ?? _reason),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesController,
              decoration: InputDecoration(
                labelText: context.tr('observation_optional'),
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
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.danger,
            foregroundColor: Colors.white,
          ),
          onPressed: _submit,
          child: Text(context.tr('record_loss_btn')),
        ),
      ],
    );
  }
}
