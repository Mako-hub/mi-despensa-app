import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/area_actions.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

/// Áreas del local que retiran stock, en Android.
class AreasScreen extends StatelessWidget {
  const AreasScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfigProvider>();
    final areas = context.watch<InventoryManagementProvider>().areas;
    final id = config.selectedRestaurant?.id;
    final canManage = id != null && config.canManageRestaurant(id);
    final actions = AreaActions(id ?? '');
    final suggested = OutlinedButton.icon(
      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
      label: Text(context.tr('add_suggested_areas_btn')),
      onPressed: () => actions.addSuggested(context),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('areas_title')),
        actions: [
          if (canManage)
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: context.tr('new_area_title'),
              onPressed: () => actions.edit(context),
            ),
        ],
      ),
      body: areas.isEmpty
          ? EmptyState(
              icon: Icons.move_down_rounded,
              title: context.tr('no_areas_title'),
              message: context.tr('no_areas_msg'),
              action: canManage ? suggested : null,
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final area in areas)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text(area.name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      onTap:
                          canManage ? () => actions.edit(context, area) : null,
                      trailing: canManage
                          ? IconButton(
                              icon: const Icon(Icons.delete_outline_rounded,
                                  color: AppColors.danger),
                              tooltip: context.tr('delete'),
                              onPressed: () => actions.delete(context, area),
                            )
                          : null,
                    ),
                  ),
                if (canManage) suggested,
              ],
            ),
    );
  }
}
