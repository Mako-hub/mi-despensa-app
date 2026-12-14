import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/providers/theme_provider.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  String _roleLabel(UserRole? role) {
    switch (role) {
      case UserRole.admin:
        return 'Administrador';
      case UserRole.owner:
        return 'Propietario';
      case UserRole.globalManager:
        return 'Gerente general';
      case UserRole.restaurantManager:
        return 'Gerente';
      case UserRole.employee:
        return 'Empleado';
      case UserRole.viewer:
        return 'Observador';
      default:
        return 'Usuario';
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final appConfig = Provider.of<AppConfigProvider>(context);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final user = appConfig.currentUser;
    final selectedRestaurant = appConfig.selectedRestaurant;
    final restaurantId = selectedRestaurant?.id ?? '';

    final canManageStructure = selectedRestaurant != null &&
        appConfig.canManageRestaurant(restaurantId);
    final canManageStaff =
        selectedRestaurant != null && appConfig.canManageStaff(restaurantId);
    final effectiveRole = selectedRestaurant != null
        ? appConfig.roleForRestaurant(restaurantId)
        : user?.role;

    final displayName = user?.name?.trim().isNotEmpty == true
        ? user!.name!
        : (user?.email ?? 'Usuario');
    final initial = displayName.trim().isNotEmpty
        ? displayName.trim()[0].toUpperCase()
        : 'U';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajustes'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          if (canManageStructure || canManageStaff) ...[
            SectionHeader(
              title: selectedRestaurant.name,
              subtitle: 'Organización, equipo y datos del local.',
            ),
            if (canManageStructure) ...[
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const TintedIcon(icon: Icons.kitchen_outlined),
                  title: const Text(
                    'Ubicaciones',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Heladeras, freezers, depósitos y más'),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => Navigator.pushNamed(context, '/locations'),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const TintedIcon(icon: Icons.category_outlined),
                  title: const Text(
                    'Categorías',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Rubros para clasificar tus productos'),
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
                  title: const Text(
                    'Proveedores',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle:
                      const Text('Contactos para agrupar pedidos por proveedor'),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => Navigator.pushNamed(context, '/suppliers'),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const TintedIcon(icon: Icons.upload_file_outlined),
                  title: const Text(
                    'Importar inventario (CSV)',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Carga masiva desde Excel / Sheets'),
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
                  title: const Text(
                    'Datos del establecimiento',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Nombre, dirección, teléfono y notas'),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () =>
                      Navigator.pushNamed(context, '/restaurant_settings'),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const TintedIcon(icon: Icons.groups_outlined),
                  title: const Text(
                    'Gestión de personal',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle:
                      const Text('Comparte el QR y administra roles del equipo'),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => Navigator.pushNamed(context, '/user_management'),
                ),
              ),
            ],
            const SizedBox(height: 20),
          ],
          const SectionHeader(
            title: 'Mi puesto / Estación',
            subtitle:
                'Fija tu sector habitual para filtrar rápido al abrir el inventario.',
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
                decoration: const InputDecoration(
                  labelText: 'Puesto habitual',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                      value: null, child: Text('Todos los sectores')),
                  ...HospitalityPresets.stations.map(
                    (s) => DropdownMenuItem<String?>(value: s, child: Text(s)),
                  ),
                ],
                onChanged: (v) => appConfig.setPreferredStation(v),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const SectionHeader(
            title: 'Apariencia',
            subtitle: 'Elige cómo se ve Mi Despensa en este dispositivo.',
          ),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.system,
                      icon: Icon(Icons.brightness_auto_outlined, size: 18),
                      label: Text('Sistema'),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_outlined, size: 18),
                      label: Text('Claro'),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_outlined, size: 18),
                      label: Text('Oscuro'),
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
          const SectionHeader(title: 'Cuenta'),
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
                            const SizedBox(height: 3),
                            Text(
                              user?.email ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: muted),
                            ),
                            const SizedBox(height: 7),
                            StatusPill(
                              label: _roleLabel(effectiveRole),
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
                  title: const Text(
                    'Cerrar sesión',
                    style: TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('¿Cerrar sesión?'),
                        content:
                            const Text('¿Estás seguro de que quieres salir?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancelar'),
                          ),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Salir'),
                          ),
                        ],
                      ),
                    );

                    if (confirm == true) {
                      if (context.mounted) {
                        Provider.of<InventoryManagementProvider>(context,
                                listen: false)
                            .clear();
                        Provider.of<ProductCatalogProvider>(context,
                                listen: false)
                            .clear();
                        Provider.of<ReportingProvider>(context, listen: false)
                            .clearReports();
                      }
                      await appConfig.logout();
                      if (context.mounted) {
                        // Volvemos a la ruta raíz (AuthGate) en lugar de
                        // destruirla con pushNamedAndRemoveUntil('/login').
                        Navigator.of(context)
                            .popUntil((route) => route.isFirst);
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
                  'Mi Despensa · v1.0.0',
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
