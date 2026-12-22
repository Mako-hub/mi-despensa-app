import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/screens/inventory/inventory_list_screen.dart';
import 'package:mi_despensa_app/screens/inventory/shopping_list_screen.dart';
import 'package:mi_despensa_app/screens/operations/operations_hub_screen.dart';
import 'package:mi_despensa_app/screens/reports/executive_dashboard_screen.dart';
import 'package:mi_despensa_app/screens/reports/reports_screen.dart';
import 'package:mi_despensa_app/screens/settings/settings_screen.dart';
import 'package:mi_despensa_app/screens/web/web_context_bar.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';

/// Consola administrativa para navegador.
///
/// Reutiliza las pantallas y los datos de la app móvil. El escáner y la IA por
/// imagen no forman parte de esta versión web.
class WebDashboardScreen extends StatefulWidget {
  const WebDashboardScreen({super.key});

  @override
  State<WebDashboardScreen> createState() => _WebDashboardScreenState();
}

class _WebDashboardScreenState extends State<WebDashboardScreen> {
  int _selectedIndex = 0;

  Future<void> _confirmLogout(
      BuildContext context, AppConfigProvider appConfig) async {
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

    if (confirm != true) return;
    if (!context.mounted) return;
    Provider.of<InventoryManagementProvider>(context, listen: false).clear();
    Provider.of<ProductCatalogProvider>(context, listen: false).clear();
    Provider.of<ReportingProvider>(context, listen: false).clearReports();
    await appConfig.logout();
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final restaurantId = appConfig.selectedRestaurant?.id ?? '';
    final hasRestaurant = restaurantId.isNotEmpty;

    final destinations = hasRestaurant
        ? const <_WebDestination>[
            _WebDestination(
              label: 'nav_summary',
              icon: Icons.space_dashboard_outlined,
              selectedIcon: Icons.space_dashboard_rounded,
            ),
            _WebDestination(
              label: 'nav_inventory',
              icon: Icons.inventory_2_outlined,
              selectedIcon: Icons.inventory_2_rounded,
            ),
            _WebDestination(
              label: 'nav_purchases',
              icon: Icons.shopping_bag_outlined,
              selectedIcon: Icons.shopping_bag_rounded,
            ),
            _WebDestination(
              label: 'operations',
              icon: Icons.fact_check_outlined,
              selectedIcon: Icons.fact_check_rounded,
            ),
            _WebDestination(
              label: 'reports',
              icon: Icons.insights_outlined,
              selectedIcon: Icons.insights_rounded,
            ),
            _WebDestination(
              label: 'settings',
              icon: Icons.tune_outlined,
              selectedIcon: Icons.tune_rounded,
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
            const InventoryListScreen(),
            const ShoppingListScreen(),
            const OperationsHubScreen(),
            const ReportsScreen(),
            const SettingsScreen(),
          ]
        : <Widget>[
            const InventoryListScreen(),
            const SettingsScreen(),
          ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 900;
        final extended = constraints.maxWidth >= 1180;
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;

        Widget buildContent() {
          final page = KeyedSubtree(
            key: ValueKey(
                'web_page_${destinations[safeIndex].label}_$safeIndex'),
            child: pages[safeIndex],
          );
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1600),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topLeft,
                  children: [
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                ),
                transitionBuilder: (child, animation) {
                  final curved = CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  );
                  return FadeTransition(
                    opacity: curved,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.012),
                        end: Offset.zero,
                      ).animate(curved),
                      child: child,
                    ),
                  );
                },
                child: page,
              ),
            ),
          );
        }

        final content = buildContent();

        if (compact) {
          return Scaffold(
            body: Column(
              children: [
                WebContextBar(appConfig: appConfig, compact: true),
                Expanded(child: content),
              ],
            ),
            bottomNavigationBar: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: webBorder(context)),
                ),
              ),
              child: NavigationBar(
                height: 66,
                elevation: 0,
                backgroundColor:
                    theme.cardTheme.color ?? theme.colorScheme.surface,
                indicatorColor: theme.colorScheme.primary
                    .withValues(alpha: isDark ? 0.22 : 0.12),
                selectedIndex: safeIndex,
                onDestinationSelected: (index) =>
                    setState(() => _selectedIndex = index),
                destinations: [
                  for (final destination in destinations)
                    NavigationDestination(
                      icon: Icon(destination.icon),
                      selectedIcon: Icon(destination.selectedIcon),
                      label: context.tr(destination.label),
                    ),
                ],
              ),
            ),
          );
        }

        final background = theme.scaffoldBackgroundColor;
        final tint = theme.colorScheme.primary;
        return Scaffold(
          body: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(background, tint, isDark ? 0.04 : 0.03)!,
                  background,
                  background,
                ],
                stops: const [0.0, 0.42, 1.0],
              ),
            ),
            child: Row(
              children: [
                _WebSidebar(
                  extended: extended,
                  destinations: destinations,
                  selectedIndex: safeIndex,
                  onSelect: (index) => setState(() => _selectedIndex = index),
                  appConfig: appConfig,
                  onLogout: () => _confirmLogout(context, appConfig),
                ),
                Expanded(
                  child: Column(
                    children: [
                      WebContextBar(appConfig: appConfig),
                      Expanded(
                        child: WebShellScope(
                          onNavigate: (index) =>
                              setState(() => _selectedIndex = index),
                          child: content,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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

  const _WebDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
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
    final theme = Theme.of(context);
    final surface = theme.cardTheme.color ?? theme.colorScheme.surface;
    final muted = webMuted(context);

    return Container(
      width: extended ? 252 : 78,
      decoration: BoxDecoration(
        color: surface,
        border: Border(
          right: BorderSide(color: webBorder(context)),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              extended ? 18 : 0,
              20,
              extended ? 16 : 0,
              8,
            ),
            child: extended ? _buildExtendedBrand(context) : _buildBrandIcon(),
          ),
          if (extended)
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 18, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  context.tr('web_nav_workspace').toUpperCase(),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                    color: muted.withValues(alpha: 0.72),
                  ),
                ),
              ),
            )
          else
            const SizedBox(height: 12),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: extended ? 12 : 11,
                vertical: 2,
              ),
              child: Column(
                children: [
                  for (var i = 0; i < destinations.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: _SidebarItem(
                        label: context.tr(destinations[i].label),
                        icon: destinations[i].icon,
                        selectedIcon: destinations[i].selectedIcon,
                        selected: i == selectedIndex,
                        extended: extended,
                        onTap: () => onSelect(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              extended ? 12 : 10,
              8,
              extended ? 12 : 10,
              14,
            ),
            child: extended
                ? _UserCard(appConfig: appConfig, onLogout: onLogout)
                : _CollapsedUser(appConfig: appConfig, onLogout: onLogout),
          ),
        ],
      ),
    );
  }

  Widget _buildBrandIcon() {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        boxShadow: [
          BoxShadow(
            color: AppColors.forest.withValues(alpha: 0.24),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Image.asset(
          'assets/icons/app_icon.png',
          width: 44,
          height: 44,
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  Widget _buildExtendedBrand(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            boxShadow: [
              BoxShadow(
                color: AppColors.forest.withValues(alpha: 0.24),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Image.asset(
              'assets/icons/app_icon.png',
              width: 42,
              height: 42,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Flexible(
                    child: Text(
                      'Mi Despensa',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.45,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'WEB',
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        height: 1.1,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                context.tr('web_console'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: webMuted(context, 0.66)),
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
  final VoidCallback onTap;

  const _SidebarItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final onSurface = theme.colorScheme.onSurface;
    final active = widget.selected;

    final iconColor = active
        ? primary
        : _hover
            ? onSurface.withValues(alpha: 0.92)
            : onSurface.withValues(alpha: 0.58);
    final labelColor = active
        ? primary
        : _hover
            ? onSurface.withValues(alpha: 0.95)
            : onSurface.withValues(alpha: 0.72);

    final item = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          height: 44,
          padding: EdgeInsets.symmetric(horizontal: widget.extended ? 12 : 0),
          decoration: BoxDecoration(
            color: active
                ? primary.withValues(alpha: isDark ? 0.2 : 0.1)
                : _hover
                    ? onSurface.withValues(alpha: isDark ? 0.08 : 0.045)
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active
                  ? primary.withValues(alpha: isDark ? 0.34 : 0.18)
                  : Colors.transparent,
            ),
          ),
          child: widget.extended
              ? Row(
                  children: [
                    Icon(
                      active ? widget.selectedIcon : widget.icon,
                      size: 20,
                      color: iconColor,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w600,
                          letterSpacing: -0.1,
                          color: labelColor,
                        ),
                      ),
                    ),
                    if (active)
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                )
              : Center(
                  child: Icon(
                    active ? widget.selectedIcon : widget.icon,
                    size: 21,
                    color: iconColor,
                  ),
                ),
        ),
      ),
    );

    return widget.extended
        ? item
        : Tooltip(
            message: widget.label,
            waitDuration: const Duration(milliseconds: 350),
            child: item,
          );
  }
}

class _UserCard extends StatelessWidget {
  final AppConfigProvider appConfig;
  final VoidCallback onLogout;

  const _UserCard({required this.appConfig, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = appConfig.currentUser;
    final email = user?.email?.trim() ?? '';
    final name = user?.name?.trim().isNotEmpty == true ? user!.name! : email;
    final displayName = name.isEmpty ? context.tr('role_user') : name;
    final initial =
        displayName.isNotEmpty ? displayName.trim()[0].toUpperCase() : 'U';

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 6, 9),
      decoration: BoxDecoration(
        color: webSunken(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: webBorder(context)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.14),
            child: Text(
              initial,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.primary,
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
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                  ),
                ),
                if (email.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: webMuted(context, 0.66),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 4),
          WebIconButton(
            icon: Icons.logout_rounded,
            tooltip: context.tr('logout'),
            color: AppColors.danger,
            size: 34,
            iconSize: 18,
            onPressed: onLogout,
          ),
        ],
      ),
    );
  }
}

class _CollapsedUser extends StatelessWidget {
  final AppConfigProvider appConfig;
  final VoidCallback onLogout;

  const _CollapsedUser({required this.appConfig, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final email = appConfig.currentUser?.email?.trim() ?? '';
    final initial = email.isNotEmpty ? email[0].toUpperCase() : 'U';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: email.isEmpty ? context.tr('role_user') : email,
          child: CircleAvatar(
            radius: 16,
            backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.14),
            child: Text(
              initial,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        WebIconButton(
          icon: Icons.logout_rounded,
          tooltip: context.tr('logout'),
          color: AppColors.danger,
          size: 36,
          iconSize: 18,
          onPressed: onLogout,
        ),
      ],
    );
  }
}
