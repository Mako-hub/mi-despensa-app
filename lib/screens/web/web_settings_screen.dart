import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/web/web_settings_areas.dart';
import 'package:mi_despensa_app/screens/web/web_settings_categories.dart';
import 'package:mi_despensa_app/screens/web/web_settings_form.dart';
import 'package:mi_despensa_app/screens/web/web_settings_import.dart';
import 'package:mi_despensa_app/screens/web/web_settings_locations.dart';
import 'package:mi_despensa_app/screens/web/web_settings_preferences.dart';
import 'package:mi_despensa_app/screens/web/web_settings_staff.dart';
import 'package:mi_despensa_app/screens/web/web_settings_suppliers.dart';
import 'package:mi_despensa_app/screens/web/web_settings_venue.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:provider/provider.dart';

enum _Tab {
  locations('locations'),
  categories('categories'),
  suppliers('suppliers'),
  areas('areas_title'),
  staff('web_set_tab_staff'),
  venue('web_set_tab_venue'),
  import('web_set_tab_import'),
  preferences('web_set_tab_prefs');

  final String label;

  const _Tab(this.label);
}

/// Ajustes de la consola web, en pestañas según lo que el usuario administra.
class WebSettingsScreen extends StatefulWidget {
  /// Quien muestra la pantalla lo consulta antes de dejarla.
  final WebFormController form;

  const WebSettingsScreen({super.key, required this.form});

  @override
  State<WebSettingsScreen> createState() => _WebSettingsScreenState();
}

class _WebSettingsScreenState extends State<WebSettingsScreen> {
  _Tab? _tab;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  /// Trae lo que otra persona haya cambiado desde que se abrió la consola.
  Future<void> _reload() async {
    if (!mounted) return;
    final id = context.read<AppConfigProvider>().selectedRestaurant?.id;
    if (id != null) {
      final inventory = context.read<InventoryManagementProvider>();
      await Future.wait([
        inventory.loadLocationsForRestaurant(id),
        inventory.loadSuppliers(id),
        context.read<ProductCatalogProvider>().loadCategories(id),
      ]);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _select(_Tab tab) async {
    if (!await widget.form.canLeave(context) || !mounted) return;
    setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfigProvider>();
    final id = config.selectedRestaurant?.id;
    final managesCatalog = id != null && config.canManageRestaurant(id);
    final managesVenue = id != null && config.canManageStaff(id);
    final tabs = {
      for (final tab in _Tab.values)
        if (switch (tab) {
          _Tab.locations ||
          _Tab.categories ||
          _Tab.suppliers ||
          _Tab.areas ||
          _Tab.staff ||
          _Tab.import =>
            managesCatalog,
          _Tab.venue => managesVenue,
          _Tab.preferences => true,
        })
          tab: context.tr(tab.label),
    };
    // La elegida puede desaparecer si cambian los permisos.
    final tab = tabs.containsKey(_tab) ? _tab : tabs.keys.first;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WebSheetHeader(title: context.tr('settings')),
          WebTabBar<_Tab>(
            tabs: tabs,
            selected: tab ?? _Tab.preferences,
            onChanged: _select,
          ),
          Expanded(
            child: switch (tab) {
              _Tab.locations when id != null => WebSettingsLocations(
                  restaurantId: id,
                  form: widget.form,
                  loading: _loading,
                ),
              _Tab.categories when id != null => WebSettingsCategories(
                  restaurantId: id,
                  form: widget.form,
                  loading: _loading,
                ),
              _Tab.suppliers when id != null => WebSettingsSuppliers(
                  restaurantId: id,
                  form: widget.form,
                  loading: _loading,
                ),
              _Tab.areas when id != null =>
                WebSettingsAreas(restaurantId: id, form: widget.form),
              _Tab.staff => const WebSettingsStaff(),
              _Tab.venue => WebSettingsVenue(form: widget.form),
              _Tab.import when id != null =>
                WebSettingsImport(restaurantId: id),
              _ => const WebSettingsPreferences(),
            },
          ),
        ],
      ),
    );
  }
}
