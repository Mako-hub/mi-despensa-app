import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/catalog_rules.dart';
import 'package:mi_despensa_app/utils/item_group.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final resId = Provider.of<AppConfigProvider>(context, listen: false)
        .selectedRestaurant
        ?.id;
    if (resId != null) {
      await Provider.of<InventoryManagementProvider>(context, listen: false)
          .loadSuppliers(resId);
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _openSupplierDialog(String restaurantId,
      {Supplier? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final catCtrl = TextEditingController(text: existing?.category ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    final inv =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    String? error;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: Text(existing == null
              ? ctx.tr('new_supplier_title')
              : ctx.tr('edit_supplier_title')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                      labelText: ctx.tr('name_required_label'),
                      errorText: error),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: catCtrl,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                      labelText: ctx.tr('supplier_category_label')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                      labelText: ctx.tr('supplier_phone_label')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(labelText: ctx.tr('email')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                      labelText: ctx.tr('supplier_notes_label')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(ctx.tr('cancel'))),
            ElevatedButton(
              onPressed: () {
                final nameError = catalogNameError(
                  nameCtrl.text,
                  [
                    for (final s in inv.suppliers)
                      if (s.id != existing?.id) s.name,
                  ],
                  duplicateKey: 'duplicate_supplier_error',
                  lang: ctx.langCodeRead,
                );
                if (nameError != null) {
                  setLocalState(() => error = nameError);
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(ctx.tr('save')),
            ),
          ],
        ),
      ),
    );

    if (ok == true && mounted) {
      final name = nameCtrl.text.trim();
      final supplier = Supplier(
        id: existing?.id ?? const Uuid().v4(),
        name: name,
        phone: phoneCtrl.text.trim().isNotEmpty ? phoneCtrl.text.trim() : null,
        email: emailCtrl.text.trim().isNotEmpty ? emailCtrl.text.trim() : null,
        category: catCtrl.text.trim().isNotEmpty ? catCtrl.text.trim() : null,
        notes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
        restaurantId: restaurantId,
      );
      try {
        await inv.saveSupplier(supplier);
        if (mounted) _notify('supplier_saved_msg', {'name': name});
      } catch (e) {
        if (mounted) _notify('save_error', {'error': e});
      }
    }

    nameCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    catCtrl.dispose();
    notesCtrl.dispose();
  }

  void _notify(String key, Map<String, Object?> params) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.trRead(key, params))));

  Future<void> _deleteSupplier(Supplier supplier, String restaurantId) async {
    final inv =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final int count;
    try {
      count =
          await inv.countItems(restaurantId, ItemGroup.supplier, supplier.id);
    } catch (e) {
      if (mounted) _notify('delete_error', {'error': e});
      return;
    }
    if (!mounted) return;
    if (count > 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.trPluralRead(
            'supplier_has_products_msg', count, {'name': supplier.name})),
      ));
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('delete_supplier_title')),
        content: Text(ctx.tr('delete_supplier_msg', {'name': supplier.name})),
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
    if (confirm != true) return;
    try {
      await inv.deleteSupplier(supplier.id, restaurantId);
      if (mounted) _notify('supplier_deleted_msg', {'name': supplier.name});
    } catch (e) {
      if (mounted) _notify('delete_error', {'error': e});
    }
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final restaurant = appConfig.selectedRestaurant;
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

    if (restaurant == null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.tr('suppliers'))),
        body: EmptyState(
          icon: Icons.local_shipping_outlined,
          title: context.tr('select_restaurant_title'),
        ),
      );
    }

    final canManage = appConfig.canManageRestaurant(restaurant.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('suppliers')),
        actions: [
          if (canManage)
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: context.tr('new_supplier_title'),
              onPressed: () => _openSupplierDialog(restaurant.id),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Consumer<InventoryManagementProvider>(
              builder: (context, inv, _) {
                final suppliers = inv.suppliers;
                if (suppliers.isEmpty) {
                  return EmptyState(
                    icon: Icons.local_shipping_outlined,
                    title: context.tr('no_suppliers_title'),
                    message: context.tr('no_suppliers_msg'),
                    action: canManage
                        ? ElevatedButton.icon(
                            icon: const Icon(Icons.add_rounded),
                            label: Text(context.tr('add_supplier_btn')),
                            onPressed: () => _openSupplierDialog(restaurant.id),
                          )
                        : null,
                  );
                }

                return LayoutBuilder(
                  builder: (context, constraints) {
                    const gap = WebColors.gap;
                    final cols = constraints.maxWidth >= 1100
                        ? 3
                        : constraints.maxWidth >= 680
                            ? 2
                            : 1;
                    final innerW =
                        constraints.maxWidth - (WebColors.pagePadH * 2);
                    final cardWidth = (innerW - gap * (cols - 1)) / cols;
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(WebColors.pagePadH),
                      child: Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: suppliers.map((s) {
                          final meta = [
                            if (s.category != null &&
                                s.category!.trim().isNotEmpty)
                              s.category!.trim(),
                            if (s.phone != null && s.phone!.trim().isNotEmpty)
                              s.phone!.trim(),
                            if (s.email != null && s.email!.trim().isNotEmpty)
                              s.email!.trim(),
                          ].join(' · ');
                          return SizedBox(
                            width: cardWidth,
                            child: Card(
                              margin: EdgeInsets.zero,
                              child: ListTile(
                                contentPadding:
                                    const EdgeInsets.fromLTRB(12, 6, 4, 6),
                                leading: const TintedIcon(
                                  icon: Icons.local_shipping_outlined,
                                  size: 36,
                                  iconSize: 18,
                                ),
                                title: Text(
                                  s.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (meta.isNotEmpty)
                                      Text(
                                        meta,
                                        style: TextStyle(
                                            fontSize: 11.5, color: muted),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    if (s.notes != null &&
                                        s.notes!.trim().isNotEmpty)
                                      Text(
                                        s.notes!.trim(),
                                        style: TextStyle(
                                            fontSize: 11, color: muted),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                  ],
                                ),
                                onTap: canManage
                                    ? () => _openSupplierDialog(restaurant.id,
                                        existing: s)
                                    : null,
                                trailing: canManage
                                    ? Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 18),
                                            tooltip: context.tr('edit'),
                                            onPressed: () =>
                                                _openSupplierDialog(
                                              restaurant.id,
                                              existing: s,
                                            ),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                                Icons.delete_outline_rounded,
                                                color: AppColors.danger,
                                                size: 18),
                                            tooltip: context.tr('delete'),
                                            onPressed: () => _deleteSupplier(
                                                s, restaurant.id),
                                          ),
                                        ],
                                      )
                                    : null,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
