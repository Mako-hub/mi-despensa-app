import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/web/web_report_expiry.dart';
import 'package:mi_despensa_app/screens/web/web_report_export.dart';
import 'package:mi_despensa_app/screens/web/web_report_low_stock.dart';
import 'package:mi_despensa_app/screens/web/web_report_movements.dart';
import 'package:mi_despensa_app/screens/web/web_report_valuation.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';

/// Reportes de la consola web: cuatro tablas en una sola pantalla. Pensado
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
  movements('movements');

  final String label;

  const _Tab(this.label);
}

class _WebReportsScreenState extends State<WebReportsScreen> {
  _Tab _tab = _Tab.valuation;

  @override
  Widget build(BuildContext context) {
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
          WebPageHeader(
            title: context.tr('reports'),
            subtitle: context.tr('web_reports_subtitle'),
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
              for (final tab in _Tab.values) tab: context.tr(tab.label),
            },
            selected: _tab,
            onChanged: (tab) => setState(() => _tab = tab),
          ),
          Expanded(
            child: _tab != _Tab.movements && items.isEmpty
                ? _buildEmpty(inventory)
                : switch (_tab) {
                    _Tab.valuation => WebReportValuation(
                        items: items, names: names, now: widget.now),
                    _Tab.lowStock =>
                      WebReportLowStock(items: items, names: names),
                    _Tab.expiry => WebReportExpiry(
                        items: items, names: names, now: widget.now),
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
            ? const Align(
                alignment: Alignment.topCenter,
                child: WebSkeleton(height: 140),
              )
            : WebTableEmpty(
                icon: inventory.error == null
                    ? Icons.inventory_2_outlined
                    : Icons.cloud_off_rounded,
                title: inventory.error ?? context.tr('inventory_empty_title'),
              ),
      );
}
