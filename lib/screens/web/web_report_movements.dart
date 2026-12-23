import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_report_export.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/utils/date_ranges.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/movement.dart';

/// Historial de cambios del inventario, del más nuevo al más viejo.
class WebReportMovements extends StatefulWidget {
  final String restaurantId;
  final DateTime Function() now;

  const WebReportMovements({
    super.key,
    required this.restaurantId,
    required this.now,
  });

  @override
  State<WebReportMovements> createState() => _WebReportMovementsState();
}

class _WebReportMovementsState extends State<WebReportMovements> {
  static const _defaultDays = 7;

  late DateTimeRange _range = lastDays(widget.now(), _defaultDays);
  String _search = '';
  String? _type;
  String? _user;

  /// El provider puede traer de antes el reporte de otro período o local.
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loaded = false);
    await context.read<ReportingProvider>().generateInventoryMovementReport(
        widget.restaurantId, _range.start, _range.end);
    if (mounted) setState(() => _loaded = true);
  }

  bool _matches(Movement movement, String lang) {
    final text = InventoryQuery.fold(_search.trim());
    return (_type == null ||
            Movement.typeLabel(movement.type, lang) == _type) &&
        (_user == null || movement.user == _user) &&
        (text.isEmpty || InventoryQuery.fold(movement.product).contains(text));
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.langCode;
    final reporting = context.watch<ReportingProvider>();
    final report = reporting.inventoryMovementReport;
    final error = _loaded ? reporting.currentError : null;
    final all = !_loaded || error != null || report == null
        ? const <Movement>[]
        : Movement.fromReport(report, lang);
    final rows = [
      for (final movement in all)
        if (_matches(movement, lang)) movement,
    ];
    final day = DateFormat.yMd(lang);

    return WebTablePage(
      toolbar: [
        WebSearchField(
          width: 220,
          onChanged: (text) => setState(() => _search = text),
        ),
        // Bloqueado mientras carga: dos pedidos a la vez se pisarían.
        AbsorbPointer(
          absorbing: !_loaded,
          child: WebDateRangeButton(
            range: _range,
            now: widget.now(),
            onChanged: (range) {
              _range = range;
              _type = null;
              _user = null;
              _load();
            },
          ),
        ),
        WebFilterMenu(
          label: context.tr('filter_type'),
          allLabel: context.tr('all_types'),
          options: {
            for (final movement in all)
              Movement.typeLabel(movement.type, lang):
                  Movement.typeLabel(movement.type, lang),
          },
          selected: _type,
          onSelected: (type) => setState(() => _type = type),
        ),
        WebFilterMenu(
          label: context.tr('web_col_user'),
          allLabel: context.tr('web_all_users'),
          options: {for (final movement in all) movement.user: movement.user},
          selected: _user,
          onSelected: (user) => setState(() => _user = user),
        ),
        WebStat(label: context.tr('movements'), value: '${rows.length}'),
        WebExportButtons(
          export: rows.isEmpty
              ? null
              : () => ReportExport(
                    type: ReportType.movements,
                    titleKey: 'movements_report_title',
                    titleParams: {
                      'start': day.format(_range.start),
                      'end': day.format(_range.end),
                    },
                    movements: Movement.toReport(rows),
                  ),
        ),
      ],
      child: !_loaded
          ? const Align(
              alignment: Alignment.topCenter,
              child: WebSkeleton(height: 140),
            )
          : error != null
              ? WebTableEmpty(
                  icon: Icons.cloud_off_rounded,
                  title: context.tr('report_failed_title'),
                  message: error,
                )
              : rows.isEmpty
                  ? WebTableEmpty(
                      icon: Icons.history_toggle_off_rounded,
                      title: context.tr(all.isEmpty
                          ? 'no_movements_title'
                          : 'no_results_title'),
                      message:
                          all.isEmpty ? context.tr('no_movements_msg') : null,
                    )
                  : _buildTable(rows, lang),
    );
  }

  Widget _buildTable(List<Movement> rows, String lang) {
    final date = DateFormat.yMd(lang).add_Hm();
    return WebDataTable<(int, Movement)>(
      rows: [...rows.indexed],
      idOf: (row) => '${row.$1}',
      columns: [
        WebColumn(
          label: context.tr('web_col_date'),
          width: 150,
          sortKey: (row) => row.$2.date?.millisecondsSinceEpoch,
          cell: (context, row) => WebCellText(switch (row.$2.date) {
            final day? => date.format(day),
            null => null,
          }),
        ),
        WebColumn(
          label: context.tr('web_inv_col_product'),
          flex: 3,
          sortKey: (row) => InventoryQuery.fold(row.$2.product),
          cell: (context, row) =>
              WebCellText(row.$2.product, strong: true, tooltip: true),
        ),
        WebColumn(
          label: context.tr('filter_type'),
          width: 130,
          sortKey: (row) => Movement.typeLabel(row.$2.type, lang),
          cell: (context, row) =>
              WebCellText(Movement.typeLabel(row.$2.type, lang), tooltip: true),
        ),
        WebColumn(
          label: context.tr('web_col_change'),
          width: 90,
          alignEnd: true,
          sortKey: (row) => row.$2.stockChange,
          cell: (context, row) => _buildChange(row.$2.stockChange),
        ),
        WebColumn(
          label: context.tr('pdf_col_detail'),
          flex: 4,
          cell: (context, row) =>
              WebCellText(row.$2.describe(lang), tooltip: true),
        ),
        WebColumn(
          label: context.tr('web_col_user'),
          flex: 2,
          sortKey: (row) => InventoryQuery.fold(row.$2.user),
          cell: (context, row) => WebCellText(row.$2.user, tooltip: true),
        ),
      ],
    );
  }

  Widget _buildChange(num? change) => change == null
      ? const WebCellText(null)
      : WebCellText(
          '${change > 0 ? '+' : ''}${formatQuantity(change)}',
          color: change == 0
              ? null
              : change > 0
                  ? WebPalette.success(context)
                  : WebPalette.danger(context),
        );
}
