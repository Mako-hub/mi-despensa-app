import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class ExpiryReportScreen extends StatefulWidget {
  final String restaurantId;

  const ExpiryReportScreen({super.key, required this.restaurantId});

  @override
  State<ExpiryReportScreen> createState() => _ExpiryReportScreenState();
}

class _ExpiryReportScreenState extends State<ExpiryReportScreen> {
  static const List<int> _thresholds = [7, 15, 30, 60];
  int _daysThreshold = 15;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _generateReport());
  }

  Future<void> _generateReport() async {
    final provider = Provider.of<ReportingProvider>(context, listen: false);
    await provider.generateExpiryReport(widget.restaurantId, _daysThreshold);
  }

  Future<void> _shareReport() async {
    final reportingProvider =
        Provider.of<ReportingProvider>(context, listen: false);
    final sharingService = Provider.of<SharingService>(context, listen: false);
    final appConfigProvider =
        Provider.of<AppConfigProvider>(context, listen: false);
    final lang = context.langCodeRead;

    final reportData = reportingProvider.expiryReport;
    if (reportData == null || reportData.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('no_data_to_share'))),
      );
      return;
    }

    final restaurantName = appConfigProvider.selectedRestaurant?.name ??
        context.trRead('restaurant_fallback');
    final title = AppStrings.translate(lang, 'expiry_report_title', {
      'days': _daysThreshold,
      'name': restaurantName,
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
                    reportType: ReportType.expiry,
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
                    reportType: ReportType.expiry,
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
                    reportType: ReportType.expiry,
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
    final lang = context.langCode;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('expiry')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: context.tr('refresh'),
            onPressed: _generateReport,
          ),
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: context.tr('share_report'),
            onPressed: _shareReport,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: Row(
              children: [
                Text(
                  context.tr('horizon_label'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _thresholds.map((days) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label:
                                Text(context.tr('days_suffix', {'days': days})),
                            selected: _daysThreshold == days,
                            onSelected: (_) {
                              if (_daysThreshold == days) return;
                              setState(() => _daysThreshold = days);
                              _generateReport();
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Consumer<ReportingProvider>(
              builder: (context, provider, _) {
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

                final items = provider.expiryReport;
                if (items == null || items.isEmpty) {
                  return EmptyState(
                    icon: Icons.event_available_outlined,
                    title: context.tr('no_expiring_title'),
                    message:
                        context.tr('no_expiring_msg', {'days': _daysThreshold}),
                  );
                }

                final now = DateTime.now();
                final today = DateTime(now.year, now.month, now.day);
                final expiredCount = items
                    .where((i) =>
                        i.expiryDate != null &&
                        i.expiryDate!.toDate().isBefore(today))
                    .length;
                final soonCount = items.length - expiredCount;

                return Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: (expiredCount > 0
                                ? AppColors.danger
                                : AppColors.amber)
                            .withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: (expiredCount > 0
                                  ? AppColors.danger
                                  : AppColors.amber)
                              .withValues(alpha: 0.24),
                        ),
                      ),
                      child: Row(
                        children: [
                          TintedIcon(
                            icon: expiredCount > 0
                                ? Icons.error_outline_rounded
                                : Icons.schedule_rounded,
                            color: expiredCount > 0
                                ? AppColors.danger
                                : AppColors.amber,
                            size: 46,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.tr('expiry_banner', {
                                    'expired': expiredCount,
                                    'soon': soonCount,
                                  }),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  context.tr('expiry_banner_sub'),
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
                          final expDate = item.expiryDate!.toDate();
                          final daysLeft = expDate.difference(today).inDays;
                          final isExpired = daysLeft < 0;
                          final accent =
                              isExpired ? AppColors.danger : AppColors.amber;
                          final badgeText = isExpired
                              ? context.tr(
                                  'expired_days_ago', {'days': daysLeft.abs()})
                              : daysLeft == 0
                                  ? context.tr('status_expires_today')
                                  : context.tr(
                                      'expires_in_days', {'days': daysLeft});

                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 5),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  TintedIcon(
                                    icon: isExpired
                                        ? Icons.event_busy_outlined
                                        : Icons.event_outlined,
                                    color: accent,
                                    size: 44,
                                  ),
                                  const SizedBox(width: 13),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                        const SizedBox(height: 4),
                                        Text(
                                          context.tr('expiry_item_line', {
                                            'qty': item.quantity,
                                            'unit': item.inventoryUnit,
                                            'date': DateFormat.yMd(lang)
                                                .format(expDate),
                                          }),
                                          style: TextStyle(
                                              fontSize: 12, color: muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  StatusPill(
                                    label: badgeText,
                                    color: accent,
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
          ),
        ],
      ),
    );
  }
}
