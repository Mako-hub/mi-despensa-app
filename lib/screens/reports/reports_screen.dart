import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/reports/executive_dashboard_screen.dart';
import 'package:mi_despensa_app/screens/reports/expiry_report_screen.dart';
import 'package:mi_despensa_app/screens/reports/inventory_valuation_report.dart';
import 'package:mi_despensa_app/screens/reports/low_stock_report_screen.dart';
import 'package:mi_despensa_app/screens/reports/movement_report_screen.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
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
    final lang = context.langCodeRead;

    if (inventoryProvider.inventoryItems.isEmpty && restaurantId.isNotEmpty) {
      await inventoryProvider.loadInventoryItems(restaurantId);
    }

    if (!context.mounted) return;
    final items = inventoryProvider.inventoryItems;
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('no_inventory_to_export'))),
      );
      return;
    }

    final title = AppStrings.translate(
        lang, 'full_inventory_title', {'name': restaurantName});

    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
                child: Text(
                  ctx.tr('export_full_inventory_sheet'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.picture_as_pdf_outlined),
                title: Text(ctx.tr('share_pdf')),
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
                title: Text(ctx.tr('share_csv')),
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
                title: Text(ctx.tr('print')),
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
    final embedded = WebShellScope.isEmbedded(context);

    final reportCards = restaurantId.isEmpty
        ? const <Widget>[]
        : <Widget>[
            _buildReportCard(
              context,
              title: context.tr('report_exec_title'),
              description: context.tr('report_exec_desc'),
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
              title: context.tr('report_valuation_title'),
              description: context.tr('report_valuation_desc'),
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
              title: context.tr('report_low_stock_title'),
              description: context.tr('report_low_stock_desc'),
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
              title: context.tr('report_expiry_title'),
              description: context.tr('report_expiry_desc'),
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
              title: context.tr('report_movements_title'),
              description: context.tr('report_movements_desc'),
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
            _buildReportCard(
              context,
              title: context.tr('export_full_inventory_sheet'),
              description: context.tr('quick_export_desc'),
              icon: Icons.ios_share_rounded,
              accent: theme.colorScheme.primary,
              onTap: () => _exportFullInventory(
                context,
                restaurantId,
                restaurantName ?? context.trRead('restaurant_fallback'),
              ),
            ),
          ];

    if (embedded) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            WebPageHeader(
              eyebrow: restaurantName,
              title: context.tr('reports'),
              subtitle: context.tr('reports_header_subtitle'),
            ),
            Expanded(
              child: restaurantId.isEmpty
                  ? EmptyState(
                      icon: Icons.storefront_outlined,
                      title: context.tr('select_restaurant_title'),
                      message: context.tr('reports_select_restaurant_msg'),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(28, 0, 28, 32),
                      children: [
                        _WebSectionLabel(
                          title: context.tr('reports_available'),
                          count: 5,
                        ),
                        _buildWebCardGrid(reportCards.take(5).toList()),
                        const SizedBox(height: 18),
                        _WebSectionLabel(
                          title: context.tr('quick_export'),
                          count: 1,
                        ),
                        _buildWebCardGrid([reportCards.last]),
                      ],
                    ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('reports')),
      ),
      body: restaurantId.isEmpty
          ? EmptyState(
              icon: Icons.storefront_outlined,
              title: context.tr('select_restaurant_title'),
              message: context.tr('reports_select_restaurant_msg'),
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
                                  ? context.tr('reports_of_venue',
                                      {'name': restaurantName})
                                  : context.tr('reports_of_default'),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              context.tr('reports_header_subtitle'),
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
                SectionHeader(title: context.tr('reports_available')),
                ...reportCards.take(5).map((card) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: card,
                    )),
                const SizedBox(height: 12),
                SectionHeader(title: context.tr('quick_export')),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: reportCards.last,
                ),
              ],
            ),
    );
  }

  Widget _buildWebCardGrid(List<Widget> cards) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 820;
        if (!twoColumns) {
          return Column(
            children: [
              for (var i = 0; i < cards.length; i++)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: i == cards.length - 1 ? 0 : 12,
                  ),
                  child: cards[i],
                ),
            ],
          );
        }
        final rows = <Widget>[];
        for (var i = 0; i < cards.length; i += 2) {
          final left = cards[i];
          final right = i + 1 < cards.length ? cards[i + 1] : null;
          rows.add(
            Padding(
              padding: EdgeInsets.only(
                bottom: i + 2 >= cards.length ? 0 : 12,
              ),
              child: right == null
                  ? left
                  : IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: left),
                          const SizedBox(width: 14),
                          Expanded(child: right),
                        ],
                      ),
                    ),
            ),
          );
        }
        return Column(children: rows);
      },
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
    final embedded = WebShellScope.isEmbedded(context);

    final row = Row(
      children: [
        TintedIcon(icon: icon, color: accent, size: 46, iconSize: 22),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                maxLines: embedded ? 2 : null,
                overflow: embedded ? TextOverflow.ellipsis : null,
                style: TextStyle(fontSize: 12, color: muted, height: 1.35),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Icon(
          embedded ? Icons.arrow_forward_rounded : Icons.chevron_right_rounded,
          size: embedded ? 18 : 24,
          color: muted,
        ),
      ],
    );

    if (embedded) {
      return WebHoverCard(
        onTap: onTap,
        padding: const EdgeInsets.all(16),
        child: row,
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: row,
        ),
      ),
    );
  }
}

class _WebSectionLabel extends StatelessWidget {
  final String title;
  final int count;

  const _WebSectionLabel({required this.title, required this.count});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$count',
              style: webTabular(
                TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
