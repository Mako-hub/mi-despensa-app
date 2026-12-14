import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/reports/executive_dashboard_screen.dart';
import 'package:mi_despensa_app/screens/reports/expiry_report_screen.dart';
import 'package:mi_despensa_app/screens/reports/inventory_valuation_report.dart';
import 'package:mi_despensa_app/screens/reports/low_stock_report_screen.dart';
import 'package:mi_despensa_app/screens/reports/movement_report_screen.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  Future<void> _exportFullInventory(
    BuildContext context,
    String restaurantId,
    String restaurantName,
  ) async {
    final inventoryProvider =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final sharingService = Provider.of<SharingService>(context, listen: false);

    if (inventoryProvider.inventoryItems.isEmpty && restaurantId.isNotEmpty) {
      await inventoryProvider.loadInventoryItems(restaurantId);
    }

    if (!context.mounted) return;
    final items = inventoryProvider.inventoryItems;
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('No hay productos en el inventario para exportar.')),
      );
      return;
    }

    final title = 'Inventario Completo - $restaurantName';

    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 4, 8, 10),
                child: Text(
                  'Exportar inventario completo',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.picture_as_pdf_outlined),
                title: const Text('Compartir PDF'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await sharingService.sharePdf(
                    reportType: ReportType.inventory,
                    title: title,
                    restaurantName: restaurantName,
                    inventoryItems: items,
                  );
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.table_chart_outlined),
                title: const Text('Compartir CSV'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await sharingService.shareCsv(
                    reportType: ReportType.inventory,
                    title: title,
                    inventoryItems: items,
                  );
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.print_outlined),
                title: const Text('Imprimir'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await sharingService.printDocument(
                    reportType: ReportType.inventory,
                    title: title,
                    restaurantName: restaurantName,
                    inventoryItems: items,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final restaurantId = appConfig.selectedRestaurant?.id ?? '';
    final restaurantName = appConfig.selectedRestaurant?.name;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reportes'),
      ),
      body: restaurantId.isEmpty
          ? const EmptyState(
              icon: Icons.storefront_outlined,
              title: 'Selecciona un establecimiento',
              message:
                  'Necesitas elegir un restaurante para consultar sus reportes.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Row(
                    children: [
                      const TintedIcon(
                        icon: Icons.insights_rounded,
                        size: 48,
                        iconSize: 24,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              restaurantName != null
                                  ? 'Informes de $restaurantName'
                                  : 'Informes del establecimiento',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Analiza el valor, las alertas, vencimientos y movimientos de tu stock.',
                              style: TextStyle(
                                  fontSize: 12, color: muted, height: 1.35),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Informes disponibles'),
                _buildReportCard(
                  context,
                  title: 'Panel ejecutivo (KPIs y mermas)',
                  description:
                      'Valor por sector, pérdidas por merma/rotura y salud operativa.',
                  icon: Icons.dashboard_outlined,
                  accent: theme.colorScheme.primary,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ExecutiveDashboardScreen(
                          restaurantId: restaurantId,
                        ),
                      ),
                    );
                  },
                ),
                _buildReportCard(
                  context,
                  title: 'Valoración de inventario',
                  description:
                      'Conoce el valor monetario total actual de tu stock.',
                  icon: Icons.monetization_on_outlined,
                  accent: AppColors.forestMid,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => InventoryValuationReportScreen(
                          restaurantId: restaurantId,
                        ),
                      ),
                    );
                  },
                ),
                _buildReportCard(
                  context,
                  title: 'Productos con stock bajo',
                  description: 'Detecta lo que necesita reposición urgente.',
                  icon: Icons.warning_amber_rounded,
                  accent: AppColors.amber,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => LowStockReportScreen(
                          restaurantId: restaurantId,
                        ),
                      ),
                    );
                  },
                ),
                _buildReportCard(
                  context,
                  title: 'Próximos vencimientos',
                  description:
                      'Revisa productos vencidos o próximos a caducar.',
                  icon: Icons.event_busy_outlined,
                  accent: AppColors.danger,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ExpiryReportScreen(
                          restaurantId: restaurantId,
                        ),
                      ),
                    );
                  },
                ),
                _buildReportCard(
                  context,
                  title: 'Historial de movimientos',
                  description:
                      'Quién, cuándo y cuánto cambió en el inventario.',
                  icon: Icons.history_rounded,
                  accent: AppColors.info,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => MovementReportScreen(
                          restaurantId: restaurantId,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                const SectionHeader(title: 'Exportación rápida'),
                _buildReportCard(
                  context,
                  title: 'Exportar inventario completo',
                  description:
                      'Descarga o imprime todo el listado de existencias (PDF / CSV).',
                  icon: Icons.ios_share_rounded,
                  accent: theme.colorScheme.primary,
                  onTap: () => _exportFullInventory(
                    context,
                    restaurantId,
                    restaurantName ?? 'Restaurante',
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildReportCard(
    BuildContext context, {
    required String title,
    required String description,
    required IconData icon,
    required Color accent,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            children: [
              TintedIcon(icon: icon, color: accent, size: 46, iconSize: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style:
                          TextStyle(fontSize: 12, color: muted, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}
