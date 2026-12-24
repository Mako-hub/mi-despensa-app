import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/currency.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class InventoryValuationReportScreen extends StatefulWidget {
  final String restaurantId;

  const InventoryValuationReportScreen({super.key, required this.restaurantId});

  @override
  State<InventoryValuationReportScreen> createState() =>
      _InventoryValuationReportScreenState();
}

class _InventoryValuationReportScreenState
    extends State<InventoryValuationReportScreen> {
  Map<String, dynamic>? _reportData;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _generateReport();
  }

  Future<void> _generateReport() async {
    setState(() => _isLoading = true);

    try {
      final now = DateTime.now();
      final reportingProvider =
          Provider.of<ReportingProvider>(context, listen: false);
      await reportingProvider.generateInventoryValuationReport(
          widget.restaurantId, now, now);
      if (!mounted) return;
      setState(() => _reportData = reportingProvider.inventoryValuationReport);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(context.trRead('report_generation_error', {'error': e})),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _shareReport() async {
    if (_reportData == null) return;
    final sharingService = Provider.of<SharingService>(context, listen: false);
    final lang = context.langCodeRead;
    final restaurantName =
        Provider.of<AppConfigProvider>(context, listen: false)
                .selectedRestaurant
                ?.name ??
            context.trRead('restaurant_fallback');

    final title = AppStrings.translate(lang, 'valuation_report_title', {
      'name': restaurantName,
      'date': DateFormat.yMd(lang).format(DateTime.now()),
    });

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
                    reportType: ReportType.inventoryValuation,
                    title: title,
                    restaurantName: restaurantName,
                    valuationData: _reportData!,
                  );
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.table_chart_outlined),
                title: Text(ctx.tr('share_csv')),
                onTap: () async {
                  Navigator.pop(ctx);
                  await sharingService.shareCsv(
                    reportType: ReportType.inventoryValuation,
                    title: title,
                    valuationData: _reportData!,
                  );
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.print_outlined),
                title: Text(ctx.tr('print')),
                onTap: () async {
                  Navigator.pop(ctx);
                  await sharingService.printDocument(
                    reportType: ReportType.inventoryValuation,
                    title: title,
                    restaurantName: restaurantName,
                    valuationData: _reportData!,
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
        title: Text(context.tr('valuation')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: context.tr('refresh'),
            onPressed: _isLoading ? null : _generateReport,
          ),
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: context.tr('share_report'),
            onPressed: _reportData != null ? _shareReport : null,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _reportData == null
              ? EmptyState(
                  icon: Icons.assessment_outlined,
                  title: context.tr('no_valuation_data'),
                  message: context.tr('no_valuation_msg'),
                )
              : _buildReportContent(muted),
    );
  }

  Widget _buildReportContent(Color muted) {
    final totalValue = (_reportData!['totalValue'] as num?)?.toDouble() ?? 0.0;
    final itemCount = (_reportData!['itemCount'] as int?) ?? 0;
    final unvaluedCount = (_reportData!['unvaluedCount'] as int?) ?? 0;
    final generatedAt =
        (_reportData!['generatedAt'] as DateTime?) ?? DateTime.now();
    final items = _reportData!['items'] as List<InventoryItem>;
    final theme = Theme.of(context);
    final lang = context.langCode;
    final average = itemCount > 0 ? totalValue / itemCount : 0.0;

    return RefreshIndicator(
      onRefresh: _generateReport,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  theme.colorScheme.primary,
                  theme.colorScheme.secondary,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 18,
                      color:
                          theme.colorScheme.onPrimary.withValues(alpha: 0.85),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr('current_inventory_value_at', {
                          'date':
                              DateFormat.yMd(lang).add_Hm().format(generatedAt),
                        }),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onPrimary
                              .withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  withCurrency(totalValue.toStringAsFixed(2)),
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    color: theme.colorScheme.onPrimary,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _buildSummaryStat(
                        label: context.tr('valued_products'),
                        value: itemCount.toString(),
                        onPrimary: theme.colorScheme.onPrimary,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 34,
                      color:
                          theme.colorScheme.onPrimary.withValues(alpha: 0.20),
                    ),
                    Expanded(
                      child: _buildSummaryStat(
                        label: context.tr('avg_per_product'),
                        value: withCurrency(average.toStringAsFixed(2)),
                        onPrimary: theme.colorScheme.onPrimary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (unvaluedCount > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.amber.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.amber.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded,
                      size: 18, color: AppColors.amber),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.trPlural('unvalued_products_note', unvaluedCount),
                      style: const TextStyle(fontSize: 12, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          SectionHeader(
            title: context.tr('detail_by_product'),
            subtitle: context.trPlural('valued_sorted_subtitle', itemCount),
          ),
          if (items.isEmpty)
            EmptyState(
              icon: Icons.monetization_on_outlined,
              title: context.tr('no_priced_products_title'),
              message: context.tr('no_priced_products_msg'),
            )
          else
            ...items.map((item) {
              final unitCost =
                  item.averageCostPrice ?? item.lastPurchasePrice ?? 0;
              final value = unitCost * item.quantity;

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(13),
                  child: Row(
                    children: [
                      const TintedIcon(
                        icon: Icons.inventory_2_outlined,
                        size: 42,
                        iconSize: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.productName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              context.tr('item_unit_cost_line', {
                                'qty': item.quantity,
                                'unit': item.inventoryUnit,
                                'cost':
                                    withCurrency(unitCost.toStringAsFixed(2)),
                              }),
                              style: TextStyle(fontSize: 12, color: muted),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        withCurrency(value.toStringAsFixed(2)),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.primary,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildSummaryStat({
    required String label,
    required String value,
    required Color onPrimary,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: onPrimary.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: onPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
