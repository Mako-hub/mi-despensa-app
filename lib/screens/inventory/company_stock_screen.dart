import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/company_summary.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/request_actions.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

/// Cuánto hay de cada producto en cada local de la empresa, en Android. Desde
/// acá se le pide a otro local lo que falta en este.
class CompanyStockScreen extends StatefulWidget {
  final String restaurantId;

  const CompanyStockScreen({super.key, required this.restaurantId});

  @override
  State<CompanyStockScreen> createState() => _CompanyStockScreenState();
}

class _CompanyStockScreenState extends State<CompanyStockScreen> {
  /// Artículos de los otros locales. Los de este llegan solos.
  Map<String, List<InventoryItem>>? _others;
  bool _failed = false;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final firestore = context.read<FirestoreService>();
    final venues = context.read<InventoryManagementProvider>().otherVenues;
    try {
      final others = await firestore.getCompanyStock(
          widget.restaurantId, [for (final venue in venues) venue.id]);
      if (!mounted) return;
      setState(() {
        _others = others;
        _failed = false;
      });
    } catch (e) {
      debugPrint('Failed to load company stock: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _retry() {
    setState(() {
      _others = null;
      _failed = false;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('inventory_scope_company'))),
        body: _buildBody(context),
      );

  Widget _buildBody(BuildContext context) {
    if (_failed) {
      return EmptyState(
        icon: Icons.cloud_off_rounded,
        title: context.tr('company_stock_error'),
        action: OutlinedButton(
          onPressed: _retry,
          child: Text(context.tr('refresh')),
        ),
      );
    }
    final others = _others;
    if (others == null) return const Center(child: CircularProgressIndicator());

    final inventory = context.watch<InventoryManagementProvider>();
    final venues = {
      widget.restaurantId:
          context.watch<AppConfigProvider>().selectedRestaurant?.name ?? '',
      for (final venue in inventory.otherVenues) venue.id: venue.name,
    };
    final rows = companyProducts({
      widget.restaurantId: inventory.inventoryItems,
      ...others,
    }, search: _search);
    final waiting = RequestActions(widget.restaurantId).waiting(inventory);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: TextField(
            decoration: InputDecoration(
              hintText: context.tr('search_hint'),
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
            ),
            onChanged: (text) => setState(() => _search = text),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              itemCount: rows.isEmpty ? 1 : rows.length,
              itemBuilder: (_, index) => rows.isEmpty
                  ? EmptyState(
                      icon: Icons.search_off_rounded,
                      title: context.trRead('no_results_title'),
                    )
                  : _buildProduct(rows[index], venues, inventory,
                      waiting: waiting.contains(rows[index].id)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProduct(
    CompanyProduct product,
    Map<String, String> venues,
    InventoryManagementProvider inventory, {
    required bool waiting,
  }) {
    final sources = RequestActions.sourcesOf(product, inventory);
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  for (final MapEntry(key: id, value: name) in venues.entries)
                    if (product.quantities[id] case final quantity?)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          '$name: ${formatQuantity(quantity)} ${product.unit}',
                          style: TextStyle(
                            fontSize: 13,
                            color: quantity > 0 ? muted : AppColors.danger,
                          ),
                        ),
                      ),
                  if (!waiting && sources.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => RequestActions(widget.restaurantId)
                          .ask(context, product, sources),
                      child: Text(context.trRead('request_btn')),
                    ),
                  ],
                ],
              ),
            ),
            if (waiting) ...[
              const SizedBox(width: 8),
              StatusPill(
                label: context.trRead('request_waiting'),
                color: AppColors.amber,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
