import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/utils/company_summary.dart';
import 'package:mi_despensa_app/utils/currency.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/transfer_actions.dart';

enum _Tab {
  venues('company_tab_venues'),
  products('company_tab_products'),
  transfers('tab_transfers');

  final String label;

  const _Tab(this.label);
}

/// Todos los locales de la empresa en una pantalla. Solo para sus ADMIN.
class WebCompanyScreen extends StatefulWidget {
  final String companyId;

  /// Pasa a trabajar en ese local.
  final ValueChanged<Restaurant> onOpenVenue;
  final DateTime Function() now;

  const WebCompanyScreen({
    super.key,
    required this.companyId,
    required this.onOpenVenue,
    this.now = DateTime.now,
  });

  @override
  State<WebCompanyScreen> createState() => _WebCompanyScreenState();
}

class _WebCompanyScreenState extends State<WebCompanyScreen> {
  /// Hasta esta cantidad, cada local tiene su columna en Productos.
  static const _maxVenueColumns = 6;

  final _venuesTable = WebTableController<VenueSummary>();
  final _productsTable = WebTableController<CompanyProduct>();
  final _transfersTable = WebTableController<StockTransfer>();

  _Tab _tab = _Tab.venues;
  String _search = '';
  CompanySummary? _summary;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_loading || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final venues = [
      for (final venue in context.read<AppConfigProvider>().venues)
        if (venue.companyId == widget.companyId) venue,
    ];
    try {
      final summary = await CompanySummary.load(
          context.read<FirestoreService>(), venues, widget.now());
      if (mounted) setState(() => _summary = summary);
    } catch (e) {
      debugPrint('Failed to load company summary: $e');
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _money(String? currency, double value) =>
      '${currencySymbols[currency] ?? r'$'}'
      '${NumberFormat('#,##0', context.langCodeRead).format(value)}';

  String _totals(Map<String?, double> totals) => [
        for (final MapEntry(:key, :value) in totals.entries) _money(key, value),
      ].join(' + ');

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    final error = _error;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WebSheetHeader(
            title: context.tr('company_label'),
            count: context
                .watch<AppConfigProvider>()
                .companyById(widget.companyId)
                ?.name,
            actions: [
              WebPrintButton(
                dense: false,
                enabled: summary != null && error == null,
                sheet: _printSheet,
              ),
              WebButton(
                icon: Icons.refresh_rounded,
                label: context.tr('refresh'),
                enabled: !_loading,
                onPressed: _load,
              ),
            ],
          ),
          WebTabBar<_Tab>(
            tabs: {for (final tab in _Tab.values) tab: context.tr(tab.label)},
            selected: _tab,
            onChanged: (tab) => setState(() => _tab = tab),
          ),
          Expanded(
            child: error != null
                ? WebTableEmpty(
                    icon: Icons.cloud_off_rounded,
                    title: context.tr('company_load_error'),
                    message: error,
                  )
                : summary == null
                    ? const WebTableLoading()
                    : switch (_tab) {
                        _Tab.venues => _buildVenues(summary),
                        _Tab.products => _buildProducts(summary),
                        _Tab.transfers => _buildTransfers(summary),
                      },
          ),
        ],
      ),
    );
  }

  PrintSheet _printSheet() => PrintSheet(
        title: '${context.trRead('company_label')} · '
            '${context.trRead(_tab.label)}',
        note: _tab == _Tab.products && _search.trim().isNotEmpty
            ? _search.trim()
            : null,
        sections: [
          switch (_tab) {
            _Tab.venues => _venuesTable.printSection(),
            _Tab.products => _productsTable.printSection(),
            _Tab.transfers => _transfersTable.printSection(),
          },
        ],
      );

  Widget _buildVenues(CompanySummary summary) {
    WebColumn<VenueSummary> counter(
            String label, int Function(VenueSummary) count, Color color) =>
        WebColumn(
          label: context.tr(label),
          width: 118,
          alignEnd: true,
          sortKey: count,
          text: (row) => '${count(row)}',
          cell: (context, row) => WebCellText('${count(row)}',
              mono: true, color: count(row) > 0 ? color : null),
        );
    WebColumn<VenueSummary> money(
            String label, double Function(VenueSummary) amount) =>
        WebColumn(
          label: context.tr(label),
          width: 140,
          alignEnd: true,
          sortKey: amount,
          text: (row) => _money(row.venue.currency, amount(row)),
          cell: (context, row) =>
              WebCellText(_money(row.venue.currency, amount(row)), mono: true),
        );
    final danger = WebPalette.danger(context);
    final warning = WebPalette.warning(context);
    final info = WebPalette.info(context);
    return WebTablePage(
      tiles: [
        WebSheetTile(
          label: context.tr('stock_value'),
          value: _totals(summary.totals((venue) => venue.value)),
        ),
        for (final (filter, label, color) in [
          (StockFilter.out, 'web_inv_tile_out', danger),
          (StockFilter.low, 'filter_low', warning),
          (StockFilter.expiring, 'filter_expiring', info),
        ])
          WebSheetTile(
            label: context.tr(label),
            value: '${summary.count(filter)}',
            color: color,
          ),
        WebSheetTile(
          label: context.tr('company_waste_30'),
          value: _totals(summary.totals((venue) => venue.wasteCost)),
          color: danger,
        ),
      ],
      child: WebDataTable<VenueSummary>(
        controller: _venuesTable,
        rows: summary.venues,
        idOf: (row) => row.venue.id,
        onRowTap: (row) => widget.onOpenVenue(row.venue),
        columns: [
          WebColumn(
            label: context.tr('company_col_venue'),
            flex: 3,
            sortKey: (row) => InventoryQuery.fold(row.venue.name),
            text: (row) => row.venue.name,
            cell: (context, row) =>
                WebCellText(row.venue.name, strong: true, tooltip: true),
          ),
          money('stock_value', (row) => row.value),
          counter('company_items', (row) => row.items.length,
              WebPalette.ink2(context)),
          counter(
              'web_inv_tile_out', (row) => row.count(StockFilter.out), danger),
          counter('filter_low', (row) => row.count(StockFilter.low), warning),
          counter('filter_expiring', (row) => row.count(StockFilter.expiring),
              info),
          counter('transfer_to_receive', (row) => row.incoming, warning),
          money('company_waste_30', (row) => row.wasteCost),
        ],
      ),
    );
  }

  Widget _buildProducts(CompanySummary summary) {
    final rows = summary.products(_search);
    final venues = [for (final row in summary.venues) row.venue];
    String? quantity(CompanyProduct row, double? value) =>
        value == null ? null : '${formatQuantity(value)} ${row.unit}';
    String byVenue(CompanyProduct row) => [
          for (final venue in venues)
            if (row.quantities[venue.id] case final value?)
              '${venue.name}: ${formatQuantity(value)}',
        ].join(' · ');
    return WebTablePage(
      toolbar: [
        WebSearchField(
          width: 280,
          onChanged: (text) => setState(() => _search = text),
        ),
        WebStat(label: context.tr('web_showing'), value: '${rows.length}'),
      ],
      child: rows.isEmpty
          ? WebTableEmpty(
              icon: Icons.search_off_rounded,
              title: context.tr('no_results_title'),
            )
          : WebDataTable<CompanyProduct>(
              controller: _productsTable,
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
                  for (final venue in venues)
                    WebColumn(
                      label: venue.name,
                      flex: 2,
                      alignEnd: true,
                      sortKey: (row) => row.quantities[venue.id],
                      text: (row) => quantity(row, row.quantities[venue.id]),
                      cell: (context, row) => WebCellText(
                        quantity(row, row.quantities[venue.id]),
                        mono: true,
                        color: row.quantities[venue.id] == 0
                            ? WebPalette.danger(context)
                            : null,
                      ),
                    )
                else
                  WebColumn(
                    label: context.tr('company_tab_venues'),
                    flex: 6,
                    text: byVenue,
                    cell: (context, row) =>
                        WebCellText(byVenue(row), tooltip: true),
                  ),
                WebColumn(
                  label: context.tr('web_inv_tile_total'),
                  width: 130,
                  alignEnd: true,
                  sortKey: (row) => row.total,
                  text: (row) => quantity(row, row.total),
                  cell: (context, row) => WebCellText(quantity(row, row.total),
                      mono: true, strong: true),
                ),
              ],
            ),
    );
  }

  Widget _buildTransfers(CompanySummary summary) {
    final lang = context.langCode;
    final date = DateFormat.yMd(lang).add_Hm();
    if (summary.transfers.isEmpty) {
      return WebTableEmpty(
        icon: Icons.local_shipping_outlined,
        title: context.tr('company_no_transfers'),
      );
    }
    WebColumn<StockTransfer> column(
            String label, String? Function(StockTransfer) text,
            {int flex = 2, bool strong = false}) =>
        WebColumn(
          label: context.tr(label),
          flex: flex,
          sortKey: (t) => InventoryQuery.fold(text(t) ?? ''),
          text: text,
          cell: (context, t) =>
              WebCellText(text(t), strong: strong, tooltip: true),
        );
    // Mirado desde ningún local: lo pendiente está "en camino".
    String status(StockTransfer t) => transferStatusLabel(t, '', lang);
    return WebTablePage(
      child: WebDataTable<StockTransfer>(
        controller: _transfersTable,
        rows: summary.transfers,
        idOf: (t) => t.id,
        columns: [
          WebColumn(
            label: context.tr('web_col_date'),
            width: 140,
            sortKey: (t) => t.sentAt.millisecondsSinceEpoch,
            text: (t) => date.format(t.sentAt.toDate()),
            cell: (context, t) =>
                WebCellText(date.format(t.sentAt.toDate()), mono: true),
          ),
          column('web_inv_col_product', (t) => t.productName,
              flex: 3, strong: true),
          WebColumn(
            label: context.tr('transfer_quantity'),
            width: 110,
            alignEnd: true,
            sortKey: (t) => t.quantity,
            text: transferQuantity,
            cell: (context, t) => WebCellText(transferQuantity(t), mono: true),
          ),
          column('company_from', (t) => t.fromVenueName),
          column('company_to', (t) => t.toVenueName),
          WebColumn(
            label: context.tr('web_col_status'),
            width: 150,
            sortKey: (t) => t.isPending ? 0 : 1,
            text: status,
            cell: (context, t) => WebToneText(status(t),
                tone: t.isPending ? WebTone.warning : WebTone.danger),
          ),
          column('transfer_sent_by', (t) => t.sentByName),
          column('transfer_closed_by', (t) => t.closedByName),
        ],
      ),
    );
  }
}
