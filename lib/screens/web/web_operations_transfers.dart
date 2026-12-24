import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/transfer_actions.dart';

enum _Filter {
  all('web_inv_tile_total'),
  incoming('transfer_to_receive'),
  outgoing('transfer_on_the_way'),
  short('transfer_with_missing');

  final String label;

  const _Filter(this.label);

  bool matches(StockTransfer transfer, String venueId) => switch (this) {
        all => true,
        incoming => transfer.isPending && transfer.isIncomingFor(venueId),
        outgoing => transfer.isPending && !transfer.isIncomingFor(venueId),
        short => transfer.missing > 0,
      };
}

/// Stock que va y viene entre los locales de la empresa.
class WebOperationsTransfers extends StatefulWidget {
  final String restaurantId;

  const WebOperationsTransfers({super.key, required this.restaurantId});

  @override
  State<WebOperationsTransfers> createState() => _WebOperationsTransfersState();
}

class _WebOperationsTransfersState extends State<WebOperationsTransfers> {
  final _table = WebTableController<StockTransfer>();
  _Filter _filter = _Filter.all;

  String get _venueId => widget.restaurantId;

  TransferActions get _actions => TransferActions(_venueId);

  /// Primero lo que hay que recibir, después lo que está en camino.
  int _urgency(StockTransfer transfer) => !transfer.isPending
      ? 2
      : transfer.isIncomingFor(_venueId)
          ? 0
          : 1;

  WebTone _toneOf(StockTransfer transfer) => switch (transfer.status) {
        TransferStatus.sent => WebTone.warning,
        TransferStatus.cancelled => WebTone.neutral,
        TransferStatus.received =>
          transfer.missing > 0 ? WebTone.danger : WebTone.success,
      };

  @override
  Widget build(BuildContext context) {
    final lang = context.langCode;
    final config = context.watch<AppConfigProvider>();
    final inventory = context.watch<InventoryManagementProvider>();
    final canReceive = config.canAdjustStock(_venueId);
    final canCancel = config.canManageRestaurant(_venueId);
    final all = inventory.transfers;
    if (all.isEmpty) {
      final error = inventory.transfersError;
      return WebTablePage(
        child: WebTableEmpty(
          icon: error == null
              ? Icons.local_shipping_outlined
              : Icons.cloud_off_rounded,
          title: context.tr(
              error == null ? 'no_transfers_title' : 'transfers_load_error'),
          message: error == null ? context.tr('no_transfers_msg') : null,
        ),
      );
    }

    final visible = [
      for (final transfer in all)
        if (_filter.matches(transfer, _venueId)) transfer,
    ];
    final date = DateFormat.yMd(lang).add_Hm();
    String direction(StockTransfer transfer) => context.tr(
        transfer.isIncomingFor(_venueId) ? 'transfer_from' : 'transfer_to',
        {'venue': transfer.otherVenueName(_venueId)});
    String status(StockTransfer transfer) =>
        transferStatusLabel(transfer, _venueId, lang);

    return WebTablePage(
      tiles: [
        for (final (filter, color) in [
          (_Filter.all, null),
          (_Filter.incoming, WebPalette.warning(context)),
          (_Filter.outgoing, WebPalette.info(context)),
          (_Filter.short, WebPalette.danger(context)),
        ])
          WebSheetTile(
            label: context.tr(filter.label),
            value: '${all.where((t) => filter.matches(t, _venueId)).length}',
            color: color,
            active: _filter == filter,
            onTap: () => setState(() => _filter = filter),
          ),
      ],
      toolbar: [
        WebStat(label: context.tr('web_showing'), value: '${visible.length}'),
        WebPrintButton(
          enabled: visible.isNotEmpty,
          sheet: () => PrintSheet(
            title: context.trRead('tab_transfers'),
            note: _filter == _Filter.all ? null : context.trRead(_filter.label),
            sections: [_table.printSection()],
          ),
        ),
      ],
      child: visible.isEmpty
          ? WebTableEmpty(
              icon: Icons.search_off_rounded,
              title: context.tr('no_results_title'),
            )
          : WebDataTable<StockTransfer>(
              controller: _table,
              rows: visible,
              idOf: (transfer) => transfer.id,
              initialSort: 4,
              columns: [
                WebColumn(
                  label: context.tr('web_col_date'),
                  width: 140,
                  sortKey: (t) => t.sentAt.millisecondsSinceEpoch,
                  text: (t) => date.format(t.sentAt.toDate()),
                  cell: (context, t) =>
                      WebCellText(date.format(t.sentAt.toDate()), mono: true),
                ),
                WebColumn(
                  label: context.tr('web_inv_col_product'),
                  flex: 4,
                  sortKey: (t) => InventoryQuery.fold(t.productName),
                  text: (t) => t.productName,
                  cell: (context, t) => _buildProduct(t),
                ),
                WebColumn(
                  label: context.tr('transfer_quantity'),
                  width: 110,
                  alignEnd: true,
                  sortKey: (t) => t.quantity,
                  text: transferQuantity,
                  cell: (context, t) =>
                      WebCellText(transferQuantity(t), mono: true),
                ),
                WebColumn(
                  label: context.tr('transfer_route'),
                  flex: 3,
                  sortKey: direction,
                  text: direction,
                  cell: (context, t) =>
                      WebCellText(direction(t), tooltip: true),
                ),
                WebColumn(
                  label: context.tr('web_col_status'),
                  width: 150,
                  sortKey: _urgency,
                  text: status,
                  cell: (context, t) =>
                      WebToneText(status(t), tone: _toneOf(t)),
                ),
                WebColumn(
                  label: context.tr('transfer_sent_by'),
                  flex: 2,
                  minTableWidth: 900,
                  text: (t) => t.sentByName,
                  cell: (context, t) =>
                      WebCellText(t.sentByName, tooltip: true),
                ),
                WebColumn(
                  label: context.tr('transfer_closed_by'),
                  flex: 2,
                  minTableWidth: 1000,
                  text: (t) => t.closedByName,
                  cell: (context, t) =>
                      WebCellText(t.closedByName, tooltip: true),
                ),
                if (canReceive)
                  WebColumn(
                    label: '',
                    width: 124,
                    alignEnd: true,
                    cell: (_, t) => switch (_urgency(t)) {
                      0 => WebRowButton(
                          label: context.tr('transfer_receive_btn'),
                          onPressed: () => _actions.receive(this.context, t),
                        ),
                      1 when canCancel => WebRowButton(
                          label: context.tr('transfer_cancel_btn'),
                          onPressed: () => _actions.cancel(this.context, t),
                        ),
                      _ => const SizedBox.shrink(),
                    },
                  ),
              ],
            ),
    );
  }

  Widget _buildProduct(StockTransfer transfer) {
    final note = transfer.note;
    return Row(
      children: [
        Flexible(
          child: WebCellText(transfer.productName, strong: true, tooltip: true),
        ),
        if (note != null) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: note,
            child: Icon(Icons.sticky_note_2_outlined,
                size: 13, color: WebPalette.muted(context)),
          ),
        ],
      ],
    );
  }
}
