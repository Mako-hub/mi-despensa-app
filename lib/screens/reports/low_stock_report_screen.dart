import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class LowStockReportScreen extends StatefulWidget {
  final String restaurantId;

  const LowStockReportScreen({super.key, required this.restaurantId});

  @override
  State<LowStockReportScreen> createState() => _LowStockReportScreenState();
}

class _LowStockReportScreenState extends State<LowStockReportScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _generateReport();
    });
  }

  Future<void> _generateReport() async {
    final reportingProvider =
        Provider.of<ReportingProvider>(context, listen: false);
    await reportingProvider.generateLowStockReport(widget.restaurantId);
  }

  Future<void> _shareReport() async {
    final reportingProvider =
        Provider.of<ReportingProvider>(context, listen: false);
    final sharingService = Provider.of<SharingService>(context, listen: false);
    final appConfigProvider =
        Provider.of<AppConfigProvider>(context, listen: false);
    final lang = context.langCodeRead;

    final reportData = reportingProvider.lowStockReport;
    if (reportData == null || reportData.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('no_data_to_share'))),
      );
      return;
    }

    final restaurantName = appConfigProvider.selectedRestaurant?.name ??
        context.trRead('restaurant_fallback');
    final title = AppStrings.translate(
        lang, 'low_stock_report_title', {'name': restaurantName});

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
                  ctx.tr('share_report'),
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
                    reportType: ReportType.lowStock,
                    title: title,
                    restaurantName: restaurantName,
                    inventoryItems: reportData,
                  );
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.table_chart_outlined),
                title: Text(ctx.tr('share_csv')),
                onTap: () async {
                  Navigator.pop(ctx);
                  await sharingService.shareCsv(
                    reportType: ReportType.lowStock,
                    title: title,
                    inventoryItems: reportData,
                  );
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.print_outlined),
                title: Text(ctx.tr('print')),
                onTap: () async {
                  Navigator.pop(ctx);
                  await sharingService.printDocument(
                    reportType: ReportType.lowStock,
                    title: title,
                    restaurantName: restaurantName,
                    inventoryItems: reportData,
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
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('low_stock_report')),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: context.tr('share_report'),
            onPressed: _shareReport,
          ),
        ],
      ),
      body: Consumer<ReportingProvider>(
        builder: (context, provider, child) {
          if (provider.isGeneratingReport) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.currentError != null) {
            return EmptyState(
              icon: Icons.error_outline_rounded,
              title: context.tr('report_failed_title'),
              message: provider.currentError,
            );
          }

          final items = provider.lowStockReport;

          if (items == null || items.isEmpty) {
            return EmptyState(
              icon: Icons.check_circle_outline_rounded,
              title: context.tr('stock_all_good_title'),
              message: context.tr('stock_all_good_msg'),
            );
          }

          return Column(
            children: [
              Container(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.amber.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.amber.withValues(alpha: 0.22),
                  ),
                ),
                child: Row(
                  children: [
                    const TintedIcon(
                      icon: Icons.warning_amber_rounded,
                      color: AppColors.amber,
                      size: 46,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.trPlural('low_stock_banner', items.length),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            context.tr('low_stock_banner_sub'),
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final missing =
                        (item.minimumStockLevel - item.quantity).clamp(0, 1e9);

                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 5),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            const TintedIcon(
                              icon: Icons.inventory_2_outlined,
                              color: AppColors.amber,
                              size: 44,
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.productName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    children: [
                                      StatusPill(
                                        label:
                                            '${item.quantity} ${item.inventoryUnit}',
                                        color: AppColors.amber,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        context.tr('min_level_label',
                                            {'min': item.minimumStockLevel}),
                                        style: TextStyle(
                                            fontSize: 12, color: muted),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  context.tr('missing_label'),
                                  style: TextStyle(fontSize: 10, color: muted),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '+${missing.toStringAsFixed(missing.truncateToDouble() == missing ? 0 : 1)}',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.amber,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
