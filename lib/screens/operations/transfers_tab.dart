import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/stock_request.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/request_actions.dart';
import 'package:mi_despensa_app/widgets/transfer_actions.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

typedef _Row = ({int urgency, Timestamp date, Widget Function() card});

/// Stock que va y viene entre los locales de la empresa, y lo que se piden, en
/// Android.
class TransfersTab extends StatelessWidget {
  final InventoryManagementProvider inventory;
  final String restaurantId;
  final bool canReceive;

  /// Cancelar envíos y responder pedidos.
  final bool canManage;

  const TransfersTab({
    super.key,
    required this.inventory,
    required this.restaurantId,
    required this.canReceive,
    required this.canManage,
  });

  /// Primero lo que espera algo de este local, después lo que espera al otro.
  static int _urgency({required bool pending, required bool mine}) => !pending
      ? 2
      : mine
          ? 0
          : 1;

  @override
  Widget build(BuildContext context) {
    final transfers = inventory.transfers;
    final requests = inventory.requests;
    if (transfers.isEmpty && requests.isEmpty) {
      final failed = inventory.transfersError != null;
      return EmptyState(
        icon: failed ? Icons.cloud_off_rounded : Icons.local_shipping_outlined,
        title:
            context.tr(failed ? 'transfers_load_error' : 'no_transfers_title'),
        message: failed ? null : context.tr('no_transfers_msg'),
      );
    }
    final rows = <_Row>[
      for (final request in requests)
        (
          urgency: _urgency(
              pending: request.isOpen, mine: request.isForVenue(restaurantId)),
          date: request.requestedAt,
          card: () => _buildRequest(context, request),
        ),
      for (final transfer in transfers)
        (
          urgency: _urgency(
              pending: transfer.isPending,
              mine: transfer.isIncomingFor(restaurantId)),
          date: transfer.sentAt,
          card: () => _buildTransfer(context, transfer),
        ),
    ]..sort((a, b) => a.urgency != b.urgency
        ? a.urgency.compareTo(b.urgency)
        : b.date.compareTo(a.date));
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: rows.length,
      itemBuilder: (_, index) => rows[index].card(),
    );
  }

  static Color _muted(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

  Widget _buildRequest(BuildContext context, StockRequest request) {
    final mine = request.isForVenue(restaurantId);
    final actions = RequestActions(restaurantId);
    return _MovementCard(
      icon: mine ? Icons.move_to_inbox_outlined : Icons.outbox_outlined,
      color: switch (request.status) {
        RequestStatus.open => AppColors.amber,
        RequestStatus.accepted => AppColors.forestMid,
        RequestStatus.declined => AppColors.danger,
        RequestStatus.cancelled => _muted(context),
      },
      title: '${requestQuantity(request)} · ${request.productName}',
      details: [
        // Dice qué es: las cantidades solas parecerían un envío.
        context.trRead('request_tab'),
        context.trRead(mine ? 'transfer_to' : 'transfer_from',
            {'venue': request.otherVenueName(restaurantId)}),
        request.requestedByName,
      ],
      date: request.requestedAt,
      status: requestStatusLabel(request, restaurantId, context.langCodeRead),
      note: request.note,
      buttons: [
        if (request.isOpen && canManage)
          if (mine) ...[
            OutlinedButton(
              onPressed: () => actions.decline(context, request),
              child: Text(context.trRead('request_decline_btn')),
            ),
            ElevatedButton(
              onPressed: () => actions.accept(context, request),
              child: Text(context.trRead('transfer_send_btn')),
            ),
          ] else
            OutlinedButton.icon(
              icon: const Icon(Icons.undo_rounded, size: 17),
              label: Text(context.trRead('request_cancel_btn')),
              onPressed: () => actions.cancel(context, request),
            ),
      ],
    );
  }

  Widget _buildTransfer(BuildContext context, StockTransfer transfer) {
    final incoming = transfer.isIncomingFor(restaurantId);
    final actions = TransferActions(restaurantId);
    return _MovementCard(
      icon: incoming ? Icons.call_received_rounded : Icons.call_made_rounded,
      color: switch (transfer.status) {
        TransferStatus.sent => AppColors.amber,
        TransferStatus.cancelled => _muted(context),
        TransferStatus.received =>
          transfer.missing > 0 ? AppColors.danger : AppColors.forestMid,
      },
      title: '${transferQuantity(transfer)} · ${transfer.productName}',
      details: [
        context.trRead(incoming ? 'transfer_from' : 'transfer_to',
            {'venue': transfer.otherVenueName(restaurantId)}),
        transfer.sentByName,
      ],
      date: transfer.sentAt,
      status: transferStatusLabel(transfer, restaurantId, context.langCodeRead),
      note: transfer.note,
      buttons: [
        if (transfer.isPending && incoming && canReceive)
          ElevatedButton.icon(
            icon: const Icon(Icons.fact_check_outlined, size: 17),
            label: Text(context.trRead('transfer_receive_btn')),
            onPressed: () => actions.receive(context, transfer),
          ),
        if (transfer.isPending && !incoming && canManage)
          OutlinedButton.icon(
            icon: const Icon(Icons.undo_rounded, size: 17),
            label: Text(context.trRead('transfer_cancel_btn')),
            onPressed: () => actions.cancel(context, transfer),
          ),
      ],
    );
  }
}

/// Un envío o un pedido, con lo que se puede hacer.
class _MovementCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final List<String> details;
  final Timestamp date;
  final String status;
  final String? note;
  final List<Widget> buttons;

  const _MovementCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.details,
    required this.date,
    required this.status,
    required this.note,
    required this.buttons,
  });

  @override
  Widget build(BuildContext context) {
    final muted = TransfersTab._muted(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TintedIcon(icon: icon, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          ...details,
                          DateFormat.Md(context.langCode)
                              .add_Hm()
                              .format(date.toDate()),
                        ].join(' · '),
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(label: status, color: color),
              ],
            ),
            if (note case final note?) ...[
              const SizedBox(height: 8),
              Text(note, style: TextStyle(fontSize: 12, color: muted)),
            ],
            if (buttons.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final (index, button) in buttons.indexed) ...[
                    if (index > 0) const SizedBox(width: 8),
                    Expanded(child: button),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
