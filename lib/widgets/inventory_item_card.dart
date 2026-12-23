import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/inventory/add_edit_product_screen.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/validators.dart';

class InventoryItemCard extends StatelessWidget {
  final InventoryItem item;
  final String restaurantId;
  final VoidCallback onUpdate;
  final String? locationName;
  final String? categoryName;

  const InventoryItemCard({
    super.key,
    required this.item,
    required this.restaurantId,
    required this.onUpdate,
    this.locationName,
    this.categoryName,
  });

  Future<void> _updateQuantity(BuildContext context, double newQuantity) async {
    final inventoryProvider =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final user = appConfig.currentUser;

    try {
      await inventoryProvider.updateInventoryQuantity(
        item.id,
        restaurantId,
        newQuantity,
        user?.email ?? context.trRead('unknown'),
        userId: user?.uid,
      );
      onUpdate();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(context.trRead('error_with_detail', {'error': e}))),
      );
    }
  }

  Future<void> _toggleShoppingList(BuildContext context, bool value) async {
    final inventoryProvider =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;
    try {
      final updatedItem = item.copyWith(onShoppingList: value);
      await inventoryProvider.updateInventoryItem(
        updatedItem,
        restaurantId,
        userEmail: user?.email,
        userId: user?.uid,
        logActivity: false,
      );
      onUpdate();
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

  Future<void> _printQr(BuildContext context) async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final lang = context.langCodeRead;
    final subtitle = [
      if (locationName != null && locationName!.isNotEmpty) locationName!,
      if (item.subLocation != null && item.subLocation!.isNotEmpty)
        item.subLocation!,
      if (item.station != null && item.station!.isNotEmpty)
        HospitalityPresets.stationLabel(item.station!, lang),
    ].join(' · ');

    final pdfBytes = await PdfService.generateQrLabelsPdf(
      [
        QrLabelSpec(
          code: 'ITEM:${item.id}',
          title: item.productName,
          subtitle: subtitle,
        ),
      ],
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

  void _editItem(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddEditProductScreen(
          existingItem: item,
          restaurantId: restaurantId,
        ),
      ),
    ).then((_) => onUpdate());
  }

  Future<void> _deleteItem(BuildContext context) async {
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
      onUpdate();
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

  void _showQuickAdjustSheet(BuildContext context) {
    final qtyCtrl = TextEditingController(text: _formatQuantity(item.quantity));
    final unitLower = item.inventoryUnit.toLowerCase();
    final isBottleLike = unitLower.contains('bot') ||
        unitLower == 'l' ||
        unitLower.contains('litro') ||
        unitLower.contains('liter');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              ctx.tr('quick_adjust_title', {'name': item.productName}),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: qtyCtrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText:
                    ctx.tr('new_quantity_label', {'unit': item.inventoryUnit}),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: isBottleLike
                  ? [
                      for (final f in const [0.25, 0.5, 0.75, 1.0])
                        ActionChip(
                          label: Text(
                            f == 1.0
                                ? ctx.tr('bottle_full')
                                : f == 0.75
                                    ? ctx.tr('bottle_3_4')
                                    : f == 0.5
                                        ? ctx.tr('bottle_half')
                                        : ctx.tr('bottle_1_4'),
                          ),
                          onPressed: () {
                            final whole = item.quantity.floorToDouble();
                            final target =
                                whole > 0 && f < 1.0 ? (whole - 1) + f : f;
                            qtyCtrl.text = target.toString();
                          },
                        ),
                    ]
                  : [
                      for (final delta in const [-5.0, -0.5, 0.5, 5.0, 10.0])
                        ActionChip(
                          label: Text(
                              '${delta > 0 ? '+' : ''}${_formatQuantity(delta)}'),
                          onPressed: () {
                            final current = FormValidators.parseLocalizedDouble(
                                    qtyCtrl.text) ??
                                item.quantity;
                            final next =
                                (current + delta).clamp(0.0, double.infinity);
                            qtyCtrl.text = _formatQuantity(next);
                          },
                        ),
                    ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.delete_sweep_outlined,
                        size: 18, color: AppColors.danger),
                    label: Text(
                      ctx.tr('waste_breakage_btn'),
                      style: const TextStyle(color: AppColors.danger),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showWasteDialog(context);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      final parsed =
                          FormValidators.parseLocalizedDouble(qtyCtrl.text);
                      if (parsed != null && parsed >= 0) {
                        Navigator.pop(ctx);
                        _updateQuantity(context, parsed);
                      }
                    },
                    child: Text(ctx.tr('apply')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ).whenComplete(qtyCtrl.dispose);
  }

  Future<void> _showWasteDialog(BuildContext context) async {
    final qtyCtrl = TextEditingController(text: '1');
    final notesCtrl = TextEditingController();
    String reason = item.isAsset
        ? 'Rotura de vajilla o equipo'
        : HospitalityPresets.wasteReasons.first;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(ctx.tr('record_waste_title')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ctx.tr('current_stock_summary', {
                    'name': item.productName,
                    'qty': _formatQuantity(item.quantity),
                    'unit': item.inventoryUnit,
                  }),
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: qtyCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: ctx.tr(
                        'lost_quantity_label', {'unit': item.inventoryUnit}),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: reason,
                  decoration:
                      InputDecoration(labelText: ctx.tr('reason_label')),
                  items: HospitalityPresets.wasteReasons
                      .map((r) => DropdownMenuItem(
                            value: r,
                            child: Text(HospitalityPresets.wasteReasonLabel(
                                r, ctx.langCode)),
                          ))
                      .toList(),
                  onChanged: (v) => setLocal(() => reason = v ?? reason),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(
                    labelText: ctx.tr('observation_optional'),
                  ),
                ),
              ],
            ),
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
              child: Text(ctx.tr('record_loss_btn')),
            ),
          ],
        ),
      ),
    );

    if (ok == true && context.mounted) {
      final lost = FormValidators.parseLocalizedDouble(qtyCtrl.text) ?? 0;
      if (lost > 0) {
        final inv =
            Provider.of<InventoryManagementProvider>(context, listen: false);
        final user =
            Provider.of<AppConfigProvider>(context, listen: false).currentUser;
        await inv.recordWasteOrBreakage(
          item: item,
          restaurantId: restaurantId,
          lostQuantity: lost,
          reason: reason,
          userEmail: user?.email ?? context.trRead('unknown'),
          userId: user?.uid,
          notes: notesCtrl.text,
        );
        onUpdate();
        if (context.mounted) {
          final reasonLabel =
              HospitalityPresets.wasteReasonLabel(reason, context.langCodeRead);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(context.trRead('loss_recorded_msg', {
                'qty': _formatQuantity(lost),
                'unit': item.inventoryUnit,
                'reason': reasonLabel,
              })),
            ),
          );
        }
      }
    }
    qtyCtrl.dispose();
    notesCtrl.dispose();
  }

  void _showDetails(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final canAdjust = appConfig.canAdjustStock(restaurantId);

    final fullLocation = [
      if (locationName != null && locationName!.isNotEmpty) locationName!,
      if (item.subLocation != null && item.subLocation!.isNotEmpty)
        item.subLocation!,
    ].join(' → ');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF18221D) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        final lang = sheetCtx.langCode;
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    _buildProductAvatar(sheetCtx, size: 54),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.productName,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            sheetCtx.tr('card_updated_meta', {
                              'type': HospitalityPresets.itemTypeLabel(
                                  item.itemType, lang),
                              'date': DateFormat.Md(lang)
                                  .add_Hm()
                                  .format(item.lastUpdated.toDate()),
                            }),
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Divider(height: 1),
                const SizedBox(height: 14),
                if (fullLocation.isNotEmpty)
                  _buildDetailRow(
                    sheetCtx,
                    icon: Icons.place_outlined,
                    label: sheetCtx.tr('where_stored'),
                    value: fullLocation,
                  ),
                if (item.station != null && item.station!.isNotEmpty)
                  _buildDetailRow(
                    sheetCtx,
                    icon: Icons.badge_outlined,
                    label: sheetCtx.tr('station_sector'),
                    value: HospitalityPresets.stationLabel(item.station!, lang),
                  ),
                _buildDetailRow(
                  sheetCtx,
                  icon: Icons.inventory_2_outlined,
                  label: sheetCtx.tr('current_stock'),
                  value:
                      '${_formatQuantity(item.quantity)} ${item.inventoryUnit}',
                ),
                _buildDetailRow(
                  sheetCtx,
                  icon: Icons.notifications_active_outlined,
                  label: sheetCtx.tr('min_stock'),
                  value:
                      '${_formatQuantity(item.minimumStockLevel)} ${item.inventoryUnit}',
                ),
                if (item.equipmentStatus != null)
                  _buildDetailRow(
                    sheetCtx,
                    icon: Icons.build_outlined,
                    label: sheetCtx.tr('technical_status'),
                    value: HospitalityPresets.equipmentStatusLabel(
                        item.equipmentStatus!, lang),
                  ),
                if (categoryName != null && categoryName!.isNotEmpty)
                  _buildDetailRow(
                    sheetCtx,
                    icon: Icons.category_outlined,
                    label: sheetCtx.tr('category_label'),
                    value: categoryName!,
                  ),
                if (item.productBarcode != null &&
                    item.productBarcode!.isNotEmpty)
                  _buildDetailRow(
                    sheetCtx,
                    icon: Icons.qr_code_2_rounded,
                    label: sheetCtx.tr('barcode_label'),
                    value: item.productBarcode!,
                  ),
                if (item.expiryDate != null)
                  _buildDetailRow(
                    sheetCtx,
                    icon: Icons.event_outlined,
                    label: sheetCtx.tr('expiry_date_label'),
                    value:
                        DateFormat.yMd(lang).format(item.expiryDate!.toDate()),
                  ),
                if (item.technicalNotes != null &&
                    item.technicalNotes!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.info.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.itemType == ItemType.cleaning
                              ? sheetCtx.tr('chemical_safety_label')
                              : item.isAsset
                                  ? sheetCtx.tr('technical_sheet_label')
                                  : sheetCtx.tr('allergens_label'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.info,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.technicalNotes!,
                          style: const TextStyle(fontSize: 13, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                ],
                if (item.inventoryNotes != null &&
                    item.inventoryNotes!.isNotEmpty)
                  _buildDetailRow(
                    sheetCtx,
                    icon: Icons.notes_outlined,
                    label: sheetCtx.tr('notes'),
                    value: item.inventoryNotes!,
                  ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                        label: const Text('QR'),
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _printQr(context);
                        },
                      ),
                    ),
                    if (canAdjust) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.delete_sweep_outlined,
                              size: 18, color: AppColors.danger),
                          label: Text(sheetCtx.tr('waste_short'),
                              style: const TextStyle(color: AppColors.danger)),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _showWasteDialog(context);
                          },
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        child: Text(sheetCtx.tr('close')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, size: 20, color: const Color(0xFF2D6A4F)),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  String _formatQuantity(double q) {
    if (q.truncateToDouble() == q) {
      return q.toInt().toString();
    }
    return q.toStringAsFixed(1);
  }

  Widget _buildProductAvatar(BuildContext context, {double size = 46}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (item.productImageUrl != null && item.productImageUrl!.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          item.productImageUrl!,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallbackAvatar(isDark, size),
        ),
      );
    }
    return _buildFallbackAvatar(isDark, size);
  }

  Widget _buildFallbackAvatar(bool isDark, double size) {
    IconData icon = Icons.restaurant_menu_rounded;
    if (item.itemType == ItemType.equipment) {
      icon = Icons.precision_manufacturing_outlined;
    } else if (item.itemType == ItemType.utensil) {
      icon = Icons.soup_kitchen_outlined;
    } else if (item.itemType == ItemType.cleaning) {
      icon = Icons.cleaning_services_outlined;
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF203227) : const Color(0xFFE8F5E9),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        icon,
        color: isDark ? const Color(0xFF74C69D) : const Color(0xFF1B4332),
        size: size * 0.52,
      ),
    );
  }

  Widget _buildStatusBadge(BuildContext context, bool isDark) {
    final bool isMaint = item.equipmentStatus == EquipmentStatus.maintenance;
    final bool is86 = item.isOutOfService86 || item.quantity <= 0;
    final bool isLowStock = !is86 && (item.quantity < item.minimumStockLevel);

    Color bgColor;
    Color textColor;
    String label;

    if (isMaint) {
      bgColor = isDark ? const Color(0xFF3E1A1B) : const Color(0xFFFEE2E2);
      textColor = isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
      label = context.tr('status_in_maintenance');
    } else if (is86) {
      bgColor = isDark ? const Color(0xFF3E1A1B) : const Color(0xFFFEE2E2);
      textColor = isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
      label = item.isOutOfService86 && item.quantity > 0
          ? '86'
          : context.tr('status_out_of_stock');
    } else if (isLowStock) {
      bgColor = isDark ? const Color(0xFF382C13) : const Color(0xFFFEF3C7);
      textColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
      label = context.tr('status_low_stock');
    } else {
      bgColor = isDark ? const Color(0xFF1B3827) : const Color(0xFFDCFCE7);
      textColor = isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D);
      label = item.isAsset
          ? context.tr('status_operational')
          : context.tr('status_in_stock');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: textColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: textColor,
              fontWeight: FontWeight.w700,
              fontSize: 11,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget? _buildExpiryPill(BuildContext context, bool isDark) {
    if (item.expiryDate == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final exp = item.expiryDate!.toDate();
    final days = exp.difference(today).inDays;
    if (days > 7) return null;

    final isExpired = days < 0;
    final bg = isExpired
        ? (isDark ? const Color(0xFF3E1A1B) : const Color(0xFFFEE2E2))
        : (isDark ? const Color(0xFF382C13) : const Color(0xFFFEF3C7));
    final fg = isExpired
        ? (isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C))
        : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));

    final label = isExpired
        ? context.tr('status_expired')
        : days == 0
            ? context.tr('status_expires_today')
            : context.tr('status_expires_in_days', {'days': days});

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w700,
          fontSize: 10.5,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final bool canAdjust = appConfig.canAdjustStock(restaurantId);
    final bool canManage = appConfig.canManageRestaurant(restaurantId);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final embedded = WebShellScope.isEmbedded(context);
    final expiryPill = _buildExpiryPill(context, isDark);
    final lang = context.langCode;

    final locatorParts = <String>[
      if (locationName != null && locationName!.isNotEmpty) locationName!,
      if (item.subLocation != null && item.subLocation!.isNotEmpty)
        item.subLocation!,
      if (item.station != null && item.station!.isNotEmpty)
        HospitalityPresets.stationLabel(item.station!, lang),
      if (categoryName != null && categoryName!.isNotEmpty) categoryName!,
    ];

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showDetails(context),
        child: Padding(
          padding: EdgeInsets.all(embedded ? 6 : 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildProductAvatar(context, size: embedded ? 32 : 46),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.productName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: embedded ? 14 : 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: embedded ? 2 : 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: embedded ? 0 : 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _buildStatusBadge(context, isDark),
                            if (expiryPill != null) expiryPill,
                            Text(
                              context.tr('min_short', {
                                'qty': _formatQuantity(item.minimumStockLevel),
                                'unit': item.inventoryUnit,
                              }),
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                        if (!embedded && locatorParts.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            locatorParts.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? Colors.white54 : Colors.black45,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      color: isDark ? Colors.white60 : Colors.black45,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    onSelected: (value) {
                      if (value == 'details') _showDetails(context);
                      if (value == 'adjust') _showQuickAdjustSheet(context);
                      if (value == 'waste') _showWasteDialog(context);
                      if (value == 'qr') _printQr(context);
                      if (value == 'toggle86') {
                        Provider.of<InventoryManagementProvider>(context,
                                listen: false)
                            .toggleOutOfService86(
                          item: item,
                          restaurantId: restaurantId,
                          is86: !item.isOutOfService86,
                        );
                      }
                      if (value == 'edit') _editItem(context);
                      if (value == 'delete') _deleteItem(context);
                    },
                    itemBuilder: (menuCtx) => [
                      PopupMenuItem(
                          value: 'details',
                          child: Text(menuCtx.tr('action_view_details'))),
                      if (canAdjust) ...[
                        PopupMenuItem(
                            value: 'adjust',
                            child: Text(menuCtx.tr('action_adjust_qty'))),
                        PopupMenuItem(
                            value: 'waste',
                            child: Text(menuCtx.tr('action_record_waste'))),
                        PopupMenuItem(
                          value: 'toggle86',
                          child: Text(item.isOutOfService86
                              ? menuCtx.tr('action_unmark_86')
                              : menuCtx.tr('action_mark_86')),
                        ),
                      ],
                      PopupMenuItem(
                          value: 'qr',
                          child: Text(menuCtx.tr('action_print_qr'))),
                      if (canManage) ...[
                        PopupMenuItem(
                            value: 'edit',
                            child: Text(menuCtx.tr('action_edit_item'))),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            menuCtx.tr('action_delete_item'),
                            style: const TextStyle(color: AppColors.danger),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              if (!embedded) ...[
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  thickness: 0.8,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.06),
                ),
                const SizedBox(height: 10),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: canAdjust
                        ? () =>
                            _toggleShoppingList(context, !item.onShoppingList)
                        : null,
                    child: Container(
                      padding: EdgeInsets.symmetric(
                          horizontal: embedded ? 6 : 10,
                          vertical: embedded ? 3 : 6),
                      decoration: BoxDecoration(
                        color: item.onShoppingList
                            ? (isDark
                                ? const Color(0xFF1B3D2B)
                                : const Color(0xFFDCFCE7))
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: item.onShoppingList
                              ? (isDark
                                  ? const Color(0xFF52B788)
                                  : const Color(0xFF16A34A))
                              : (isDark ? Colors.white24 : Colors.black12),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            item.onShoppingList
                                ? Icons.shopping_bag
                                : Icons.add_shopping_cart_outlined,
                            size: 14,
                            color: item.onShoppingList
                                ? (isDark
                                    ? const Color(0xFF86EFAC)
                                    : const Color(0xFF15803D))
                                : (isDark ? Colors.white70 : Colors.black54),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            item.onShoppingList
                                ? context.tr('on_list_btn')
                                : context.tr('order_btn'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: item.onShoppingList
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: item.onShoppingList
                                  ? (isDark
                                      ? const Color(0xFF86EFAC)
                                      : const Color(0xFF15803D))
                                  : (isDark ? Colors.white70 : Colors.black87),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF223128)
                          : const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF2E4136)
                            : const Color(0xFFE5E7EB),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(24)),
                          onTap: (canAdjust && item.quantity > 0)
                              ? () => _updateQuantity(
                                  context,
                                  (item.quantity - 1) < 0
                                      ? 0
                                      : item.quantity - 1)
                              : null,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: embedded ? 6 : 10,
                                vertical: embedded ? 3 : 6),
                            child: Icon(
                              Icons.remove_rounded,
                              size: 16,
                              color: canAdjust && item.quantity > 0
                                  ? (isDark ? Colors.white : Colors.black87)
                                  : Colors.grey,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: canAdjust
                              ? () => _showQuickAdjustSheet(context)
                              : null,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: embedded ? 4 : 8,
                                vertical: embedded ? 3 : 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${_formatQuantity(item.quantity)} ${item.inventoryUnit}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? const Color(0xFFD8F3DC)
                                        : const Color(0xFF1B4332),
                                  ),
                                ),
                                if (canAdjust) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 12,
                                    color: (isDark
                                            ? const Color(0xFFD8F3DC)
                                            : const Color(0xFF1B4332))
                                        .withValues(alpha: 0.65),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        InkWell(
                          borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(24)),
                          onTap: canAdjust
                              ? () =>
                                  _updateQuantity(context, item.quantity + 1)
                              : null,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: embedded ? 6 : 10,
                                vertical: embedded ? 3 : 6),
                            child: Icon(
                              Icons.add_rounded,
                              size: 16,
                              color: canAdjust
                                  ? (isDark ? Colors.white : Colors.black87)
                                  : Colors.grey,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
