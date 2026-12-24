import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/transfer_actions.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

/// Stock que va y viene entre los locales de la empresa, en Android.
class TransfersTab extends StatelessWidget {
  final InventoryManagementProvider inventory;
  final String restaurantId;
  final bool canReceive;
  final bool canCancel;

  const TransfersTab({
    super.key,
    required this.inventory,
    required this.restaurantId,
    required this.canReceive,
    required this.canCancel,
  });

  @override
  Widget build(BuildContext context) {
    final transfers = inventory.transfers;
    if (transfers.isEmpty) {
      final failed = inventory.transfersError != null;
      return EmptyState(
        icon: failed ? Icons.cloud_off_rounded : Icons.local_shipping_outlined,
        title:
            context.tr(failed ? 'transfers_load_error' : 'no_transfers_title'),
        message: failed ? null : context.tr('no_transfers_msg'),
      );
    }
    // Lo que hay que recibir, arriba de todo.
    final incoming = inventory.incomingTransfers;
    final rows = [
      ...incoming,
      for (final transfer in transfers)
        if (!incoming.contains(transfer)) transfer,
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: rows.length,
      itemBuilder: (_, index) => _buildCard(context, rows[index]),
    );
  }

  Widget _buildCard(BuildContext context, StockTransfer transfer) {
    final lang = context.langCodeRead;
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);
    final incoming = transfer.isIncomingFor(restaurantId);
    final color = switch (transfer.status) {
      TransferStatus.sent => AppColors.amber,
      TransferStatus.cancelled => muted,
      TransferStatus.received =>
        transfer.missing > 0 ? AppColors.danger : AppColors.forestMid,
    };
    final actions = TransferActions(restaurantId);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TintedIcon(
                  icon: incoming
                      ? Icons.call_received_rounded
                      : Icons.call_made_rounded,
                  color: color,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${transferQuantity(transfer)} · '
                        '${transfer.productName}',
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          context.trRead(
                              incoming ? 'transfer_from' : 'transfer_to', {
                            'venue': transfer.otherVenueName(restaurantId),
                          }),
                          transfer.sentByName,
                          DateFormat.Md(lang)
                              .add_Hm()
                              .format(transfer.sentAt.toDate()),
                        ].join(' · '),
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(
                  label: transferStatusLabel(transfer, restaurantId, lang),
                  color: color,
                ),
              ],
            ),
            if (transfer.note case final note?) ...[
              const SizedBox(height: 8),
              Text(note, style: TextStyle(fontSize: 12, color: muted)),
            ],
            if (transfer.isPending && incoming && canReceive) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.fact_check_outlined, size: 17),
                  label: Text(context.trRead('transfer_receive_btn')),
                  onPressed: () => actions.receive(context, transfer),
                ),
              ),
            ],
            if (transfer.isPending && !incoming && canCancel) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.undo_rounded, size: 17),
                  label: Text(context.trRead('transfer_cancel_btn')),
                  onPressed: () => actions.cancel(context, transfer),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
