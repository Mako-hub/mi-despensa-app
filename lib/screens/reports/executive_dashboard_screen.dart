import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/currency.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/utils/item_costs.dart';

class ExecutiveDashboardScreen extends StatefulWidget {
  final String restaurantId;

  const ExecutiveDashboardScreen({super.key, required this.restaurantId});

  @override
  State<ExecutiveDashboardScreen> createState() =>
      _ExecutiveDashboardScreenState();
}

class _DashboardStats {
  final int itemCount;
  final double totalValue;
  final int lowStock;
  final int outOfService;
  final int maintenance;
  final Map<String, double> byLocation;
  final Map<String, double> byCategory;

  const _DashboardStats({
    required this.itemCount,
    required this.totalValue,
    required this.lowStock,
    required this.outOfService,
    required this.maintenance,
    required this.byLocation,
    required this.byCategory,
  });
}

class _ExecutiveDashboardScreenState extends State<ExecutiveDashboardScreen> {
  int _days = 30;
  bool _loading = true;
  bool _hasLoaded = false;
  bool _refreshing = false;
  String? _error;
  double _wasteCost = 0;
  int _wasteEvents = 0;
  Map<String, double> _wasteByReason = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMetrics());
  }

  Future<void> _loadMetrics() async {
    final lang = context.langCodeRead;
    final firstLoad = !_hasLoaded;
    setState(() {
      if (firstLoad) _loading = true;
      _refreshing = true;
      _error = null;
    });
    try {
      final firestore = Provider.of<FirestoreService>(context, listen: false);
      final inv =
          Provider.of<InventoryManagementProvider>(context, listen: false);
      final cat = Provider.of<ProductCatalogProvider>(context, listen: false);

      final canSeeCosts = context.read<AppConfigProvider>().canSeeCosts;
      final now = DateTime.now();
      final since = now.subtract(Duration(days: _days));
      final recorded = canSeeCosts
          ? firestore.getRecordedLosses(widget.restaurantId, since, now)
          : Future.value(const <String, double>{});
      final results = await Future.wait([
        if (inv.inventoryItems.isEmpty)
          inv.loadInventoryItems(widget.restaurantId,
              withCosts: context.read<AppConfigProvider>().canSeeCosts),
        if (inv.locations.isEmpty)
          inv.loadLocationsForRestaurant(widget.restaurantId),
        if (cat.categories.isEmpty) cat.loadCategories(widget.restaurantId),
        recorded,
        firestore.getActivityLogs(
          restaurantId: widget.restaurantId,
          startDate: since,
          endDate: now,
        ),
      ]);

      final logs = results.last as List<ActivityLogEntry>;
      final losses = await recorded;
      final itemsById = {for (final item in inv.inventoryItems) item.id: item};
      double loss = 0;
      int events = 0;
      final byReason = <String, double>{};

      for (final log in logs) {
        if (log.eventType == 'WASTE_OR_BREAKAGE') {
          events++;
          final est = canSeeCosts ? wasteLoss(log, losses, itemsById) : 0.0;
          final rawReason = (log.details['reason'] ?? '').toString();
          final reason = rawReason.isEmpty
              ? AppStrings.translate(lang, 'other')
              : HospitalityPresets.wasteReasonLabel(rawReason, lang);
          loss += est;
          byReason[reason] = (byReason[reason] ?? 0) + est;
        }
      }

      if (!mounted) return;
      setState(() {
        _wasteCost = loss;
        _wasteEvents = events;
        _wasteByReason = byReason;
        final loadErrors = [inv.error, cat.error]
            .whereType<String>()
            .where((message) => message.isNotEmpty)
            .toList();
        if (loadErrors.isNotEmpty) _error = loadErrors.join('\n');
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            AppStrings.translate(lang, 'metrics_load_error', {'error': e}));
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _hasLoaded = true;
          _refreshing = false;
        });
      }
    }
  }

  _DashboardStats _computeStats(
    BuildContext context,
    InventoryManagementProvider inv,
    ProductCatalogProvider cat,
  ) {
    final items = inv.inventoryItems;
    final locNames = {for (final l in inv.locations) l.id: l.name};
    final catNames = {for (final c in cat.categories) c.id: c.name};

    double totalValue = 0;
    int lowStock = 0;
    int out86 = 0;
    int maintenance = 0;
    final valueByLocation = <String, double>{};
    final valueByCategory = <String, double>{};

    for (final item in items) {
      final val = (item.averageCostPrice ?? item.lastPurchasePrice ?? 0) *
          item.quantity;
      totalValue += val;
      if (item.quantity <= 0 || item.isOutOfService86) out86++;
      if (item.quantity > 0 && item.quantity < item.minimumStockLevel) {
        lowStock++;
      }
      if (item.equipmentStatus == EquipmentStatus.maintenance) {
        maintenance++;
      }
      final locLabel =
          locNames[item.locationId] ?? context.tr('no_location_short');
      valueByLocation[locLabel] = (valueByLocation[locLabel] ?? 0) + val;
      final catLabel =
          catNames[item.categoryId] ?? context.tr('no_category_short');
      valueByCategory[catLabel] = (valueByCategory[catLabel] ?? 0) + val;
    }

    return _DashboardStats(
      itemCount: items.length,
      totalValue: totalValue,
      lowStock: lowStock,
      outOfService: out86,
      maintenance: maintenance,
      byLocation: valueByLocation,
      byCategory: valueByCategory,
    );
  }

  @override
  Widget build(BuildContext context) {
    final embedded = WebShellScope.isEmbedded(context);

    if (embedded) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            WebPageHeader(
              title: context.tr('dashboard_title'),
              subtitle: context.tr('dashboard_subtitle'),
              actions: [
                Tooltip(
                  message: context.tr('waste_period'),
                  child: WebSegmentedControl<int>(
                    segments: const [
                      WebSegment(value: 7, label: '7d'),
                      WebSegment(value: 30, label: '30d'),
                      WebSegment(value: 90, label: '90d'),
                    ],
                    selected: _days,
                    onChanged: (days) {
                      setState(() => _days = days);
                      _loadMetrics();
                    },
                  ),
                ),
                if (_refreshing)
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    child: const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  WebIconButton(
                    icon: Icons.refresh_rounded,
                    tooltip: context.tr('refresh'),
                    onPressed: _loadMetrics,
                  ),
              ],
            ),
            Expanded(
              child: (_loading && !_hasLoaded)
                  ? _buildWebSkeleton(context)
                  : Consumer2<InventoryManagementProvider,
                      ProductCatalogProvider>(
                      builder: (context, inv, cat, _) {
                        final stats = _computeStats(context, inv, cat);
                        return _buildWebContent(context, stats);
                      },
                    ),
            ),
          ],
        ),
      );
    }

    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('dashboard_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadMetrics,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Consumer2<InventoryManagementProvider, ProductCatalogProvider>(
              builder: (context, inv, cat, _) {
                final stats = _computeStats(context, inv, cat);
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
                    if (_error != null) ...[
                      _buildErrorBanner(context),
                      const SizedBox(height: 14),
                    ],
                    Row(
                      children: [
                        Text(context.tr('waste_period'),
                            style: TextStyle(fontSize: 12, color: muted)),
                        const SizedBox(width: 8),
                        WebSegmentedControl<int>(
                          segments: const [
                            WebSegment(value: 7, label: '7d'),
                            WebSegment(value: 30, label: '30d'),
                            WebSegment(value: 90, label: '90d'),
                          ],
                          selected: _days,
                          onChanged: (days) {
                            setState(() => _days = days);
                            _loadMetrics();
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildMetricsGrid(stats),
                    if (context.watch<AppConfigProvider>().canSeeCosts) ...[
                      const SizedBox(height: 18),
                      _buildBreakdownCard(
                        context,
                        title: context.tr('value_by_location'),
                        icon: Icons.place_outlined,
                        data: stats.byLocation,
                        total: stats.totalValue,
                        barColor: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 12),
                      _buildBreakdownCard(
                        context,
                        title: context.tr('value_by_category'),
                        icon: Icons.category_outlined,
                        data: stats.byCategory,
                        total: stats.totalValue,
                        barColor: AppColors.forestMid,
                      ),
                      if (_wasteByReason.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _buildBreakdownCard(
                          context,
                          title:
                              '${context.tr('waste_by_reason')} (${context.tr('days_suffix', {
                                'days': '$_days'
                              })})',
                          icon: Icons.trending_down_rounded,
                          data: _wasteByReason,
                          total: _wasteCost,
                          barColor: AppColors.danger,
                        ),
                      ],
                    ],
                  ],
                );
              },
            ),
    );
  }

  Widget _buildWebContent(BuildContext context, _DashboardStats stats) {
    final theme = Theme.of(context);
    final shell = WebShellScope.maybeOf(context);

    return ListView(
      padding: WebColors.pagePadding,
      children: [
        if (_error != null) ...[
          _buildErrorBanner(context),
          const SizedBox(height: WebColors.gap),
        ],
        _buildWebMetricsGrid(stats),
        const SizedBox(height: WebColors.sectionGap),
        if (stats.itemCount == 0) ...[
          _buildInventoryCta(context, shell),
          const SizedBox(height: WebColors.sectionGap),
        ],
        if (context.watch<AppConfigProvider>().canSeeCosts)
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = WebColors.gap;
              final columns = constraints.maxWidth >= 860 ? 2 : 1;
              final width =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              final cards = <Widget>[
                _buildBreakdownCard(
                  context,
                  title: context.tr('value_by_location'),
                  icon: Icons.place_outlined,
                  data: stats.byLocation,
                  total: stats.totalValue,
                  barColor: theme.colorScheme.primary,
                ),
                _buildBreakdownCard(
                  context,
                  title: context.tr('value_by_category'),
                  icon: Icons.category_outlined,
                  data: stats.byCategory,
                  total: stats.totalValue,
                  barColor: AppColors.forestMid,
                ),
                if (_wasteByReason.isNotEmpty)
                  _buildBreakdownCard(
                    context,
                    title:
                        '${context.tr('waste_by_reason')} (${context.tr('days_suffix', {
                          'days': '$_days'
                        })})',
                    icon: Icons.trending_down_rounded,
                    data: _wasteByReason,
                    total: _wasteCost,
                    barColor: AppColors.danger,
                  ),
              ];
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final card in cards) SizedBox(width: width, child: card),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _buildInventoryCta(BuildContext context, WebShellScope? shell) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = webMuted(context);
    final canNavigate = shell?.onNavigate != null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.primary.withValues(alpha: isDark ? 0.16 : 0.09),
            theme.colorScheme.primary.withValues(alpha: isDark ? 0.06 : 0.025),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color:
              theme.colorScheme.primary.withValues(alpha: isDark ? 0.3 : 0.16),
        ),
      ),
      child: Row(
        children: [
          const TintedIcon(
            icon: Icons.inventory_2_outlined,
            size: 42,
            iconSize: 20,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.tr('inventory_empty_title'),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.tr('inventory_empty_msg'),
                  style: TextStyle(fontSize: 12.5, color: muted, height: 1.35),
                ),
              ],
            ),
          ),
          if (canNavigate) ...[
            const SizedBox(width: 14),
            FilledButton.icon(
              onPressed: () => shell!.onNavigate!(1),
              icon: const Icon(Icons.arrow_forward_rounded, size: 17),
              label: Text(context.tr('web_go_inventory')),
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorBanner(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.danger.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_error!, style: const TextStyle(fontSize: 12)),
          ),
          TextButton(
            onPressed: _loadMetrics,
            child: Text(context.tr('retry')),
          ),
        ],
      ),
    );
  }

  Widget _buildWebMetricsGrid(_DashboardStats stats) {
    final cards = _buildKpiCards(stats);
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 7.0;
        // En escritorio, siempre en una sola fila.
        final columns = constraints.maxWidth >= 700 ? cards.length : 2;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: width, child: card),
          ],
        );
      },
    );
  }

  Widget _buildMetricsGrid(_DashboardStats stats) {
    final cards = _buildKpiCards(stats);
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final columns = constraints.maxWidth >= 700 ? cards.length : 2;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        // Si sobra una, la primera ocupa toda la fila y no queda un hueco.
        final wideFirst = cards.length % columns == 1;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (index, card) in cards.indexed)
              SizedBox(
                width: index == 0 && wideFirst ? constraints.maxWidth : width,
                child: card,
              ),
          ],
        );
      },
    );
  }

  List<Widget> _buildKpiCards(_DashboardStats stats) {
    final theme = Theme.of(context);
    final canSeeCosts = context.watch<AppConfigProvider>().canSeeCosts;
    return [
      if (canSeeCosts)
        _KpiCard(
          title: context.tr('stock_value'),
          value: withCurrency(stats.totalValue.toStringAsFixed(0)),
          subtitle: '${stats.itemCount} ${context.tr('items_count')}',
          color: theme.colorScheme.primary,
          icon: Icons.account_balance_wallet_outlined,
          highlight: false,
        ),
      _KpiCard(
        title: '${context.tr('waste')} (${context.tr('days_suffix', {
              'days': '$_days'
            })})',
        value: canSeeCosts
            ? withCurrency(_wasteCost.toStringAsFixed(0))
            : '$_wasteEvents',
        subtitle: canSeeCosts
            ? '$_wasteEvents ${context.tr('events_count')}'
            : context.tr('events_count'),
        color: AppColors.danger,
        icon: Icons.trending_down_rounded,
        highlight: canSeeCosts ? _wasteCost > 0 : _wasteEvents > 0,
      ),
      _KpiCard(
        title: context.tr('filter_low'),
        value: stats.lowStock.toString(),
        subtitle: context.tr('low_stock_replenish'),
        color: AppColors.amber,
        icon: Icons.warning_amber_rounded,
        highlight: stats.lowStock > 0,
      ),
      _KpiCard(
        title: context.tr('out_of_service'),
        value: stats.outOfService.toString(),
        subtitle: context.tr('out_of_service_subtitle'),
        color: AppColors.danger,
        icon: Icons.remove_shopping_cart_outlined,
        highlight: stats.outOfService > 0,
      ),
      _KpiCard(
        title: context.tr('in_maintenance'),
        value: stats.maintenance.toString(),
        subtitle: context.tr('maintenance_subtitle'),
        color: AppColors.info,
        icon: Icons.build_outlined,
        highlight: stats.maintenance > 0,
      ),
    ];
  }

  Widget _buildWebSkeleton(BuildContext context) {
    return ListView(
      padding: WebColors.pagePadding,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = WebColors.gap;
            final columns = constraints.maxWidth >= 700 ? 5 : 2;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < columns; i++)
                  SizedBox(
                    width: width,
                    child: const WebHoverCard(
                      lift: false,
                      padding:
                          EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                  child: WebSkeleton(height: 10, radius: 4)),
                              SizedBox(width: 8),
                              WebSkeleton(width: 18, height: 18, radius: 5),
                            ],
                          ),
                          SizedBox(height: 2),
                          WebSkeleton(width: 88, height: 22, radius: 6),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: WebColors.sectionGap),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = WebColors.gap;
            final columns = constraints.maxWidth >= 860 ? 2 : 1;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < columns; i++)
                  SizedBox(
                    width: width,
                    child: const WebHoverCard(
                      lift: false,
                      padding: WebColors.cardPadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              WebSkeleton(width: 28, height: 28, radius: 6),
                              SizedBox(width: 8),
                              WebSkeleton(width: 140, height: 13, radius: 5),
                            ],
                          ),
                          SizedBox(height: 14),
                          WebSkeleton(height: 12, radius: 5),
                          SizedBox(height: 10),
                          WebSkeleton(height: 7, radius: 4),
                          SizedBox(height: 12),
                          WebSkeleton(height: 12, radius: 5),
                          SizedBox(height: 10),
                          WebSkeleton(height: 7, radius: 4),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildBreakdownCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Map<String, double> data,
    required double total,
    required Color barColor,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = webMuted(context);

    final entries = data.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final visible = entries.take(6).toList();

    return WebHoverCard(
      padding: const EdgeInsets.all(10),
      lift: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 15, color: barColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
              if (visible.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  withCurrency(total.toStringAsFixed(0)),
                  style: webTabular(
                    TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: muted,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (visible.isEmpty)
            WebEmptyPanel(
              icon: Icons.insert_chart_outlined_rounded,
              title: context.tr('no_valued_data'),
              minHeight: 160,
            )
          else
            for (var i = 0; i < visible.length; i++)
              Padding(
                padding: EdgeInsets.only(
                  bottom: i == visible.length - 1 ? 0 : 15,
                ),
                child: _BreakdownRow(
                  label: visible[i].key,
                  value: visible[i].value,
                  ratio: total > 0
                      ? (visible[i].value / total).clamp(0.0, 1.0)
                      : 0.0,
                  color: barColor,
                ),
              ),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final Color color;
  final IconData icon;
  final bool highlight;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
    required this.icon,
    required this.highlight,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = webMuted(context);

    return WebHoverCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      lift: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: muted,
                    letterSpacing: 0.06,
                  ),
                ),
              ),
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Icon(icon, size: 12, color: color),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                maxLines: 1,
                style: webTabular(
                  TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.03,
                    height: 1.1,
                    color: highlight ? color : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Tooltip(
                  message: subtitle,
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: muted),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  final String label;
  final double value;
  final double ratio;
  final Color color;

  const _BreakdownRow({
    required this.label,
    required this.value,
    required this.ratio,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final track =
        theme.colorScheme.onSurface.withValues(alpha: isDark ? 0.1 : 0.07);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              withCurrency(value.toStringAsFixed(0)),
              style: webTabular(
                const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 46,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: isDark ? 0.18 : 0.1),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                '${(ratio * 100).toStringAsFixed(0)}%',
                style: webTabular(
                  TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
            height: 7,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: ratio),
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (context, animated, _) => Stack(
                children: [
                  Positioned.fill(
                    child: Container(color: track),
                  ),
                  FractionallySizedBox(
                    widthFactor: animated,
                    child: Container(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
