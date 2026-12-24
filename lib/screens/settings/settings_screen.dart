import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/theme_provider.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/session.dart';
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
    final canManageStructure = selectedRestaurant != null && appConfig.canManageRestaurant(restaurantId);
    final canManageStaff = selectedRestaurant != null && appConfig.canManageStaff(restaurantId);
    final effectiveRole = selectedRestaurant != null ? appConfig.roleForRestaurant(restaurantId) : user?.role;
    final roleLabel = effectiveRole?.name;

    final displayName = user?.name?.trim().isNotEmpty == true
        ? user!.name!
        : (user?.email ?? context.tr('role_user'));
    final initial = displayName.trim().isNotEmpty
        ? displayName.trim()[0].toUpperCase()
        : 'U';

    final embedded = WebShellScope.isEmbedded(context);

    if (embedded) {
      final inv = Provider.of<InventoryManagementProvider>(context);
      final cat = Provider.of<ProductCatalogProvider>(context);
      final hasStructure = selectedRestaurant != null && canManageStructure;
      final hasStaff = selectedRestaurant != null && canManageStaff;
      final memberCount = selectedRestaurant?.assignedUsers.length ?? 0;
      final coldCount = inv.locations.where((l) => l.isColdStorage).length;

      final structureCard = hasStructure
          ? _buildStructureCard(
              context,
              selectedRestaurant.name,
              locationsCount: inv.locations.length,
              categoriesCount: cat.categories.length,
              suppliersCount: inv.suppliers.length,
            )
          : null;

      final venueTeamCard = hasStaff
          ? _buildVenueTeamCard(
              context,
              memberCount: memberCount,
            )
          : null;

      final prefsCard =
          _buildPreferencesCard(context, appConfig, themeProvider, lang);

      final accountCard = _buildAccountCard(
          context, appConfig, user, displayName, initial, roleLabel);

      final statusCard = _buildSystemSummaryCard(
        context,
        venueName: selectedRestaurant?.name,
        itemsCount: inv.inventoryItems.length,
        coldCount: coldCount,
      );

      final col1 = structureCard;
      final col2 = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (venueTeamCard != null) ...[
            venueTeamCard,
            const SizedBox(height: WebColors.gap),
          ],
          prefsCard,
        ],
      );
      final col3 = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          accountCard,
          const SizedBox(height: WebColors.gap),
          statusCard,
        ],
      );

      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WebPageHeader(
              eyebrow: selectedRestaurant?.name,
              title: context.tr('settings'),
              subtitle: context.tr('web_settings_subtitle'),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  return SingleChildScrollView(
                    padding: WebColors.pagePadding,
                    child: w >= 980 && col1 != null
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: col1),
                              const SizedBox(width: WebColors.gap),
                              Expanded(child: col2),
                              const SizedBox(width: WebColors.gap),
                              Expanded(child: col3),
                            ],
                          )
                        : w >= 680
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (col1 != null) ...[
                                          col1,
                                          const SizedBox(height: WebColors.gap),
                                        ],
                                        col2,
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: WebColors.gap),
                                  Expanded(child: col3),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (col1 != null) ...[
                                    col1,
                                    const SizedBox(height: WebColors.gap),
                                  ],
                                  col2,
                                  const SizedBox(height: WebColors.gap),
                                  col3,
                                ],
                              ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    }

    // Versión Móvil Estándar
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
                  title: Text(context.tr('locations'), style: const TextStyle(fontWeight: FontWeight.w600)),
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
                  title: Text(context.tr('categories'), style: const TextStyle(fontWeight: FontWeight.w600)),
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
                  title: Text(context.tr('suppliers'), style: const TextStyle(fontWeight: FontWeight.w600)),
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
                  title: Text(context.tr('csv_import'), style: const TextStyle(fontWeight: FontWeight.w600)),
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
                  title: Text(context.tr('restaurant_data'), style: const TextStyle(fontWeight: FontWeight.w600)),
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
                  title: Text(context.tr('staff_mgmt'), style: const TextStyle(fontWeight: FontWeight.w600)),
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
                value: HospitalityPresets.stations.contains(appConfig.preferredStation)
                    ? appConfig.preferredStation
                    : null,
                decoration: InputDecoration(
                  labelText: context.tr('preferred_station'),
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(context.tr('all_stations'))),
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
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary.withValues(alpha: 0.12),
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
                  onTap: () => _showChangePasswordDialog(context, appConfig),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.logout_rounded, color: theme.colorScheme.error),
                  title: Text(
                    context.tr('exit'),
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () => _confirmLogout(context),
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

  // ===================== PANELES WEB COMPACTOS =====================

  Widget _buildStructureCard(
    BuildContext context,
    String venueName, {
    required int locationsCount,
    required int categoriesCount,
    required int suppliersCount,
  }) {
    return WebHoverCard(
      padding: WebColors.cardPadding,
      lift: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.storefront_rounded,
                  size: 16, color: WebPalette.primary(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  venueName.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: webSans(
                    context,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.primary(context),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 4),
          _WebActionRow(
            icon: Icons.kitchen_outlined,
            title: context.tr('locations'),
            subtitle: context.tr('locations_subtitle'),
            count: locationsCount,
            onTap: () => Navigator.pushNamed(context, '/locations'),
          ),
          _WebActionRow(
            icon: Icons.category_outlined,
            title: context.tr('categories'),
            subtitle: context.tr('categories_subtitle'),
            count: categoriesCount,
            onTap: () => Navigator.pushNamed(context, '/categories'),
          ),
          _WebActionRow(
            icon: Icons.local_shipping_outlined,
            title: context.tr('suppliers'),
            subtitle: context.tr('suppliers_subtitle'),
            count: suppliersCount,
            onTap: () => Navigator.pushNamed(context, '/suppliers'),
          ),
          _WebActionRow(
            icon: Icons.upload_file_outlined,
            title: context.tr('csv_import'),
            subtitle: context.tr('csv_import_subtitle'),
            onTap: () => Navigator.pushNamed(context, '/csv_import'),
          ),
        ],
      ),
    );
  }

  Widget _buildVenueTeamCard(
    BuildContext context, {
    required int memberCount,
  }) {
    return WebHoverCard(
      padding: WebColors.cardPadding,
      lift: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.groups_rounded,
                  size: 16, color: WebPalette.primary(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr('staff_mgmt').toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: webSans(
                    context,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.primary(context),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 4),
          _WebActionRow(
            icon: Icons.storefront_outlined,
            title: context.tr('restaurant_data'),
            subtitle: context.tr('restaurant_data_subtitle'),
            onTap: () => Navigator.pushNamed(context, '/restaurant_settings'),
          ),
          _WebActionRow(
            icon: Icons.groups_outlined,
            title: context.tr('staff_mgmt'),
            subtitle: context.tr('staff_subtitle'),
            count: memberCount,
            onTap: () => Navigator.pushNamed(context, '/user_management'),
          ),
        ],
      ),
    );
  }

  Widget _buildSystemSummaryCard(
    BuildContext context, {
    String? venueName,
    required int itemsCount,
    required int coldCount,
  }) {
    return WebHoverCard(
      padding: WebColors.cardPadding,
      lift: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 16, color: WebPalette.primary(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr('app_name').toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: webSans(
                    context,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.primary(context),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  WebPulseDot(color: WebPalette.success(context), size: 5),
                  const SizedBox(width: 2),
                  Text(
                    'LIVE',
                    style: webSans(
                      context,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: WebPalette.success(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildMiniStat(
                  context,
                  label: context.tr('nav_inventory'),
                  value: '$itemsCount',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMiniStat(
                  context,
                  label: context.tr('tab_haccp'),
                  value: '$coldCount',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${context.tr('version')} 1.1.0 · ${venueName ?? context.tr('hotel_and_restaurant')}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: webSans(
              context,
              fontSize: 10.5,
              color: WebPalette.muted(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStat(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: WebPalette.surface2(context),
        borderRadius: BorderRadius.circular(WebColors.radiusSm),
        border: Border.all(color: WebPalette.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: webTabular(
              webSans(
                context,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: WebPalette.title(context),
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: webSans(
              context,
              fontSize: 10.5,
              color: WebPalette.muted(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreferencesCard(
    BuildContext context,
    AppConfigProvider appConfig,
    ThemeProvider themeProvider,
    String lang,
  ) {
    return WebHoverCard(
      padding: const EdgeInsets.all(12),
      lift: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 16, color: WebPalette.primary(context)),
              const SizedBox(width: 8),
              Text(
                context.tr('language').toUpperCase(),
                style: webSans(
                  context,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: WebPalette.primary(context),
                  letterSpacing: 0.05,
                ),
              ),
              const Spacer(),
              Consumer<LocaleProvider>(
                builder: (context, localeProvider, _) => Wrap(
                  spacing: 4,
                  children: [
                    for (final code in AppStrings.supportedCodes)
                      InkWell(
                        onTap: () => localeProvider.setLanguage(code),
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: localeProvider.languageCode == code
                                ? WebPalette.primary(context)
                                : WebPalette.surface2(context),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            code.toUpperCase(),
                            style: webSans(
                              context,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: localeProvider.languageCode == code
                                  ? WebPalette.onPrimary(context)
                                  : WebPalette.muted(context),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('preferred_station'),
                      style: webSans(context, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      context.tr('my_station_subtitle'),
                      style: webSans(context, fontSize: 10, color: WebPalette.muted(context)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  value: HospitalityPresets.stations.contains(appConfig.preferredStation)
                      ? appConfig.preferredStation
                      : null,
                  style: webSans(context, fontSize: 12, color: WebPalette.ink(context)),
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(WebColors.radiusSm)),
                    isDense: true,
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        context.tr('all_stations'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    ...HospitalityPresets.stations.map(
                      (s) => DropdownMenuItem<String?>(
                        value: s,
                        child: Text(
                          HospitalityPresets.stationLabel(s, lang),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) => appConfig.setPreferredStation(v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('appearance'),
                      style: webSans(context, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      context.tr('appearance_subtitle'),
                      style: webSans(context, fontSize: 10, color: WebPalette.muted(context)),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 28,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
                    textStyle: WidgetStatePropertyAll(webSans(context, fontSize: 10, fontWeight: FontWeight.w600)),
                  ),
                  segments: [
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.light,
                      label: Text(context.tr('theme_light')),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.dark,
                      label: Text(context.tr('theme_dark')),
                    ),
                  ],
                  selected: {
                    themeProvider.themeMode == ThemeMode.dark ? ThemeMode.dark : ThemeMode.light,
                  },
                  onSelectionChanged: (Set<ThemeMode> newSelection) {
                    themeProvider.setThemeMode(newSelection.first);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAccountCard(
    BuildContext context,
    AppConfigProvider appConfig,
    dynamic user,
    String displayName,
    String initial,
    String? roleLabel,
  ) {
    return WebHoverCard(
      padding: const EdgeInsets.all(12),
      lift: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: WebPalette.primary(context).withValues(alpha: 0.15),
                child: Text(
                  initial,
                  style: webSans(
                    context,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.primary(context),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: webSans(context, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    if (user?.email != null)
                      Text(
                        user!.email!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: webSans(context, fontSize: 10.5, color: WebPalette.muted(context)),
                      ),
                  ],
                ),
              ),
              if (roleLabel != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: WebPalette.primary(context).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    roleLabel.toUpperCase(),
                    style: webSans(
                      context,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: WebPalette.primary(context),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 6),
          Row(
            children: [
              TextButton.icon(
                icon: const Icon(Icons.lock_reset_rounded, size: 14),
                label: Text(context.tr('change_password'), style: const TextStyle(fontSize: 11)),
                onPressed: () => _showChangePasswordDialog(context, appConfig),
              ),
              const Spacer(),
              TextButton.icon(
                icon: Icon(Icons.logout_rounded, size: 14, color: WebPalette.danger(context)),
                label: Text(
                  context.tr('exit'),
                  style: TextStyle(fontSize: 11, color: WebPalette.danger(context)),
                ),
                onPressed: () => _confirmLogout(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showChangePasswordDialog(BuildContext context, AppConfigProvider appConfig) {
    final email = appConfig.currentUser?.email ?? '';
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(dialogCtx.tr('change_password')),
        content: Text(
          'Se enviará un enlace para restablecer tu contraseña a:\n\n$email',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(dialogCtx.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                final auth = Provider.of<AuthService>(context, listen: false);
                await auth.sendPasswordResetEmail(email);
                if (!dialogCtx.mounted) return;
                Navigator.pop(dialogCtx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(context.tr('reset_email_sent'))),
                );
              } catch (e) {
                if (!dialogCtx.mounted) return;
                Navigator.pop(dialogCtx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(e.toString())),
                );
              }
            },
            child: Text(dialogCtx.tr('send')),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(dialogCtx.tr('logout_confirm_title')),
        content: Text(dialogCtx.tr('logout_confirm_message')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogCtx, false), child: Text(dialogCtx.tr('cancel'))),
          ElevatedButton(onPressed: () => Navigator.pop(dialogCtx, true), child: Text(dialogCtx.tr('exit'))),
        ],
      ),
    );
    if (confirm != true) return;
    if (!context.mounted) return;
    await closeSession(context);
  }
}

class _WebActionRow extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final int? count;
  final VoidCallback onTap;

  const _WebActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.count,
    required this.onTap,
  });

  @override
  State<_WebActionRow> createState() => _WebActionRowState();
}

class _WebActionRowState extends State<_WebActionRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: _hover ? WebPalette.surface2(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(WebColors.radiusXs),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 16, color: WebPalette.primary(context)),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: webSans(
                        context,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: WebPalette.title(context),
                      ),
                    ),
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: webSans(
                        context,
                        fontSize: 10.5,
                        color: WebPalette.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.count != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: WebPalette.primarySoft(context),
                    borderRadius: BorderRadius.circular(WebColors.radiusXs),
                  ),
                  child: Text(
                    '${widget.count}',
                    style: webTabular(
                      webSans(
                        context,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: WebPalette.primaryInk(context),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded,
                  size: 16, color: WebPalette.muted(context)),
            ],
          ),
        ),
      ),
    );
  }
}
