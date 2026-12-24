import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/area.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_settings_form.dart';
import 'package:mi_despensa_app/screens/web/web_settings_list.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/utils/catalog_rules.dart';
import 'package:mi_despensa_app/widgets/area_actions.dart';
import 'package:provider/provider.dart';

/// Áreas del local que retiran stock.
class WebSettingsAreas extends StatelessWidget {
  static const _texts = WebSettingsTexts(
    title: 'areas_title',
    add: 'new_area_title',
    edit: 'edit_area_title',
    deleteTitle: 'delete_area_title',
    deleteMessage: 'delete_area_msg',
    deleted: 'area_deleted_msg',
    emptyTitle: 'no_areas_title',
    emptyMessage: 'no_areas_msg',
  );

  final String restaurantId;
  final WebFormController form;

  const WebSettingsAreas({
    super.key,
    required this.restaurantId,
    required this.form,
  });

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryManagementProvider>();
    final areas = inventory.areas;
    return WebSettingsList<Area>(
      restaurantId: restaurantId,
      form: form,
      texts: _texts,
      rows: areas,
      idOf: (area) => area.id,
      nameOf: (area) => area.name,
      searchIn: (_) => const [],
      columns: const [],
      toolbar: [
        WebButton(
          dense: true,
          icon: Icons.auto_awesome_outlined,
          label: context.tr('add_suggested_areas_btn'),
          onPressed: () => AreaActions(restaurantId).addSuggested(context),
        ),
      ],
      fieldsOf: (area) => [
        WebFormField(
          'name',
          context.tr('name'),
          initial: area?.name ?? '',
          hint: context.tr('area_name_hint'),
        ),
      ],
      validate: (values, area) {
        final error = catalogNameError(
          values['name'] ?? '',
          [
            for (final other in areas)
              if (other.id != area?.id) other.name,
          ],
          duplicateKey: 'duplicate_area_error',
          lang: context.langCodeRead,
        );
        return {if (error != null) 'name': error};
      },
      onSave: (values, area) async {
        final lang = context.langCodeRead;
        final name = values['name'] ?? '';
        await inventory.saveArea(restaurantId, name, id: area?.id);
        return AppStrings.translate(lang, 'area_saved_msg', {'name': name});
      },
      onDelete: (area) => inventory.deleteArea(restaurantId, area.id),
    );
  }
}
