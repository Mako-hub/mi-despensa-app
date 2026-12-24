import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/stock_count.dart';
import 'package:mi_despensa_app/widgets/operations_actions.dart';

/// Conteo físico: se escribe lo contado, Enter pasa a la fila siguiente y
/// abajo se ve cuánto vale la diferencia antes de guardar. Lo que queda vacío
/// no se modifica.
class WebOperationsCount extends StatefulWidget {
  final String restaurantId;

  const WebOperationsCount({super.key, required this.restaurantId});

  @override
  State<WebOperationsCount> createState() => _WebOperationsCountState();
}

class _WebOperationsCountState extends State<WebOperationsCount> {
  final _table = WebTableController<InventoryItem>();
  InventoryQuery _query = const InventoryQuery();

  Future<void> _save(StockCount count) => OperationsActions(widget.restaurantId)
      .saveCount(context, count.quantities);

  bool get _canSeeCosts => context.read<AppConfigProvider>().canSeeCosts;

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfigProvider>();
    final canAdjust = config.canAdjustStock(widget.restaurantId);
    final inventory = context.watch<InventoryManagementProvider>();
    final saving = inventory.isSavingStockCount;
    final draft = inventory
        .stockCountDraftOf('${widget.restaurantId}/${config.currentUser?.uid}');
    final names = InventoryNames(
        locations: {for (final l in inventory.locations) l.id: l.name});
    final rows = _query.apply(inventory.inventoryItems, names, DateTime.now());
    // El resumen cuenta todo lo cargado, aunque el filtro no lo muestre.
    final count = StockCount.of(inventory.inventoryItems, draft);

    return Column(
      children: [
        Expanded(
          child: WebTablePage(
            toolbar: [
              WebSearchField(
                onChanged: (text) =>
                    setState(() => _query = _query.copyWith(search: text)),
              ),
              WebFilterMenu(
                label: context.tr('filter_location'),
                allLabel: context.tr('all_locations'),
                options: names.locations,
                selected: _query.locationId,
                onSelected: (id) => setState(
                    () => _query = _query.copyWith(locationId: () => id)),
              ),
              WebPrintButton(
                enabled: rows.isNotEmpty,
                sheet: () => PrintSheet(
                  title: context.trRead('tab_count'),
                  note: printNote([
                    names.locations[_query.locationId],
                    printSearch(_query.search),
                  ]),
                  sections: [
                    _table.printSection(blanks: [
                      PrintColumn.blank(
                        context.trRead('web_col_counted'),
                        flex: 2.5,
                      ),
                    ]),
                  ],
                ),
              ),
              if (canAdjust)
                Text(
                  context.tr('web_count_help'),
                  style: webSans(context,
                      fontSize: 11.5, color: WebPalette.muted(context)),
                ),
            ],
            child: rows.isEmpty
                ? WebTableEmpty(
                    icon: Icons.fact_check_outlined,
                    title: context.tr('no_results_title'),
                  )
                : _buildTable(rows, names, draft, canAdjust && !saving),
          ),
        ),
        if (canAdjust && (count.quantities.isNotEmpty || count.hasInvalid))
          _buildSummary(count, draft, saving),
      ],
    );
  }

  Widget _buildTable(
    List<InventoryItem> rows,
    InventoryNames names,
    Map<String, String> draft,
    bool enabled,
  ) =>
      WebDataTable<InventoryItem>(
        controller: _table,
        rows: rows,
        idOf: (item) => item.id,
        initialSort: 0,
        columns: [
          WebColumn(
            label: context.tr('web_inv_col_product'),
            flex: 4,
            sortKey: (item) => InventoryQuery.fold(item.productName),
            text: (item) => item.productName,
            cell: (context, item) =>
                WebCellText(item.productName, strong: true, tooltip: true),
          ),
          WebColumn(
            label: context.tr('filter_location'),
            flex: 3,
            sortKey: names.location,
            text: names.location,
            cell: (context, item) =>
                WebCellText(names.location(item), tooltip: true),
          ),
          WebColumn(
            label: context.tr('web_col_system'),
            width: 110,
            alignEnd: true,
            text: (item) =>
                '${formatQuantity(item.quantity)} ${item.inventoryUnit}',
            cell: (context, item) => WebCellText(
              '${formatQuantity(item.quantity)} ${item.inventoryUnit}',
              mono: true,
            ),
          ),
          WebColumn(
            label: context.tr('web_col_counted'),
            width: 120,
            cell: (context, item) => _CountField(
              text: draft[item.id] ?? '',
              enabled: enabled,
              label: item.productName,
              onChanged: (text) => setState(() {
                text.trim().isEmpty
                    ? draft.remove(item.id)
                    : draft[item.id] = text;
              }),
            ),
          ),
          WebColumn(
            label: context.tr('web_col_difference'),
            width: 110,
            alignEnd: true,
            cell: (context, item) {
              final counted = StockCount.parse(draft[item.id]);
              if (counted == null) return const WebCellText(null);
              final difference = counted - item.quantity;
              return WebCellText(
                '${difference > 0 ? '+' : ''}${formatQuantity(difference)} '
                '${item.inventoryUnit}',
                color: _differenceColor(difference),
                mono: true,
              );
            },
          ),
          if (_canSeeCosts)
            WebColumn(
              label: context.tr('web_inv_col_value'),
              width: 100,
              alignEnd: true,
              cell: (context, item) {
                final counted = StockCount.parse(draft[item.id]);
                final value = counted == null
                    ? null
                    : StockCount.differenceValue(item, counted);
                return WebCellText(
                  value == null ? null : webSignedMoney(context, value),
                  color: value == null ? null : _differenceColor(value),
                  mono: true,
                );
              },
            ),
        ],
      );

  Color _differenceColor(double difference) => difference == 0
      ? WebPalette.ink2(context)
      : difference < 0
          ? WebPalette.danger(context)
          : WebPalette.success(context);

  Widget _buildSummary(
    StockCount count,
    Map<String, String> draft,
    bool saving,
  ) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: WebPalette.surface(context),
          border: Border(top: BorderSide(color: WebPalette.border(context))),
        ),
        child: Wrap(
          spacing: 18,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_canSeeCosts) ...[
              WebStat(
                label: context.tr('web_count_missing'),
                value: webSignedMoney(context, count.missingValue),
                color: _differenceColor(count.missingValue),
              ),
              WebStat(
                label: context.tr('web_count_surplus'),
                value: webSignedMoney(context, count.surplusValue),
                color: _differenceColor(count.surplusValue),
              ),
              WebStat(
                label: context.tr('web_count_net'),
                value: webSignedMoney(
                    context, count.missingValue + count.surplusValue),
              ),
              if (count.unpricedCount > 0)
                WebStat(
                  label: context.tr('web_count_unpriced'),
                  value: '${count.unpricedCount}',
                ),
            ],
            if (count.hasInvalid)
              Text(
                context.tr('web_count_invalid'),
                style: webSans(context,
                    fontSize: 12, color: WebPalette.danger(context)),
              ),
            WebButton(
              label: context.tr('web_count_discard'),
              enabled: !saving,
              onPressed: () => setState(draft.clear),
            ),
            WebPrimaryButton(
              icon: Icons.check_rounded,
              label: context
                  .tr('save_count_btn', {'count': count.quantities.length}),
              enabled:
                  !saving && !count.hasInvalid && count.quantities.isNotEmpty,
              onPressed: () => _save(count),
            ),
          ],
        ),
      );
}

/// Cantidad contada de una fila.
class _CountField extends StatefulWidget {
  final String text;
  final String label;
  final bool enabled;
  final ValueChanged<String> onChanged;

  const _CountField({
    required this.text,
    required this.label,
    required this.enabled,
    required this.onChanged,
  });

  @override
  State<_CountField> createState() => _CountFieldState();
}

class _CountFieldState extends State<_CountField> {
  late final _controller = TextEditingController(text: widget.text);

  @override
  void didUpdateWidget(_CountField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final typed = _controller.text.trim().isEmpty ? '' : _controller.text;
    if (widget.text != typed) _controller.text = widget.text;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final invalid =
        widget.text.isNotEmpty && StockCount.parse(widget.text) == null;
    final error = OutlineInputBorder(
      borderRadius: BorderRadius.circular(WebSheet.controlRadius),
      borderSide: BorderSide(color: WebPalette.danger(context)),
    );
    return Semantics(
      label: widget.label,
      child: TextField(
        controller: _controller,
        enabled: widget.enabled,
        // Enter pasa a la fila siguiente.
        textInputAction: TextInputAction.next,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
        ],
        onChanged: widget.onChanged,
        style: webMono(context, fontSize: 11.5),
        decoration: InputDecoration(
          enabledBorder: invalid ? error : null,
          focusedBorder: invalid ? error : null,
          constraints: const BoxConstraints(maxHeight: WebSheet.rowHeight - 2),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        ),
      ),
    );
  }
}
