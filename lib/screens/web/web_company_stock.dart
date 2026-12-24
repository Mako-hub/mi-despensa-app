import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/company_summary.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/request_actions.dart';

/// Inventario visto como empresa: cuánto hay de cada producto y en qué local.
/// Desde acá se le pide a otro local lo que falta en este.
class WebCompanyStock extends StatefulWidget {
  final String restaurantId;

  const WebCompanyStock({super.key, required this.restaurantId});

  @override
  State<WebCompanyStock> createState() => _WebCompanyStockState();
}

class _WebCompanyStockState extends State<WebCompanyStock> {
  final _table = WebTableController<CompanyProduct>();

  /// Artículos de los otros locales. Los de este llegan solos.
  Map<String, List<InventoryItem>>? _others;
  String? _error;
  bool _loading = false;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final firestore = context.read<FirestoreService>();
    final venues = context.read<InventoryManagementProvider>().otherVenues;
    setState(() => _loading = true);
    try {
      final others = await firestore.getCompanyStock(
          widget.restaurantId, [for (final venue in venues) venue.id]);
      if (!mounted) return;
      setState(() {
        _others = others;
        _error = null;
      });
    } catch (e) {
      debugPrint('Failed to load company stock: $e');
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryManagementProvider>();
    final venueName =
        context.watch<AppConfigProvider>().selectedRestaurant?.name ?? '';
    final others = _others;
    if (_error case final error?) {
      return WebTablePage(
        toolbar: [_buildRefresh()],
        child: WebTableEmpty(
          icon: Icons.cloud_off_rounded,
          title: context.tr('company_stock_error'),
          message: error,
        ),
      );
    }
    if (others == null) return const WebTableLoading();

    final rows = companyProducts({
      widget.restaurantId: inventory.inventoryItems,
      ...others,
    }, search: _search);
    final waiting = {
      for (final request in inventory.requests)
        if (request.isOpen && !request.isForVenue(widget.restaurantId))
          '${request.productId}/${request.unit}',
    };
    return WebTablePage(
      toolbar: [
        WebSearchField(
          width: 280,
          onChanged: (text) => setState(() => _search = text),
        ),
        _buildRefresh(),
        WebStat(label: context.tr('web_showing'), value: '${rows.length}'),
      ],
      child: WebCompanyProductsTable(
        controller: _table,
        rows: rows,
        venues: {
          widget.restaurantId: venueName,
          for (final venue in inventory.otherVenues) venue.id: venue.name,
        },
        action: (row) {
          final sources = {
            for (final venue in inventory.otherVenues)
              if (row.quantities[venue.id] case final available?
                  when available > 0)
                venue: available,
          };
          if (waiting.contains(row.id)) {
            return WebToneText(context.tr('request_waiting'),
                tone: WebTone.warning);
          }
          if (sources.isEmpty) return const SizedBox.shrink();
          return WebRowButton(
            label: context.tr('request_btn'),
            onPressed: () => RequestActions(widget.restaurantId)
                .ask(this.context, row, sources),
          );
        },
      ),
    );
  }

  Widget _buildRefresh() => WebButton(
        dense: true,
        icon: Icons.refresh_rounded,
        label: context.tr('refresh'),
        enabled: !_loading,
        onPressed: _load,
      );
}

/// Cuánto hay de cada producto en cada local.
class WebCompanyProductsTable extends StatelessWidget {
  /// Con más locales, sus cantidades van juntas en una sola columna.
  static const _maxVenueColumns = 6;

  final WebTableController<CompanyProduct> controller;
  final List<CompanyProduct> rows;

  /// Nombre de cada local por id, en el orden de las columnas.
  final Map<String, String> venues;
  final Widget Function(CompanyProduct row)? action;

  const WebCompanyProductsTable({
    super.key,
    required this.controller,
    required this.rows,
    required this.venues,
    this.action,
  });

  static String? _quantity(CompanyProduct row, double? value) =>
      value == null ? null : '${formatQuantity(value)} ${row.unit}';

  String _byVenue(CompanyProduct row) => [
        for (final MapEntry(key: id, value: name) in venues.entries)
          if (row.quantities[id] case final value?)
            '$name: ${formatQuantity(value)}',
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return WebTableEmpty(
        icon: Icons.search_off_rounded,
        title: context.tr('no_results_title'),
      );
    }
    return WebDataTable<CompanyProduct>(
      controller: controller,
      rows: rows,
      idOf: (row) => row.id,
      columns: [
        WebColumn(
          label: context.tr('web_inv_col_product'),
          flex: 3,
          sortKey: (row) => InventoryQuery.fold(row.name),
          text: (row) => row.name,
          cell: (context, row) =>
              WebCellText(row.name, strong: true, tooltip: true),
        ),
        if (venues.length <= _maxVenueColumns)
          for (final MapEntry(key: id, value: name) in venues.entries)
            WebColumn(
              label: name,
              flex: 2,
              alignEnd: true,
              sortKey: (row) => row.quantities[id],
              text: (row) => _quantity(row, row.quantities[id]),
              cell: (context, row) => WebCellText(
                _quantity(row, row.quantities[id]),
                mono: true,
                color:
                    row.quantities[id] == 0 ? WebPalette.danger(context) : null,
              ),
            )
        else
          WebColumn(
            label: context.tr('company_tab_venues'),
            flex: 6,
            text: _byVenue,
            cell: (context, row) => WebCellText(_byVenue(row), tooltip: true),
          ),
        WebColumn(
          label: context.tr('web_inv_tile_total'),
          width: 130,
          alignEnd: true,
          sortKey: (row) => row.total,
          text: (row) => _quantity(row, row.total),
          cell: (context, row) =>
              WebCellText(_quantity(row, row.total), mono: true, strong: true),
        ),
        if (action case final action?)
          WebColumn(
            label: '',
            width: 124,
            alignEnd: true,
            cell: (_, row) => action(row),
          ),
      ],
    );
  }
}
