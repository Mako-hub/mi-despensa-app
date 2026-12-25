import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/theme_provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/widgets/account_dialogs.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final user = appConfig.currentUser;
    final selectedRestaurant = appConfig.selectedRestaurant;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final lang = context.langCode;

    final restaurantId = selectedRestaurant?.id ?? "";
    final canManageStructure = selectedRestaurant != null &&
        appConfig.canManageRestaurant(restaurantId);
    final canManageStaff =
        selectedRestaurant != null && appConfig.canManageStaff(restaurantId);
    final effectiveRole = selectedRestaurant != null
        ? appConfig.roleForRestaurant(restaurantId)
        : user?.role;
    final roleLabel = effectiveRole?.name;

    final displayName = user?.name?.trim().isNotEmpty == true
        ? user!.name!
        : (user?.email ?? context.tr('role_user'));
    final initial = displayName.trim().isNotEmpty
        ? displayName.trim()[0].toUpperCase()
        : 'U';

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('settings')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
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
                  title: Text(context.tr('locations'),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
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
                  title: Text(context.tr('categories'),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(context.tr('categories_subtitle')),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => Navigator.pushNamed(context, '/categories'),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading:
                      const TintedIcon(icon: Icons.local_shipping_outlined),
                  title: Text(context.tr('suppliers'),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(context.tr('suppliers_subtitle')),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => Navigator.pushNamed(context, '/suppliers'),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const TintedIcon(icon: Icons.move_down_rounded),
                  title: Text(context.tr('areas_title'),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(context.tr('areas_subtitle')),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => Navigator.pushNamed(context, '/areas'),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const TintedIcon(icon: Icons.upload_file_outlined),
                  title: Text(context.tr('csv_import'),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(context.tr('csv_import_subtitle')),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => Navigator.pushNamed(context, '/csv_import'),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const TintedIcon(icon: Icons.groups_outlined),
                  title: Text(context.tr('staff_mgmt'),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(context.tr('staff_subtitle')),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => Navigator.pushNamed(context, '/user_management'),
                ),
              ),
              if (canManageStaff) const SizedBox(height: 10),
            ],
            if (canManageStaff) ...[
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const TintedIcon(icon: Icons.storefront_outlined),
                  title: Text(context.tr('restaurant_data'),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(context.tr('restaurant_data_subtitle')),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () =>
                      Navigator.pushNamed(context, '/restaurant_settings'),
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
                value: HospitalityPresets.stations
                        .contains(appConfig.preferredStation)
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
                      child: Text(HospitalityPresets.stationLabel(s, lang)),
                    ),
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
                      icon:
                          const Icon(Icons.brightness_auto_outlined, size: 18),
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
                          color:
                              theme.colorScheme.primary.withValues(alpha: 0.12),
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
                            if (user?.email != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                user!.email!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ],
                            if (roleLabel != null) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  roleLabel.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.lock_reset_rounded),
                  title: Text(context.tr('change_password')),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => confirmPasswordReset(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.logout_rounded,
                      color: theme.colorScheme.error),
                  title: Text(
                    context.tr('exit'),
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () => confirmLogout(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Center(
            child: Column(
              children: [
                Text(
                  context.tr('app_name'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: muted,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${context.tr('version')} 1.1.0 · ${context.tr('hotel_and_restaurant')}',
                  style: TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
