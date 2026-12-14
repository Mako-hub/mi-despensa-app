import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class ExecutiveDashboardScreen extends StatefulWidget {
  final String restaurantId;

  const ExecutiveDashboardScreen({super.key, required this.restaurantId});

  @override
  State<ExecutiveDashboardScreen> createState() =>
      _ExecutiveDashboardScreenState();
}

class _ExecutiveDashboardScreenState extends State<ExecutiveDashboardScreen> {
  int _days = 30;
  bool _loading = true;
  double _wasteCost = 0;
  int _wasteEvents = 0;
  Map<String, double> _wasteByReason = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMetrics());
  }

  Future<void> _loadMetrics() async {
    setState(() => _loading = true);
    try {
      final firestore = Provider.of<FirestoreService>(context, listen: false);
      final inv =
          Provider.of<InventoryManagementProvider>(context, listen: false);
      final cat = Provider.of<ProductCatalogProvider>(context, listen: false);

      final now = DateTime.now();
      final results = await Future.wait([
        if (inv.inventoryItems.isEmpty)
          inv.loadInventoryItems(widget.restaurantId),
        if (inv.locations.isEmpty)
          inv.loadLocationsForRestaurant(widget.restaurantId),
        if (cat.categories.isEmpty) cat.loadCategories(widget.restaurantId),
        firestore.getActivityLogs(
          restaurantId: widget.restaurantId,
          startDate: now.subtract(Duration(days: _days)),
          endDate: now,
        ),
      ]);

      final logs = results.last as List<ActivityLogEntry>;
      double loss = 0;
      int events = 0;
      final byReason = <String, double>{};

      for (final log in logs) {
        if (log.eventType == 'WASTE_OR_BREAKAGE') {
          events++;
          final est = (log.details['estimatedLoss'] as num?)?.toDouble() ?? 0.0;
          final reason = (log.details['reason'] ?? 'Otro').toString();
          loss += est;
          byReason[reason] = (byReason[reason] ?? 0) + est;
        }
      }

      if (!mounted) return;
      setState(() {
        _wasteCost = loss;
        _wasteEvents = events;
        _wasteByReason = byReason;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Panel Ejecutivo'),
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
                  final val =
                      (item.averageCostPrice ?? item.lastPurchasePrice ?? 0) *
                          item.quantity;
                  totalValue += val;
                  if (item.quantity <= 0 || item.isOutOfService86) out86++;
                  if (item.quantity > 0 &&
                      item.quantity < item.minimumStockLevel) {
                    lowStock++;
                  }
                  if (item.equipmentStatus == EquipmentStatus.maintenance) {
                    maintenance++;
                  }
                  final locLabel = locNames[item.locationId] ?? 'Sin ubicación';
                  valueByLocation[locLabel] =
                      (valueByLocation[locLabel] ?? 0) + val;
                  final catLabel =
                      catNames[item.categoryId] ?? 'Sin categoría';
                  valueByCategory[catLabel] =
                      (valueByCategory[catLabel] ?? 0) + val;
                }

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
                    Row(
                      children: [
                        Text('Período de mermas:',
                            style: TextStyle(fontSize: 12, color: muted)),
                        const SizedBox(width: 8),
                        for (final d in const [7, 30, 90])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text('${d}d'),
                              selected: _days == d,
                              onSelected: (_) {
                                if (_days == d) return;
                                setState(() => _days = d);
                                _loadMetrics();
                              },
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _kpiCard(
                            context,
                            title: 'Valor en stock',
                            value: '\$${totalValue.toStringAsFixed(0)}',
                            subtitle: '${items.length} artículos',
                            color: theme.colorScheme.primary,
                            icon: Icons.account_balance_wallet_outlined,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _kpiCard(
                            context,
                            title: 'Mermas ($_days d)',
                            value: '\$${_wasteCost.toStringAsFixed(0)}',
                            subtitle: '$_wasteEvents eventos',
                            color: AppColors.danger,
                            icon: Icons.trending_down_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _miniStat('86 / Agotados', out86.toString(),
                              AppColors.danger),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _miniStat('Stock bajo', lowStock.toString(),
                              AppColors.amber),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _miniStat('En taller', maintenance.toString(),
                              AppColors.info),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _buildBreakdownCard(
                      'Valor por ubicación',
                      valueByLocation,
                      totalValue,
                      theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 14),
                    _buildBreakdownCard(
                      'Valor por categoría',
                      valueByCategory,
                      totalValue,
                      AppColors.forestMid,
                    ),
                    if (_wasteByReason.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _buildBreakdownCard(
                        'Mermas y roturas por motivo ($_days d)',
                        _wasteByReason,
                        _wasteCost,
                        AppColors.danger,
                      ),
                    ],
                  ],
                );
              },
            ),
    );
  }

  Widget _kpiCard(
    BuildContext context, {
    required String title,
    required String value,
    required String subtitle,
    required Color color,
    required IconData icon,
  }) {
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TintedIcon(icon: icon, color: color, size: 38, iconSize: 20),
            const SizedBox(height: 10),
            Text(title, style: TextStyle(fontSize: 12, color: muted)),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(fontSize: 11, color: muted)),
          ],
        ),
      ),
    );
  }

  Widget _miniStat(String label, String value, Color color) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, color: color),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBreakdownCard(
    String title,
    Map<String, double> data,
    double total,
    Color barColor,
  ) {
    final entries = data.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            if (entries.isEmpty)
              const Text('Sin datos valorados todavía.',
                  style: TextStyle(fontSize: 12.5))
            else
              ...entries.take(6).map((e) {
                final ratio = total > 0 ? (e.value / total).clamp(0.0, 1.0) : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              e.key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            '\$${e.value.toStringAsFixed(0)} (${(ratio * 100).toStringAsFixed(0)}%)',
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 7,
                          color: barColor,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
