import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/providers/theme_provider.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final appConfig = Provider.of<AppConfigProvider>(context);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final user = appConfig.currentUser;
    final selectedRestaurant = appConfig.selectedRestaurant;
    final restaurantId = selectedRestaurant?.id ?? '';
    final lang = context.langCode;

    final canManageStructure = selectedRestaurant != null &&
        appConfig.canManageRestaurant(restaurantId);
    final canManageStaff =
        selectedRestaurant != null && appConfig.canManageStaff(restaurantId);
    final effectiveRole = selectedRestaurant != null
        ? appConfig.roleForRestaurant(restaurantId)
        : user?.role;

    final displayName = user?.name?.trim().isNotEmpty == true
        ? user!.name!
        : (user?.email ?? context.tr('role_user'));
    final initial = displayName.trim().isNotEmpty
        ? displayName.trim()[0].toUpperCase()
        : 'U';

    final embedded = WebShellScope.isEmbedded(context);

    final sections = <Widget>[
      if (canManageStructure || canManageStaff) ...[
        SectionHeader(
          title: selectedRestaurant.name,
          subtitle: context.tr('venue_section_subtitle'),
        ),
        if (canManageStructure) ...[
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const TintedIcon(icon: Icons.kitchen_outlined),
              title: Text(
                context.tr('locations'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(context.tr('locations_subtitle')),
              trailing: Icon(Icons.chevron_right_rounded, color: muted),
              onTap: () => Navigator.pushNamed(context, '/locations'),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const TintedIcon(icon: Icons.category_outlined),
              title: Text(
                context.tr('categories'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(context.tr('categories_subtitle')),
              trailing: Icon(Icons.chevron_right_rounded, color: muted),
              onTap: () => Navigator.pushNamed(context, '/categories'),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const TintedIcon(icon: Icons.local_shipping_outlined),
              title: Text(
                context.tr('suppliers'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(context.tr('suppliers_subtitle')),
              trailing: Icon(Icons.chevron_right_rounded, color: muted),
              onTap: () => Navigator.pushNamed(context, '/suppliers'),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const TintedIcon(icon: Icons.upload_file_outlined),
              title: Text(
                context.tr('csv_import'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(context.tr('csv_import_subtitle')),
              trailing: Icon(Icons.chevron_right_rounded, color: muted),
              onTap: () => Navigator.pushNamed(context, '/csv_import'),
            ),
          ),
          if (canManageStaff) const SizedBox(height: 10),
        ],
        if (canManageStaff) ...[
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const TintedIcon(icon: Icons.storefront_outlined),
              title: Text(
                context.tr('restaurant_data'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(context.tr('restaurant_data_subtitle')),
              trailing: Icon(Icons.chevron_right_rounded, color: muted),
              onTap: () => Navigator.pushNamed(context, '/restaurant_settings'),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const TintedIcon(icon: Icons.groups_outlined),
              title: Text(
                context.tr('staff_mgmt'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(context.tr('staff_subtitle')),
              trailing: Icon(Icons.chevron_right_rounded, color: muted),
              onTap: () => Navigator.pushNamed(context, '/user_management'),
            ),
          ),
        ],
        const SizedBox(height: 20),
      ],
      SectionHeader(
        title: context.tr('language'),
        subtitle: context.tr('language_subtitle'),
      ),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Consumer<LocaleProvider>(
            builder: (context, localeProvider, _) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final code in AppStrings.supportedCodes)
                  ChoiceChip(
                    label: Text(code.toUpperCase()),
                    selected: localeProvider.languageCode == code,
                    onSelected: (_) => localeProvider.setLanguage(code),
                  ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      SectionHeader(
        title: context.tr('my_station_title'),
        subtitle: context.tr('my_station_subtitle'),
      ),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: DropdownButtonFormField<String?>(
            value:
                HospitalityPresets.stations.contains(appConfig.preferredStation)
                    ? appConfig.preferredStation
                    : null,
            decoration: InputDecoration(
              labelText: context.tr('preferred_station'),
              prefixIcon: const Icon(Icons.badge_outlined),
            ),
            items: [
              DropdownMenuItem<String?>(
                  value: null, child: Text(context.tr('all_stations'))),
              ...HospitalityPresets.stations.map(
                (s) => DropdownMenuItem<String?>(
                    value: s,
                    child: Text(HospitalityPresets.stationLabel(s, lang))),
              ),
            ],
            onChanged: (v) => appConfig.setPreferredStation(v),
          ),
        ),
      ),
      const SizedBox(height: 20),
      SectionHeader(
        title: context.tr('appearance'),
        subtitle: context.tr('appearance_subtitle'),
      ),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  icon: const Icon(Icons.brightness_auto_outlined, size: 18),
                  label: Text(context.tr('theme_system')),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  icon: const Icon(Icons.light_mode_outlined, size: 18),
                  label: Text(context.tr('theme_light')),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  icon: const Icon(Icons.dark_mode_outlined, size: 18),
                  label: Text(context.tr('theme_dark')),
                ),
              ],
              selected: {themeProvider.themeMode},
              onSelectionChanged: (Set<ThemeMode> newSelection) {
                themeProvider.setThemeMode(newSelection.first);
              },
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      SectionHeader(title: context.tr('account')),
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      initial,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          user?.email ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                        const SizedBox(height: 7),
                        StatusPill(
                          label: AppStrings.roleLabel(lang, effectiveRole),
                          color: theme.colorScheme.primary,
                          icon: Icons.shield_outlined,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.07),
            ),
            ListTile(
              leading: const TintedIcon(
                icon: Icons.logout_rounded,
                color: AppColors.danger,
              ),
              title: Text(
                context.tr('logout'),
                style: const TextStyle(
                  color: AppColors.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
              trailing: Icon(Icons.chevron_right_rounded, color: muted),
              onTap: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (dialogCtx) => AlertDialog(
                    title: Text(dialogCtx.tr('logout_confirm_title')),
                    content: Text(dialogCtx.tr('logout_confirm_message')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogCtx, false),
                        child: Text(dialogCtx.tr('cancel')),
                      ),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(dialogCtx, true),
                        child: Text(dialogCtx.tr('exit')),
                      ),
                    ],
                  ),
                );

                if (confirm == true) {
                  if (context.mounted) {
                    Provider.of<InventoryManagementProvider>(context,
                            listen: false)
                        .clear();
                    Provider.of<ProductCatalogProvider>(context, listen: false)
                        .clear();
                    Provider.of<ReportingProvider>(context, listen: false)
                        .clearReports();
                  }
                  await appConfig.logout();
                  if (context.mounted) {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  }
                }
              },
            ),
          ],
        ),
      ),
      const SizedBox(height: 26),
      Center(
        child: Column(
          children: [
            Icon(Icons.restaurant_menu_rounded, size: 18, color: muted),
            const SizedBox(height: 6),
            Text(
              context.tr('version_footer'),
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ),
      ),
    ];

    if (embedded) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            WebPageHeader(
              title: context.tr('settings'),
              subtitle: context.tr('web_settings_subtitle'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 32),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: sections,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('settings')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: sections,
      ),
    );
  }
}
