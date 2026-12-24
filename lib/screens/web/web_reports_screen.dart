import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/web/web_report_areas.dart';
import 'package:mi_despensa_app/screens/web/web_report_expiry.dart';
import 'package:mi_despensa_app/screens/web/web_report_export.dart';
import 'package:mi_despensa_app/screens/web/web_report_low_stock.dart';
import 'package:mi_despensa_app/screens/web/web_report_movements.dart';
import 'package:mi_despensa_app/screens/web/web_report_valuation.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';

/// Reportes de la consola web: cinco tablas en una sola pantalla. Pensado
/// solo para escritorio.
class WebReportsScreen extends StatefulWidget {
  final String restaurantId;
  final DateTime Function() now;

  const WebReportsScreen({
    super.key,
    required this.restaurantId,
    this.now = DateTime.now,
  });

  @override
  State<WebReportsScreen> createState() => _WebReportsScreenState();
}

enum _Tab {
  valuation('web_rep_valuation'),
  lowStock('low_stock_report'),
  expiry('expiry'),
  areas('area_report_title'),
  movements('movements');

  final String label;

  const _Tab(this.label);
}

class _WebReportsScreenState extends State<WebReportsScreen> {
  _Tab _selected = _Tab.valuation;

  @override
  Widget build(BuildContext context) {
    final tabs = [
      for (final tab in _Tab.values)
        if (tab != _Tab.valuation ||
            context.watch<AppConfigProvider>().canSeeCosts)
          tab,
    ];
    final tab = tabs.contains(_selected) ? _selected : tabs.first;
    final inventory = context.watch<InventoryManagementProvider>();
    final categories = context.watch<ProductCatalogProvider>().categories;
    final items = inventory.inventoryItems;
    final names = InventoryNames(
      locations: {for (final l in inventory.locations) l.id: l.name},
      categories: {for (final c in categories) c.id: c.name},
      suppliers: {for (final s in inventory.suppliers) s.id: s.name},
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WebSheetHeader(
            title: context.tr('reports'),
            actions: [
              WebExportMenu(
                label: context.tr('web_rep_full_inventory'),
                export: items.isEmpty
                    ? null
                    : () => ReportExport(
                          type: ReportType.inventory,
                          titleKey: 'full_inventory_title',
                          items: items,
                        ),
              ),
            ],
          ),
          WebTabBar<_Tab>(
            tabs: {
              for (final tab in tabs) tab: context.tr(tab.label),
            },
            selected: tab,
            onChanged: (tab) => setState(() => _selected = tab),
          ),
          Expanded(
            child: tab != _Tab.movements && tab != _Tab.areas && items.isEmpty
                ? _buildEmpty(inventory)
                : switch (tab) {
                    _Tab.valuation => WebReportValuation(
                        items: items, names: names, now: widget.now),
                    _Tab.lowStock =>
                      WebReportLowStock(items: items, names: names),
                    _Tab.expiry => WebReportExpiry(
                        items: items, names: names, now: widget.now),
                    _Tab.areas => WebReportAreas(
                        restaurantId: widget.restaurantId, now: widget.now),
                    _Tab.movements => WebReportMovements(
                        restaurantId: widget.restaurantId, now: widget.now),
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(InventoryManagementProvider inventory) => WebTablePage(
        child: inventory.isLoading
            ? const WebTableLoading()
            : WebTableEmpty(
                icon: inventory.error == null
                    ? Icons.inventory_2_outlined
                    : Icons.cloud_off_rounded,
                title: inventory.error ?? context.tr('inventory_empty_title'),
              ),
      );
}
