import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/web/web_settings_form.dart';
import 'package:mi_despensa_app/screens/web/web_settings_list.dart';
import 'package:mi_despensa_app/utils/catalog_rules.dart';
import 'package:mi_despensa_app/utils/item_group.dart';
import 'package:provider/provider.dart';

/// Categorías con las que se clasifican los productos.
class WebSettingsCategories extends StatelessWidget {
  static const _texts = WebSettingsTexts(
    title: 'categories',
    add: 'new_category_title',
    edit: 'edit_category_title',
    deleteTitle: 'delete_category_title',
    deleteMessage: 'delete_category_msg',
    deleted: 'category_deleted_msg',
    emptyTitle: 'no_categories_title',
    emptyMessage: 'no_categories_msg',
  );

  final String restaurantId;
  final WebFormController form;
  final bool loading;

  const WebSettingsCategories({
    super.key,
    required this.restaurantId,
    required this.form,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<ProductCatalogProvider>();
    final user = context.watch<AppConfigProvider>().currentUser;
    final categories = catalog.categories;
    return WebSettingsList<ProductCategory>(
      restaurantId: restaurantId,
      form: form,
      group: ItemGroup.category,
      texts: _texts,
      rows: categories,
      idOf: (category) => category.id,
      nameOf: (category) => category.name,
      searchIn: (_) => const [],
      columns: const [],
      loading: loading || catalog.isLoading,
      error: catalog.error,
      fieldsOf: (category) => [
        WebFormField(
          'name',
          context.tr('name'),
          initial: category?.name ?? '',
          hint: context.tr('category_name_hint'),
        ),
      ],
      validate: (values, category) {
        final error = catalogNameError(
          values['name'] ?? '',
          [
            for (final other in categories)
              if (other.id != category?.id) other.name,
          ],
          duplicateKey: 'duplicate_category_error',
          lang: context.langCodeRead,
        );
        return {if (error != null) 'name': error};
      },
      onSave: (values, category) async {
        final lang = context.langCodeRead;
        final name = values['name'] ?? '';
        if (category == null) {
          await catalog.addCategory(
            name,
            restaurantId,
            null,
            userEmail: user?.email,
            userId: user?.uid,
          );
        } else {
          await catalog.updateCategory(
            ProductCategory(
              id: category.id,
              name: name,
              description: category.description,
              parentCategoryId: category.parentCategoryId,
              restaurantId: category.restaurantId,
            ),
            restaurantId,
            userEmail: user?.email,
            userId: user?.uid,
          );
        }
        return AppStrings.translate(lang, 'category_saved_msg', {'name': name});
      },
      onDelete: (category) => catalog.deleteCategory(
        category.id,
        restaurantId,
        userEmail: user?.email,
        userId: user?.uid,
      ),
    );
  }
}
