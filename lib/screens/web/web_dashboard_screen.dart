import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/theme_provider.dart';
import 'package:mi_despensa_app/screens/inventory/inventory_list_screen.dart';
import 'package:mi_despensa_app/screens/menus/weekly_menus_screen.dart';
import 'package:mi_despensa_app/screens/reports/executive_dashboard_screen.dart';
import 'package:mi_despensa_app/screens/web/web_company_screen.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_screen.dart';
import 'package:mi_despensa_app/screens/web/web_monthly_closure_screen.dart';
import 'package:mi_despensa_app/screens/web/web_operations_screen.dart';
import 'package:mi_despensa_app/screens/web/web_purchases_screen.dart';
import 'package:mi_despensa_app/screens/web/web_reports_screen.dart';
import 'package:mi_despensa_app/screens/web/web_settings_form.dart';
import 'package:mi_despensa_app/screens/web/web_settings_screen.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/screens/web/web_venue_menu.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/account_dialogs.dart';

/// Consola administrativa unificada para navegador.
class WebDashboardScreen extends StatefulWidget {
  const WebDashboardScreen({super.key});

  @override
  State<WebDashboardScreen> createState() => _WebDashboardScreenState();
}

class _WebDashboardScreenState extends State<WebDashboardScreen> {
  static const _inventoryIndex = 1;

  int _selectedIndex = 0;
  InventoryQuery _inventoryQuery = const InventoryQuery();

  /// La ficha abierta en Ajustes, para no perder cambios al irse.
  final _settingsForm = WebFormController();
  String? _watchedRestaurantId;

  void _ensureLiveSync(String restaurantId) {
    if (restaurantId.isEmpty || _watchedRestaurantId == restaurantId) return;
    _watchedRestaurantId = restaurantId;
    // Los filtros guardan ids del local anterior.
    _inventoryQuery = const InventoryQuery();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final inv =
          Provider.of<InventoryManagementProvider>(context, listen: false);
      final cat = Provider.of<ProductCatalogProvider>(context, listen: false);
      inv.startWatchingInventory(restaurantId,
          withCosts: context.read<AppConfigProvider>().canSeeCosts);
      inv.loadLocationsForRestaurant(restaurantId);
      inv.loadSuppliers(restaurantId);
      cat.loadCategories(restaurantId);
    });
  }

  /// Abre una sección; [query] es el filtro con el que se abre Inventario.
  Future<void> _go(
    int index, [
    InventoryQuery query = const InventoryQuery(),
  ]) async {
    if (index != _selectedIndex &&
        (!await _settingsForm.canLeave(context) || !mounted)) {
      return;
    }
    setState(() {
      _inventoryQuery = query;
      _selectedIndex = index;
    });
  }

  /// Cambiar de local descarta la ficha abierta y el conteo sin guardar.
  Future<bool> _canLeaveVenue() => _settingsForm.canLeave(
        context,
        otherChanges: context
            .read<InventoryManagementProvider>()
            .stockCountDraft
            .isNotEmpty,
      );

  /// Desde el resumen de la empresa: entra a [venue] por su propio resumen.
  Future<void> _openVenue(Restaurant venue) async {
    final config = context.read<AppConfigProvider>();
    if (venue.id != config.selectedRestaurant?.id) {
      if (!await _canLeaveVenue() || !mounted) return;
      await config.setSelectedRestaurant(venue);
    }
    if (mounted) await _go(0);
  }

  void _openQuickSearch(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => _QuickSearchDialog(onNavigate: _go),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppConfigProvider>(
      builder: (context, appConfig, _) {
        final restaurantId = appConfig.selectedRestaurant?.id ?? '';
        final hasRestaurant = restaurantId.isNotEmpty;
        final companyId = appConfig.selectedRestaurant?.companyId;
        final adminOf = appConfig.isCompanyAdmin(companyId) ? companyId : null;
        if (hasRestaurant) {
          _ensureLiveSync(restaurantId);
        }

        final inv = Provider.of<InventoryManagementProvider>(context);
        final items86 = inv.inventoryItems
            .where((i) => i.isOutOfService86 || i.quantity <= 0)
            .length;
        final lowStock = inv.inventoryItems
            .where((i) =>
                !i.isOutOfService86 &&
                i.quantity > 0 &&
                i.quantity < i.minimumStockLevel)
            .length;
        final inMaintenance = inv.inventoryItems
            .where((i) => i.equipmentStatus == EquipmentStatus.maintenance)
            .length;
        final incoming = inv.incomingTransfers.length;
        // Los responde un gerente: al resto no le sirve el aviso.
        final requests = appConfig.canManageRestaurant(restaurantId)
            ? inv.incomingRequests.length
            : 0;
        final opsAlerts = items86 + inMaintenance + incoming + requests;

        final destinations = hasRestaurant
            ? <_WebDestination>[
                const _WebDestination(
                  label: 'nav_summary',
                  icon: Icons.space_dashboard_outlined,
                  selectedIcon: Icons.space_dashboard_rounded,
                ),
                _WebDestination(
                  label: 'nav_inventory',
                  icon: Icons.inventory_2_outlined,
                  selectedIcon: Icons.inventory_2_rounded,
                  badge: lowStock > 0 ? '$lowStock' : null,
                  badgeIsDanger: false,
                ),
                const _WebDestination(
                  label: 'nav_purchases',
                  icon: Icons.shopping_bag_outlined,
                  selectedIcon: Icons.shopping_bag_rounded,
                ),
                const _WebDestination(
                  label: 'nav_menus',
                  icon: Icons.restaurant_menu_outlined,
                  selectedIcon: Icons.restaurant_menu_rounded,
                ),
                _WebDestination(
                  label: 'operations',
                  icon: Icons.fact_check_outlined,
                  selectedIcon: Icons.fact_check_rounded,
                  badge: opsAlerts > 0 ? '$opsAlerts' : null,
                  badgeIsDanger: true,
                ),
                const _WebDestination(
                  label: 'reports',
                  icon: Icons.insights_outlined,
                  selectedIcon: Icons.insights_rounded,
                ),
                const _WebDestination(
                  label: 'monthly_closure_title',
                  icon: Icons.event,
                  selectedIcon: Icons.event,
                ),
                const _WebDestination(
                  label: 'settings',
                  icon: Icons.tune_outlined,
                  selectedIcon: Icons.tune_rounded,
                ),
                // Al final: las demás se abren por su posición.
                if (adminOf != null)
                  const _WebDestination(
                    label: 'company_label',
                    icon: Icons.apartment_outlined,
                    selectedIcon: Icons.apartment_rounded,
                  ),
              ]
            : const <_WebDestination>[
                _WebDestination(
                  label: 'nav_home',
                  icon: Icons.storefront_outlined,
                  selectedIcon: Icons.storefront_rounded,
                ),
                _WebDestination(
                  label: 'settings',
                  icon: Icons.tune_outlined,
                  selectedIcon: Icons.tune_rounded,
                ),
              ];

        if (_selectedIndex >= destinations.length) _selectedIndex = 0;
        final safeIndex = _selectedIndex;

        final pages = hasRestaurant
            ? <Widget>[
                ExecutiveDashboardScreen(
                  key: ValueKey('summary_$restaurantId'),
                  restaurantId: restaurantId,
                ),
                WebInventoryScreen(
                  key: ValueKey('inventory_$restaurantId'),
                  restaurantId: restaurantId,
                  initialQuery: _inventoryQuery,
                ),
                WebPurchasesScreen(
                  key: ValueKey('purchases_$restaurantId'),
                  restaurantId: restaurantId,
                ),
                const WeeklyMenusScreen(),
                WebOperationsScreen(
                  key: ValueKey('operations_$restaurantId'),
                  restaurantId: restaurantId,
                ),
                WebReportsScreen(
                  key: ValueKey('reports_$restaurantId'),
                  restaurantId: restaurantId,
                ),
                WebMonthlyClosureScreen(
                  key: ValueKey('closure_$restaurantId'),
                  restaurantId: restaurantId,
                ),
                WebSettingsScreen(
                  key: ValueKey('settings_$restaurantId'),
                  form: _settingsForm,
                ),
                if (adminOf != null)
                  WebCompanyScreen(
                    key: ValueKey('company_$adminOf'),
                    companyId: adminOf,
                    onOpenVenue: _openVenue,
                  ),
              ]
            : <Widget>[
                const InventoryListScreen(),
                WebSettingsScreen(form: _settingsForm),
              ];

        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
                _openQuickSearch(context),
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
                _openQuickSearch(context),
          },
          child: Focus(
            autofocus: true,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 900;
                final extended = constraints.maxWidth >= 1120;

                final content = AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    alignment: Alignment.topLeft,
                    children: [
                      ...previousChildren,
                      if (currentChild != null) currentChild,
                    ],
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(
                        'web_page_${destinations[safeIndex].label}_$safeIndex'),
                    child: pages[safeIndex],
                  ),
                );

                final wrappedContent = WebShellScope(
                  onNavigate: (index) {
                    if (index >= 0 && index < destinations.length) {
                      _go(index);
                    }
                  },
                  onOpenInventory: hasRestaurant
                      ? (query) => _go(_inventoryIndex, query)
                      : null,
                  child: content,
                );

                if (compact) {
                  return Scaffold(
                    body: Column(
                      children: [
                        _WebTopbar(
                          appConfig: appConfig,
                          compact: true,
                          items86: items86,
                          lowStock: lowStock,
                          inMaintenance: inMaintenance,
                          incoming: incoming,
                          requests: requests,
                          onLogout: () => confirmLogout(context),
                          onOpenSearch: () => _openQuickSearch(context),
                          onNavigate: _go,
                          canLeaveVenue: _canLeaveVenue,
                        ),
                        Expanded(child: wrappedContent),
                      ],
                    ),
                    bottomNavigationBar: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: WebPalette.border(context)),
                        ),
                      ),
                      child: NavigationBar(
                        height: 62,
                        elevation: 0,
                        backgroundColor: WebPalette.surface(context),
                        indicatorColor: WebPalette.primarySoft(context),
                        labelBehavior:
                            NavigationDestinationLabelBehavior.onlyShowSelected,
                        selectedIndex: safeIndex,
                        onDestinationSelected: _go,
                        destinations: [
                          for (final destination in destinations)
                            NavigationDestination(
                              icon: Icon(destination.icon),
                              selectedIcon: Icon(
                                destination.selectedIcon,
                                color: WebPalette.primaryInk(context),
                              ),
                              label: context.tr(destination.label),
                            ),
                        ],
                      ),
                    ),
                  );
                }

                return Scaffold(
                  body: Row(
                    children: [
                      _WebSidebar(
                        extended: extended,
                        destinations: destinations,
                        selectedIndex: safeIndex,
                        onSelect: _go,
                        appConfig: appConfig,
                        onLogout: () => confirmLogout(context),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            _WebTopbar(
                              appConfig: appConfig,
                              items86: items86,
                              lowStock: lowStock,
                              inMaintenance: inMaintenance,
                              incoming: incoming,
                              requests: requests,
                              onLogout: () => confirmLogout(context),
                              onOpenSearch: () => _openQuickSearch(context),
                              onNavigate: _go,
                              canLeaveVenue: _canLeaveVenue,
                            ),
                            Expanded(child: wrappedContent),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _WebDestination {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String? badge;
  final bool badgeIsDanger;

  const _WebDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.badge,
    this.badgeIsDanger = false,
  });
}

class _WebSidebar extends StatelessWidget {
  final bool extended;
  final List<_WebDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final AppConfigProvider appConfig;
  final VoidCallback onLogout;

  const _WebSidebar({
    required this.extended,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelect,
    required this.appConfig,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = WebPalette.border(context);
    return Container(
      width:
          extended ? WebColors.sidebarWidth : WebColors.sidebarCollapsedWidth,
      decoration: BoxDecoration(
        color: WebPalette.sidebarBg(context),
        border: Border(right: BorderSide(color: borderColor, width: 1)),
      ),
      child: Column(
        children: [
          // Header exactamente 52px + mismo borde inferior que la topbar.
          Container(
            height: WebColors.brandHeight,
            padding: EdgeInsets.symmetric(horizontal: extended ? 12 : 0),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: borderColor, width: 1)),
            ),
            child: extended
                ? _buildExtendedBrand(context)
                : Center(child: _buildBrandIcon(context)),
          ),
          if (extended)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.025),
                border: Border(
                  bottom: BorderSide(color: WebPalette.sidebarBorder(context)),
                ),
              ),
              child: Text(
                context.tr('web_nav_workspace').toUpperCase(),
                style: webSans(
                  context,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: WebPalette.sidebarMuted(context),
                  letterSpacing: 0.9,
                ),
              ),
            ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (var i = 0; i < destinations.length; i++)
                  _SidebarItem(
                    label: context.tr(destinations[i].label),
                    icon: destinations[i].icon,
                    selectedIcon: destinations[i].selectedIcon,
                    selected: i == selectedIndex,
                    extended: extended,
                    badge: destinations[i].badge,
                    badgeIsDanger: destinations[i].badgeIsDanger,
                    onTap: () => onSelect(i),
                  ),
              ],
            ),
          ),
          _UserCard(
            appConfig: appConfig,
            extended: extended,
            onLogout: onLogout,
          ),
        ],
      ),
    );
  }

  Widget _buildBrandIcon(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(WebColors.radiusSm),
        border: Border.all(
          color: WebPalette.sidebarAccent(context).withValues(alpha: 0.35),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(WebColors.radiusSm - 1),
        child: Image.asset(
          'assets/icons/app_icon.png',
          width: 34,
          height: 34,
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  Widget _buildExtendedBrand(BuildContext context) {
    return Row(
      children: [
        _buildBrandIcon(context),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Mi Despensa',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: webSans(
                  context,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: Colors.white,
                  height: 1.15,
                ),
              ),
              Text(
                context.tr('web_console'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: webSans(
                  context,
                  fontSize: 10.5,
                  color: WebPalette.sidebarMuted(context),
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SidebarItem extends StatefulWidget {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final bool extended;
  final String? badge;
  final bool badgeIsDanger;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.extended,
    this.badge,
    this.badgeIsDanger = false,
    required this.onTap,
  });

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.selected;
    final hover = _hover && !active;
    final accent = WebPalette.sidebarAccent(context);

    final bg = active
        ? accent.withValues(alpha: 0.16)
        : hover
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.transparent;

    final fg = active
        ? Colors.white
        : hover
            ? Colors.white
            : WebPalette.sidebarInk(context).withValues(alpha: 0.72);

    final item = WebFocusable(
      onPressed: widget.onTap,
      radius: 0,
      color: WebPalette.sidebarAccent(context),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: WebColors.navItemHeight,
            decoration: BoxDecoration(
              color: bg,
              border: Border(
                bottom: BorderSide(
                  color: Colors.white.withValues(alpha: 0.045),
                ),
              ),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                if (active)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 3,
                    child: ColoredBox(color: accent),
                  ),
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.extended ? 12 : 0,
                    ),
                    child: widget.extended
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Icon(
                                active ? widget.selectedIcon : widget.icon,
                                size: 16,
                                color: active ? accent : fg,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  widget.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: webSans(
                                    context,
                                    fontSize: 12.5,
                                    fontWeight: active
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: fg,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                              if (widget.badge != null) ...[
                                const SizedBox(width: 6),
                                Container(
                                  constraints: const BoxConstraints(
                                      minWidth: 18, minHeight: 18),
                                  height: 18,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 5),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: widget.badgeIsDanger
                                        ? WebColors.darkDanger
                                            .withValues(alpha: 0.22)
                                        : accent.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(
                                        WebColors.radiusXs),
                                  ),
                                  child: Text(
                                    widget.badge!,
                                    style: webTabular(
                                      webSans(
                                        context,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: widget.badgeIsDanger
                                            ? const Color(0xFFFFB4AB)
                                            : accent,
                                        height: 1.0,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          )
                        : Center(
                            child: Icon(
                              active ? widget.selectedIcon : widget.icon,
                              size: 18,
                              color: active ? accent : fg,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return widget.extended
        ? item
        : Tooltip(
            message: widget.label,
            waitDuration: const Duration(milliseconds: 300),
            child: item,
          );
  }
}

class _UserCard extends StatelessWidget {
  final AppConfigProvider appConfig;
  final bool extended;
  final VoidCallback onLogout;

  const _UserCard({
    required this.appConfig,
    required this.extended,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final user = appConfig.currentUser;
    final email = user?.email?.trim() ?? '';
    final name = user?.name?.trim().isNotEmpty == true ? user!.name! : email;
    final displayName = name.isEmpty ? context.tr('role_user') : name;
    final initial =
        displayName.isNotEmpty ? displayName.trim()[0].toUpperCase() : 'U';
    final accent = WebPalette.sidebarAccent(context);

    if (!extended) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.025),
          border: Border(
            top: BorderSide(color: WebPalette.sidebarBorder(context)),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: displayName,
              child: CircleAvatar(
                radius: 15,
                backgroundColor: accent.withValues(alpha: 0.2),
                child: Text(
                  initial,
                  style: webSans(
                    context,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            WebIconButton(
              icon: Icons.logout_rounded,
              tooltip: context.tr('logout'),
              color: const Color(0xFFFF8A80),
              onPressed: onLogout,
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.025),
        border: Border(
          top: BorderSide(color: WebPalette.sidebarBorder(context)),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: accent.withValues(alpha: 0.2),
            child: Text(
              initial,
              style: webSans(
                context,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: webSans(
                    context,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                if (email.isNotEmpty)
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: webSans(
                      context,
                      fontSize: 10.5,
                      color: WebPalette.sidebarMuted(context),
                    ),
                  ),
              ],
            ),
          ),
          WebIconButton(
            icon: Icons.logout_rounded,
            tooltip: context.tr('logout'),
            color: const Color(0xFFFF8A80),
            onPressed: onLogout,
          ),
        ],
      ),
    );
  }
}

class _WebTopbar extends StatelessWidget {
  final AppConfigProvider appConfig;
  final bool compact;
  final int items86;
  final int lowStock;
  final int inMaintenance;
  final int incoming;
  final int requests;
  final VoidCallback onLogout;
  final VoidCallback onOpenSearch;
  final ValueChanged<int> onNavigate;
  final Future<bool> Function() canLeaveVenue;

  const _WebTopbar({
    required this.appConfig,
    this.compact = false,
    required this.items86,
    required this.lowStock,
    required this.inMaintenance,
    required this.incoming,
    required this.requests,
    required this.onLogout,
    required this.onOpenSearch,
    required this.onNavigate,
    required this.canLeaveVenue,
  });

  @override
  Widget build(BuildContext context) {
    final localeProvider = Provider.of<LocaleProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDark = WebPalette.isDark(context);
    final totalAlerts =
        items86 + lowStock + inMaintenance + incoming + requests;

    return Container(
      height: WebColors.topbarHeight,
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16),
      decoration: BoxDecoration(
        color: WebPalette.topbarBg(context),
        border: Border(
          bottom: BorderSide(color: WebPalette.border(context), width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: WebVenueMenu(compact: compact, canLeave: canLeaveVenue),
            ),
          ),
          if (!compact) ...[
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: _WebSearchTrigger(onTap: onOpenSearch),
            ),
          ] else
            WebIconButton(
              icon: Icons.search_rounded,
              tooltip: context.tr('search_hint'),
              onPressed: onOpenSearch,
            ),
          const SizedBox(width: 8),
          _WebLangChip(localeProvider: localeProvider),
          const SizedBox(width: 4),
          WebIconButton(
            icon: isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            tooltip: context.tr(isDark ? 'theme_light' : 'theme_dark'),
            onPressed: () => themeProvider.toggleTheme(!isDark),
          ),
          const SizedBox(width: 2),
          _WebNotificationMenu(
            totalAlerts: totalAlerts,
            items86: items86,
            lowStock: lowStock,
            inMaintenance: inMaintenance,
            incoming: incoming,
            requests: requests,
            onNavigate: onNavigate,
          ),
          const SizedBox(width: 6),
          _WebAvatar(appConfig: appConfig, onLogout: onLogout),
        ],
      ),
    );
  }
}

class _WebSearchTrigger extends StatefulWidget {
  final VoidCallback onTap;

  const _WebSearchTrigger({required this.onTap});

  @override
  State<_WebSearchTrigger> createState() => _WebSearchTriggerState();
}

class _WebSearchTriggerState extends State<_WebSearchTrigger> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return WebFocusable(
      onPressed: widget.onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: WebColors.controlHeight,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: WebPalette.surface(context),
              borderRadius: BorderRadius.circular(WebColors.radiusSm),
              border: Border.all(
                color: _hover
                    ? WebPalette.borderStrong(context)
                    : WebPalette.border(context),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded,
                    size: 16, color: WebPalette.muted(context)),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    context.tr('search_hint'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: webSans(
                      context,
                      fontSize: 12,
                      color: WebPalette.muted(context),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: WebPalette.surface2(context),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: WebPalette.border(context)),
                  ),
                  child: Text(
                    '⌘K',
                    style: webSans(
                      context,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: WebPalette.muted(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WebNotificationMenu extends StatelessWidget {
  final int totalAlerts;
  final int items86;
  final int lowStock;
  final int inMaintenance;
  final int incoming;
  final int requests;
  final ValueChanged<int> onNavigate;

  const _WebNotificationMenu({
    required this.totalAlerts,
    required this.items86,
    required this.lowStock,
    required this.inMaintenance,
    required this.incoming,
    required this.requests,
    required this.onNavigate,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      tooltip: context.tr('notifications'),
      offset: const Offset(0, 40),
      onSelected: onNavigate,
      itemBuilder: (ctx) => [
        PopupMenuItem<int>(
          enabled: false,
          height: 34,
          child: Row(
            children: [
              Text(
                ctx.trRead('notifications'),
                style: webSans(
                  ctx,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: WebPalette.title(ctx),
                ),
              ),
              const Spacer(),
              if (totalAlerts > 0)
                WebBadge(
                  text: '$totalAlerts',
                  fill: WebPalette.dangerSoft(ctx),
                  textColor: WebPalette.danger(ctx),
                  dot: false,
                ),
            ],
          ),
        ),
        const PopupMenuDivider(height: 8),
        if (totalAlerts == 0)
          PopupMenuItem<int>(
            enabled: false,
            child: Text(
              ctx.trRead('service_ok_title'),
              style: webSans(ctx, fontSize: 12, color: WebPalette.muted(ctx)),
            ),
          )
        else ...[
          if (items86 > 0)
            PopupMenuItem<int>(
              value: 4,
              child: Row(
                children: [
                  Icon(Icons.block_rounded,
                      size: 16, color: WebPalette.danger(ctx)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$items86 · ${ctx.tr('out_of_service')}',
                      style: webSans(ctx, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          if (lowStock > 0)
            PopupMenuItem<int>(
              value: 1,
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded,
                      size: 16, color: WebPalette.warning(ctx)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$lowStock · ${ctx.tr('filter_low')}',
                      style: webSans(ctx, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          if (incoming > 0)
            PopupMenuItem<int>(
              value: 4,
              child: Row(
                children: [
                  Icon(Icons.local_shipping_outlined,
                      size: 16, color: WebPalette.warning(ctx)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      ctx.trRead('alert_incoming_count', {'count': incoming}),
                      style: webSans(ctx, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          if (requests > 0)
            PopupMenuItem<int>(
              value: 4,
              child: Row(
                children: [
                  Icon(Icons.move_to_inbox_outlined,
                      size: 16, color: WebPalette.warning(ctx)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      ctx.trRead('alert_requests_count', {'count': requests}),
                      style: webSans(ctx, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          if (inMaintenance > 0)
            PopupMenuItem<int>(
              value: 4,
              child: Row(
                children: [
                  Icon(Icons.build_outlined,
                      size: 16, color: WebPalette.info(ctx)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$inMaintenance · ${ctx.tr('in_maintenance')}',
                      style: webSans(ctx, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
      child: WebIconButton(
        icon: Icons.notifications_outlined,
        tooltip: context.tr('notifications'),
        onPressed: null,
        badge: totalAlerts > 0 ? '$totalAlerts' : null,
      ),
    );
  }
}

class _WebLangChip extends StatelessWidget {
  final LocaleProvider localeProvider;

  const _WebLangChip({required this.localeProvider});

  @override
  Widget build(BuildContext context) {
    final currentCode = localeProvider.languageCode;
    return PopupMenuButton<String>(
      tooltip: context.tr('language'),
      offset: const Offset(0, 38),
      onSelected: localeProvider.setLanguage,
      itemBuilder: (ctx) => [
        for (final code in AppStrings.supportedCodes)
          PopupMenuItem<String>(
            value: code,
            height: 36,
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  child: currentCode == code
                      ? Icon(Icons.check_rounded,
                          size: 16, color: WebPalette.primary(ctx))
                      : null,
                ),
                Text(
                  AppStrings.nativeNames[code] ?? code.toUpperCase(),
                  style: webSans(
                    ctx,
                    fontSize: 12.5,
                    fontWeight:
                        currentCode == code ? FontWeight.w700 : FontWeight.w500,
                    color: currentCode == code
                        ? WebPalette.primary(ctx)
                        : WebPalette.ink(ctx),
                  ),
                ),
                const Spacer(),
                Text(
                  code.toUpperCase(),
                  style: webSans(
                    ctx,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: WebPalette.muted(ctx),
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        height: WebColors.controlHeight,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: WebPalette.surface(context),
          borderRadius: BorderRadius.circular(WebColors.radiusSm),
          border: Border.all(color: WebPalette.border(context)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.language_rounded,
                size: 15, color: WebPalette.primary(context)),
            const SizedBox(width: 5),
            Text(
              currentCode.toUpperCase(),
              style: webSans(
                context,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: WebPalette.title(context),
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded,
                size: 15, color: WebPalette.muted(context)),
          ],
        ),
      ),
    );
  }
}

class _QuickSearchDialog extends StatefulWidget {
  final ValueChanged<int> onNavigate;

  const _QuickSearchDialog({required this.onNavigate});

  @override
  State<_QuickSearchDialog> createState() => _QuickSearchDialogState();
}

class _QuickSearchDialogState extends State<_QuickSearchDialog> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inv = Provider.of<InventoryManagementProvider>(context);
    final items = inv.inventoryItems;
    final q = _query.trim().toLowerCase();
    final results = q.isEmpty
        ? items.take(8).toList()
        : items
            .where((i) =>
                i.productName.toLowerCase().contains(q) ||
                (i.productBarcode?.toLowerCase().contains(q) ?? false))
            .take(12)
            .toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 460),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: context.tr('search_hint'),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 16),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: results.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          context.tr('no_results_title'),
                          style: webSans(
                            context,
                            fontSize: 13,
                            color: WebPalette.muted(context),
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: results.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (ctx, idx) {
                        final item = results[idx];
                        return ListTile(
                          dense: true,
                          title: Text(
                            item.productName,
                            style: webSans(
                              ctx,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: WebPalette.title(ctx),
                            ),
                          ),
                          subtitle: Text(
                            '${item.quantity} ${item.inventoryUnit} · min ${item.minimumStockLevel}',
                            style: webSans(
                              ctx,
                              fontSize: 11.5,
                              color: WebPalette.muted(ctx),
                            ),
                          ),
                          trailing: Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                            color: WebPalette.muted(ctx),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            widget.onNavigate(1);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WebAvatar extends StatelessWidget {
  final AppConfigProvider appConfig;
  final VoidCallback onLogout;

  const _WebAvatar({
    required this.appConfig,
    required this.onLogout,
  });

  /// El rol en el local abierto y dónde vale: un ADMIN lo es de la empresa.
  String? _roleHere(String lang) {
    final venue = appConfig.selectedRestaurant;
    if (venue == null) return null;
    final role = appConfig.roleForRestaurant(venue.id);
    if (role == null) return null;
    final company = role == UserRole.admin
        ? appConfig.companyById(venue.companyId)?.name
        : null;
    return '${AppStrings.roleLabel(lang, role)} · ${company ?? venue.name}';
  }

  @override
  Widget build(BuildContext context) {
    final user = appConfig.currentUser;
    final email = user?.email?.trim() ?? '';
    final name = user?.name?.trim().isNotEmpty == true ? user!.name! : email;
    final initial = email.isNotEmpty ? email[0].toUpperCase() : 'U';
    final role = _roleHere(context.langCode);

    return PopupMenuButton<String>(
      tooltip: name,
      offset: const Offset(0, 40),
      onSelected: (val) {
        if (val == 'logout') onLogout();
      },
      itemBuilder: (ctx) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                style: webSans(
                  ctx,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: WebPalette.title(ctx),
                ),
              ),
              if (email.isNotEmpty)
                Text(
                  email,
                  style:
                      webSans(ctx, fontSize: 11, color: WebPalette.muted(ctx)),
                ),
              if (role != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    role,
                    style: webSans(
                      ctx,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: WebPalette.primaryInk(ctx),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const PopupMenuDivider(height: 8),
        PopupMenuItem<String>(
          value: 'logout',
          child: Row(
            children: [
              Icon(Icons.logout_rounded,
                  size: 16, color: WebPalette.danger(ctx)),
              const SizedBox(width: 8),
              Text(
                ctx.trRead('exit'),
                style: webSans(
                  ctx,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: WebPalette.danger(ctx),
                ),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: WebPalette.primarySoft(context),
          shape: BoxShape.circle,
          border: Border.all(
            color: WebPalette.primary(context).withValues(alpha: 0.6),
          ),
        ),
        child: Center(
          child: Text(
            initial,
            style: webSans(
              context,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: WebPalette.primaryInk(context),
            ),
          ),
        ),
      ),
    );
  }
}
