import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_settings_form.dart';
import 'package:mi_despensa_app/screens/web/web_settings_list.dart';
import 'package:mi_despensa_app/utils/catalog_rules.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/item_group.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

/// Proveedores: contactos, rubro y días de entrega.
class WebSettingsSuppliers extends StatelessWidget {
  static const _texts = WebSettingsTexts(
    title: 'suppliers',
    add: 'new_supplier_title',
    edit: 'edit_supplier_title',
    deleteTitle: 'delete_supplier_title',
    deleteMessage: 'delete_supplier_msg',
    deleted: 'supplier_deleted_msg',
    emptyTitle: 'no_suppliers_title',
    emptyMessage: 'no_suppliers_msg',
  );

  final String restaurantId;
  final WebFormController form;
  final bool loading;

  const WebSettingsSuppliers({
    super.key,
    required this.restaurantId,
    required this.form,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryManagementProvider>();
    final suppliers = inventory.suppliers;

    WebColumn<Supplier> column(
      String label,
      String? Function(Supplier supplier) text, {
      int flex = 2,
      bool mono = false,
      double minTableWidth = 0,
    }) =>
        WebColumn(
          label: context.tr(label),
          flex: flex,
          minTableWidth: minTableWidth,
          sortKey: (supplier) => switch (text(supplier)?.trim()) {
            final value? when value.isNotEmpty => InventoryQuery.fold(value),
            _ => null,
          },
          text: text,
          cell: (_, supplier) =>
              WebCellText(text(supplier), mono: mono, tooltip: true),
        );

    return WebSettingsList<Supplier>(
      restaurantId: restaurantId,
      form: form,
      group: ItemGroup.supplier,
      texts: _texts,
      rows: suppliers,
      loading: loading,
      error: inventory.suppliersError,
      idOf: (supplier) => supplier.id,
      nameOf: (supplier) => supplier.name,
      searchIn: (supplier) => [
        supplier.category,
        supplier.phone,
        supplier.email,
        supplier.notes,
      ],
      columns: [
        column('web_set_field', (supplier) => supplier.category),
        column('web_set_phone', (supplier) => supplier.phone,
            flex: 3, mono: true),
        column('email', (supplier) => supplier.email, flex: 3),
        column('web_col_notes', (supplier) => supplier.notes,
            flex: 3, minTableWidth: 760),
      ],
      fieldsOf: (supplier) => [
        WebFormField('name', context.tr('name'), initial: supplier?.name ?? ''),
        WebFormField(
          'category',
          context.tr('supplier_category_label'),
          initial: supplier?.category ?? '',
        ),
        WebFormField(
          'phone',
          context.tr('supplier_phone_label'),
          initial: supplier?.phone ?? '',
        ),
        WebFormField(
          'email',
          context.tr('email'),
          initial: supplier?.email ?? '',
        ),
        WebFormField(
          'notes',
          context.tr('supplier_notes_label'),
          initial: supplier?.notes ?? '',
          maxLines: 3,
        ),
      ],
      validate: (values, supplier) {
        final lang = context.langCodeRead;
        final email = values['email'] ?? '';
        final name = catalogNameError(
          values['name'] ?? '',
          [
            for (final other in suppliers)
              if (other.id != supplier?.id) other.name,
          ],
          duplicateKey: 'duplicate_supplier_error',
          lang: lang,
        );
        final emailError = email.isEmpty || email == supplier?.email
            ? null
            : FormValidators.validateEmail(email, lang: lang);
        return {
          if (name != null) 'name': name,
          if (emailError != null) 'email': emailError,
        };
      },
      onSave: (values, supplier) async {
        final lang = context.langCodeRead;
        String? optional(String id) => switch (values[id]) {
              final value? when value.isNotEmpty => value,
              _ => null,
            };
        final saved = await inventory.saveSupplier(Supplier(
          id: supplier?.id ?? const Uuid().v4(),
          name: values['name'] ?? '',
          category: optional('category'),
          phone: optional('phone'),
          email: optional('email'),
          notes: optional('notes'),
          restaurantId: restaurantId,
        ));
        return AppStrings.translate(
            lang, 'supplier_saved_msg', {'name': saved.name});
      },
      onDelete: (supplier) =>
          inventory.deleteSupplier(supplier.id, restaurantId),
    );
  }
}
