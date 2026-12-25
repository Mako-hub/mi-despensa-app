import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/monthly_closure.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/monthly_closure.dart';

/// Qué pasó con el stock en un mes y cuánto gastó cada área.
class WebMonthlyClosureScreen extends StatefulWidget {
  final String restaurantId;
  final DateTime Function() now;

  const WebMonthlyClosureScreen({
    super.key,
    required this.restaurantId,
    this.now = DateTime.now,
  });

  @override
  State<WebMonthlyClosureScreen> createState() =>
      _WebMonthlyClosureScreenState();
}

class _WebMonthlyClosureScreenState extends State<WebMonthlyClosureScreen> {
  /// Las demás áreas salen en la hoja impresa.
  static const _maxAreaTiles = 4;

  final _table = WebTableController<ClosureLine>();
  late DateTime _month = _currentMonth;
  Future<MonthlyClosure>? _closure;
  String _search = '';
  bool _saving = false;

  DateTime get _currentMonth {
    final now = widget.now();
    return DateTime(now.year, now.month);
  }

  bool get _isCurrentMonth => !_month.isBefore(_currentMonth);

  Future<MonthlyClosure> _calculate(DateTime month) {
    final inventory = context.read<InventoryManagementProvider>();
    return calculateMonthlyClosure(
      context.read<FirestoreService>(),
      restaurantId: widget.restaurantId,
      month: month,
      items: () => inventory.inventoryItems,
      areas: () => inventory.areas,
      withCosts: context.read<AppConfigProvider>().canSeeCosts,
    );
  }

  /// El cierre guardado o, si no hay, las cuentas hasta ahora.
  Future<MonthlyClosure> _load(DateTime month) async {
    final saved = await context.read<FirestoreService>().getMonthlyClosure(
        widget.restaurantId, month,
        withCosts: context.read<AppConfigProvider>().canSeeCosts);
    if (saved != null || !mounted) return saved ?? MonthlyClosure(month: month);
    return _calculate(month);
  }

  void _goTo(int months) => setState(() {
        _month = DateTime(_month.year, _month.month + months);
        _closure = null;
      });

  String _monthName(String lang) =>
      toBeginningOfSentenceCase(DateFormat.yMMMM(lang).format(_month));

  Future<bool> _confirm({required bool replaces}) async {
    final month = _monthName(context.langCodeRead);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('closure_confirm_title', {'month': month})),
        content: Text([
          ctx.tr(replaces ? 'closure_confirm_replace' : 'closure_confirm_msg'),
          if (_isCurrentMonth) ctx.tr('closure_confirm_early'),
        ].join('\n\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('closure_close_btn')),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _close({required bool replaces}) async {
    final user = context.read<AppConfigProvider>().currentUser;
    if (user == null || !await _confirm(replaces: replaces) || !mounted) return;
    final firestore = context.read<FirestoreService>();
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    final month = _month;
    final name = _monthName(lang);
    setState(() => _saving = true);
    String message;
    try {
      // Se rehacen las cuentas: pudo haber movimientos desde que se abrió.
      final closed = (await _calculate(month)).close(
        at: widget.now(),
        by: user.uid,
        byName: switch (user.name?.trim()) {
          final name? when name.isNotEmpty => name,
          _ => user.email ?? '',
        },
      );
      await firestore.saveMonthlyClosure(widget.restaurantId, closed);
      if (mounted && _month == month) {
        setState(() => _closure = Future.value(closed));
      }
      message =
          AppStrings.translate(lang, 'closure_saved_msg', {'month': name});
    } catch (e) {
      message =
          AppStrings.translate(lang, 'closure_save_failed', {'error': '$e'});
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryManagementProvider>();
    // Con el inventario a medio cargar, las cuentas saldrían mal.
    if (!inventory.isLoading && inventory.error == null) {
      _closure ??= _load(_month);
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: FutureBuilder<MonthlyClosure>(
        future: _closure,
        builder: (context, snapshot) {
          final done = snapshot.connectionState == ConnectionState.done;
          return _buildPage(
            context,
            done ? snapshot.data : null,
            inventory.error ?? (done ? snapshot.error : null),
          );
        },
      ),
    );
  }

  /// [closure] es null mientras carga o si falló.
  Widget _buildPage(
      BuildContext context, MonthlyClosure? closure, Object? error) {
    final canClose = context.watch<AppConfigProvider>().canSeeCosts;
    final costs = canClose ? closure?.costs : null;
    final search = InventoryQuery.fold(_search.trim());
    final rows = [
      for (final line in closure?.lines ?? const <ClosureLine>[])
        if (InventoryQuery.fold(line.product).contains(search)) line,
    ];
    final isClosed = closure?.isClosed ?? false;
    final month = _monthName(context.langCode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WebSheetHeader(
          title: context.tr('monthly_closure_title'),
          actions: [
            if (canClose)
              WebPrimaryButton(
                label: context
                    .tr(isClosed ? 'closure_redo_btn' : 'closure_close_btn'),
                icon: Icons.event_available_outlined,
                enabled:
                    !_saving && closure != null && closure.lines.isNotEmpty,
                onPressed: () => _close(replaces: isClosed),
              ),
          ],
        ),
        Expanded(
          child: WebTablePage(
            tiles: [
              if (costs != null && closure!.lines.isNotEmpty) ...[
                WebSheetTile(
                  label: context.tr('closure_areas_total'),
                  value: webMoney(context, costs.areasTotal),
                ),
                for (final area in closure.areas.take(_maxAreaTiles))
                  WebSheetTile(
                    label: area.name,
                    value: webMoney(context, costs.areas[area.id] ?? 0),
                  ),
                WebSheetTile(
                  label: context.tr('closure_col_waste'),
                  value: webMoney(context, costs.waste),
                ),
              ],
            ],
            toolbar: [
              WebButton(
                dense: true,
                iconOnly: true,
                icon: Icons.chevron_left_rounded,
                label: context.tr('closure_previous'),
                enabled: !_saving,
                onPressed: () => _goTo(-1),
              ),
              SizedBox(
                width: 130,
                child: Text(
                  month,
                  textAlign: TextAlign.center,
                  style: webSans(context,
                      fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              WebButton(
                dense: true,
                iconOnly: true,
                icon: Icons.chevron_right_rounded,
                label: context.tr('closure_next'),
                enabled: !_saving && !_isCurrentMonth,
                onPressed: () => _goTo(1),
              ),
              WebSearchField(
                width: 220,
                onChanged: (text) => setState(() => _search = text),
              ),
              WebPrintButton(
                enabled: rows.isNotEmpty,
                sheet: () => _sheet(context, closure!, costs),
              ),
              if (closure != null)
                WebToneText(
                  _status(context.langCode, closure),
                  tone: isClosed ? WebTone.success : WebTone.warning,
                ),
              if (costs != null && costs.unpriced > 0)
                Text(context.trPlural('area_unpriced', costs.unpriced),
                    style: const TextStyle(fontSize: 12)),
            ],
            child: _buildBody(context, closure, rows, error),
          ),
        ),
      ],
    );
  }

  String _status(String lang, MonthlyClosure closure) =>
      switch (closure.closedAt) {
        final at? => AppStrings.translate(lang, 'closure_closed_by', {
            'date': DateFormat.yMd(lang).format(at),
            'name': closure.closedByName ?? '-',
          }),
        null => AppStrings.translate(lang, 'closure_open'),
      };

  Widget _buildBody(BuildContext context, MonthlyClosure? closure,
      List<ClosureLine> rows, Object? error) {
    if (error != null) {
      return WebTableEmpty(
        icon: Icons.cloud_off_rounded,
        title: context.tr('report_failed_title'),
        message: '$error',
      );
    }
    if (closure == null) return const WebTableLoading();
    if (rows.isEmpty) {
      final nothing = closure.lines.isEmpty;
      return WebTableEmpty(
        icon: Icons.event_outlined,
        title: context.tr(nothing ? 'closure_empty_title' : 'no_results_title'),
        message: nothing ? context.tr('closure_empty_msg') : null,
      );
    }
    return _buildTable(context, rows);
  }

  Widget _buildTable(BuildContext context, List<ClosureLine> rows) {
    WebColumn<ClosureLine> number(
      String label,
      double Function(ClosureLine line) value, {
      bool strong = false,
      bool signed = false,
    }) {
      String? text(ClosureLine line) {
        final amount = value(line);
        if (amount == 0 && !strong) return null;
        final formatted = formatQuantity(amount);
        return signed && amount > 0 ? '+$formatted' : formatted;
      }

      return WebColumn(
        label: context.tr(label),
        flex: 3,
        alignEnd: true,
        sortKey: value,
        text: text,
        cell: (_, line) => WebCellText(text(line), strong: strong, mono: true),
      );
    }

    return WebDataTable<ClosureLine>(
      controller: _table,
      rows: rows,
      idOf: (line) => line.productId,
      columns: [
        WebColumn(
          label: context.tr('web_inv_col_product'),
          flex: 8,
          sortKey: (line) => InventoryQuery.fold(line.product),
          text: (line) => line.product,
          cell: (_, line) =>
              WebCellText(line.product, strong: true, tooltip: true),
        ),
        WebColumn(
          label: context.tr('closure_col_unit'),
          width: 66,
          text: (line) => line.unit,
          cell: (_, line) => WebCellText(line.unit),
        ),
        number('closure_col_opening', (line) => line.opening, strong: true),
        number('nav_purchases', (line) => line.purchases),
        number('closure_col_transfers', (line) => line.transfers, signed: true),
        number('closure_col_withdrawals', (line) => line.withdrawals),
        number('closure_col_waste', (line) => line.waste),
        number('closure_col_adjustments', (line) => line.adjustments,
            signed: true),
        number('closure_col_closing', (line) => line.closing, strong: true),
      ],
    );
  }

  /// Los productos tal como se ven y, si se puede ver, el gasto por área.
  PrintSheet _sheet(
      BuildContext context, MonthlyClosure closure, ClosureCosts? costs) {
    final lang = context.langCodeRead;
    String tr(String key) => AppStrings.translate(lang, key);
    return PrintSheet(
      title: '${tr('monthly_closure_title')} · ${_monthName(lang)}',
      note: printNote([_status(lang, closure), printSearch(_search)]),
      sections: [
        _table.printSection(),
        if (costs != null)
          PrintSection(
            title: tr('closure_areas_title'),
            columns: [
              PrintColumn(tr('area_col'), flex: 4),
              PrintColumn(tr('web_inv_col_value'), flex: 2, alignEnd: true),
            ],
            rows: [
              for (final area in closure.areas)
                [area.name, moneyText(lang, costs.areas[area.id] ?? 0)],
              [tr('closure_col_waste'), moneyText(lang, costs.waste)],
            ],
            total: '${tr('closure_areas_total')}: '
                '${moneyText(lang, costs.areasTotal)}',
          ),
      ],
    );
  }
}
