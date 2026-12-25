import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/operations_actions.dart';

String transferQuantity(StockTransfer transfer, [double? quantity]) =>
    '${formatQuantity(quantity ?? transfer.quantity)} ${transfer.unit}';

/// Situación de un envío, vista desde [venueId].
String transferStatusLabel(
        StockTransfer transfer, String venueId, String lang) =>
    switch (transfer.status) {
      TransferStatus.sent => AppStrings.translate(
          lang,
          switch ((transfer.isIncomingFor(venueId), transfer.isReturn)) {
            (true, false) => 'transfer_to_receive',
            (true, true) => 'transfer_return_to_receive',
            (false, false) => 'transfer_on_the_way',
            (false, true) => 'transfer_returning',
          }),
      TransferStatus.cancelled =>
        AppStrings.translate(lang, 'transfer_cancelled'),
      TransferStatus.received when transfer.missing > 0 => AppStrings.translate(
          lang,
          'transfer_short',
          {'qty': transferQuantity(transfer, transfer.missing)}),
      TransferStatus.received when transfer.returnedQuantity > 0 =>
        AppStrings.translate(lang, 'transfer_returned',
            {'qty': transferQuantity(transfer, transfer.returnedQuantity)}),
      TransferStatus.received =>
        AppStrings.translate(lang, 'transfer_received'),
    };

/// Enviar, recibir y cancelar stock entre locales, en Android y en la web.
class TransferActions extends OperationsActions {
  const TransferActions(super.restaurantId);

  /// Si desde este local se puede mandar stock a otro.
  static bool canSend(BuildContext context, String restaurantId) =>
      context.watch<AppConfigProvider>().canManageRestaurant(restaurantId) &&
      context.select<InventoryManagementProvider, bool>(
          (inventory) => inventory.otherVenues.isNotEmpty);

  /// Pide destino y cantidades, y envía. Devuelve si quedó enviado.
  Future<bool> send(BuildContext context, List<InventoryItem> items) async {
    final inventory = context.read<InventoryManagementProvider>();
    final config = context.read<AppConfigProvider>();
    final categories = context.read<ProductCatalogProvider>().categories;
    final available = [
      for (final item in items)
        if (item.quantity > 0) item,
    ];
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.trRead('transfer_no_stock'))));
      return false;
    }
    final order = await showDialog<_Order>(
      context: context,
      builder: (_) =>
          _SendDialog(items: available, venues: inventory.otherVenues),
    );
    final user = config.currentUser;
    if (order == null || user == null || !context.mounted) return false;
    final lang = context.langCodeRead;
    final name = staffName(context);
    return run(context, () async {
      // Todos a la vez: sin conexión cada uno queda esperando en su cola.
      await Future.wait([
        for (final MapEntry(key: item, value: quantity)
            in order.quantities.entries)
          inventory.sendTransfer(
            item: item,
            restaurantId: restaurantId,
            restaurantName: config.selectedRestaurant?.name ?? '',
            to: order.venue,
            quantity: quantity,
            categoryName: categories
                .where((category) => category.id == item.categoryId)
                .firstOrNull
                ?.name,
            note: order.note,
            user: user,
            userName: name,
          ),
      ]);
      return AppStrings.translatePlural(lang, 'transfer_sent_msg',
          order.quantities.length, {'venue': order.venue.name});
    });
  }

  /// Pide lo contado y dónde se guarda, y lo suma al stock.
  Future<void> receive(BuildContext context, StockTransfer transfer) async {
    final inventory = context.read<InventoryManagementProvider>();
    final categories = context.read<ProductCatalogProvider>().categories;
    final user = context.read<AppConfigProvider>().currentUser;
    final receipt = await showDialog<_Receipt>(
      context: context,
      builder: (_) => _ReceiveDialog(
        transfer: transfer,
        matches: inventory.matchesFor(transfer),
        locations: inventory.locations,
      ),
    );
    if (receipt == null || user == null || !context.mounted) return;
    final lang = context.langCodeRead;
    final name = staffName(context);
    final category = InventoryQuery.fold(transfer.categoryName?.trim() ?? '');
    await run(context, () async {
      await inventory.receiveTransfer(
        transfer: transfer,
        receivedQuantity: receipt.quantity,
        returnedQuantity: receipt.quantity - receipt.kept,
        into: receipt.spot?.item,
        locationId: receipt.spot?.locationId,
        categoryId: categories
            .where((c) => InventoryQuery.fold(c.name.trim()) == category)
            .firstOrNull
            ?.id,
        user: user,
        userName: name,
      );
      final returned = receipt.quantity - receipt.kept;
      return [
        AppStrings.translate(lang, 'transfer_received_msg', {
          'qty': transferQuantity(transfer, receipt.kept),
          'name': transfer.productName,
        }),
        if (returned > 0)
          AppStrings.translate(lang, 'transfer_return_hint', {
            'qty': transferQuantity(transfer, returned),
            'venue': transfer.fromVenueName,
          }),
      ].join(' ');
    });
  }

  Future<void> cancel(BuildContext context, StockTransfer transfer) async {
    final inventory = context.read<InventoryManagementProvider>();
    final user = context.read<AppConfigProvider>().currentUser;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('transfer_cancel_title')),
        content: Text(ctx.tr('transfer_cancel_msg', {
          'qty': transferQuantity(transfer),
          'name': transfer.productName,
        })),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('transfer_keep')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('transfer_cancel_btn')),
          ),
        ],
      ),
    );
    if (confirmed != true || user == null || !context.mounted) return;
    final lang = context.langCodeRead;
    final name = staffName(context);
    await run(context, () async {
      await inventory.cancelTransfer(
          transfer: transfer, user: user, userName: name);
      return AppStrings.translate(lang, 'transfer_cancelled_msg');
    });
  }
}

typedef _Order = ({
  CompanyVenue venue,
  Map<InventoryItem, double> quantities,
  String note,
});

class _SendDialog extends StatefulWidget {
  final List<InventoryItem> items;
  final List<CompanyVenue> venues;

  const _SendDialog({required this.items, required this.venues});

  @override
  State<_SendDialog> createState() => _SendDialogState();
}

class _SendDialogState extends State<_SendDialog> {
  late final _quantities = [
    for (final _ in widget.items) TextEditingController(),
  ];
  final _note = TextEditingController();
  late CompanyVenue? _venue =
      widget.venues.length == 1 ? widget.venues.single : null;
  bool _submitted = false;

  @override
  void dispose() {
    for (final controller in _quantities) {
      controller.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  double? _valid(int index) {
    final value =
        FormValidators.parseLocalizedDouble(_quantities[index].text) ?? 0;
    return value > 0 && value <= widget.items[index].quantity ? value : null;
  }

  void _submit() {
    final quantities = {
      for (final (index, item) in widget.items.indexed)
        if (_valid(index) case final value?) item: value,
    };
    final venue = _venue;
    if (venue == null || quantities.length < widget.items.length) {
      setState(() => _submitted = true);
      return;
    }
    Navigator.pop<_Order>(
        context, (venue: venue, quantities: quantities, note: _note.text));
  }

  @override
  Widget build(BuildContext context) => operationDialog(
        context,
        title: context.tr('transfer_send'),
        fields: [
          DropdownButtonFormField<CompanyVenue>(
            value: _venue,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: context.tr('transfer_destination'),
              errorText: _submitted && _venue == null
                  ? context.tr('transfer_pick_destination')
                  : null,
            ),
            items: [
              for (final venue in widget.venues)
                DropdownMenuItem(value: venue, child: Text(venue.name)),
            ],
            onChanged: (venue) => setState(() => _venue = venue),
          ),
          for (final (index, item) in widget.items.indexed)
            TextField(
              controller: _quantities[index],
              autofocus: index == 0,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: item.productName,
                suffixText: item.inventoryUnit,
                helperText: context.tr('transfer_available', {
                  'qty': '${formatQuantity(item.quantity)} '
                      '${item.inventoryUnit}',
                }),
                errorText: _submitted && _valid(index) == null
                    ? context.tr('transfer_quantity_error',
                        {'max': formatQuantity(item.quantity)})
                    : null,
              ),
            ),
          TextField(
            controller: _note,
            maxLength: 200,
            decoration: InputDecoration(
              labelText: context.tr('observation_optional'),
              counterText: '',
            ),
          ),
        ],
        confirmLabel: context.tr('transfer_send_btn'),
        onConfirm: _submit,
      );
}

/// Dónde guardar lo que llega: sumarlo a [item] o un artículo nuevo.
typedef _Spot = ({InventoryItem? item, String? locationId, String? name});

/// Cuánto llegó, cuánto de eso se quedan y dónde se guarda.
typedef _Receipt = ({double quantity, double kept, _Spot? spot});

class _ReceiveDialog extends StatefulWidget {
  final StockTransfer transfer;
  final List<InventoryItem> matches;
  final List<InventoryLocation> locations;

  const _ReceiveDialog({
    required this.transfer,
    required this.matches,
    required this.locations,
  });

  @override
  State<_ReceiveDialog> createState() => _ReceiveDialogState();
}

class _ReceiveDialogState extends State<_ReceiveDialog> {
  late final _quantity =
      TextEditingController(text: formatQuantity(widget.transfer.quantity));

  /// Mientras no se toque, se quedan con todo lo que llegó.
  late final _keep = TextEditingController(text: _quantity.text);
  bool _keepEdited = false;

  /// Primero donde ya está ese producto, después las demás ubicaciones.
  late final List<_Spot> _spots = _buildSpots();
  late int? _spot = widget.matches.isNotEmpty || _spots.length == 1 ? 0 : null;
  bool _submitted = false;

  List<_Spot> _buildSpots() {
    final names = {for (final l in widget.locations) l.id: l.name};
    final used = {for (final item in widget.matches) item.locationId};
    final spots = <_Spot>[
      for (final item in widget.matches)
        (
          item: item,
          locationId: item.locationId,
          name: names[item.locationId],
        ),
      for (final location in widget.locations)
        if (!used.contains(location.id))
          (item: null, locationId: location.id, name: location.name),
    ];
    return spots.isEmpty
        ? const [(item: null, locationId: null, name: null)]
        : spots;
  }

  @override
  void dispose() {
    _quantity.dispose();
    _keep.dispose();
    super.dispose();
  }

  double? get _kept {
    // Lo que ya vuelve no se devuelve otra vez.
    if (widget.transfer.isReturn) return _received;
    final received = _received;
    final value = FormValidators.parseLocalizedDouble(_keep.text);
    return received != null && value != null && value >= 0 && value <= received
        ? value
        : null;
  }

  double? get _received {
    final value = FormValidators.parseLocalizedDouble(_quantity.text);
    return value != null && value >= 0 && value <= widget.transfer.quantity
        ? value
        : null;
  }

  void _submit() {
    final received = _received;
    final kept = _kept;
    final spot = _spot;
    if (received == null || kept == null || (kept > 0 && spot == null)) {
      setState(() => _submitted = true);
      return;
    }
    Navigator.pop<_Receipt>(context, (
      quantity: received,
      kept: kept,
      spot: spot == null ? null : _spots[spot],
    ));
  }

  String _labelOf(_Spot spot) {
    final name = spot.name ?? context.tr('no_location_short');
    return switch (spot.item) {
      final item? => '$name · ${context.tr('transfer_available', {
              'qty': '${formatQuantity(item.quantity)} ${item.inventoryUnit}',
            })}',
      null => name,
    };
  }

  @override
  Widget build(BuildContext context) {
    final transfer = widget.transfer;
    final received = _received;
    final missing = received == null ? 0.0 : transfer.quantity - received;
    final kept = _kept;
    final returned = received == null || kept == null ? 0.0 : received - kept;
    final note = transfer.note;
    return operationDialog(
      context,
      title: context.tr('transfer_receive_title', {
        'name': transfer.productName,
      }),
      fields: [
        Text(context.tr('transfer_receive_summary', {
          'venue': transfer.fromVenueName,
          'qty': transferQuantity(transfer),
          'user': transfer.sentByName,
        })),
        if (note != null) Text('“$note”'),
        TextField(
          controller: _quantity,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (text) => setState(() {
            if (!_keepEdited) _keep.text = text;
          }),
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: context.tr('transfer_received_quantity'),
            suffixText: transfer.unit,
            helperText: missing > 0
                ? context.tr('transfer_missing_hint',
                    {'qty': transferQuantity(transfer, missing)})
                : null,
            helperMaxLines: 2,
            errorText: received == null
                ? context.tr('transfer_received_error',
                    {'max': formatQuantity(transfer.quantity)})
                : null,
          ),
        ),
        if (received != 0 && !transfer.isReturn)
          TextField(
            controller: _keep,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _keepEdited = true),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: context.tr('transfer_kept_quantity'),
              suffixText: transfer.unit,
              helperText: returned > 0
                  ? context.tr('transfer_return_hint', {
                      'qty': transferQuantity(transfer, returned),
                      'venue': transfer.fromVenueName,
                    })
                  : null,
              helperMaxLines: 2,
              errorText: received != null && kept == null
                  ? context.tr('transfer_received_error',
                      {'max': formatQuantity(received)})
                  : null,
            ),
          ),
        if (kept != 0)
          DropdownButtonFormField<int>(
            value: _spot,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: context.tr('where_stored'),
              errorText: _submitted && _spot == null
                  ? context.tr('transfer_pick_location')
                  : null,
            ),
            items: [
              for (final (index, spot) in _spots.indexed)
                DropdownMenuItem(
                  value: index,
                  child: Text(_labelOf(spot), overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (spot) => setState(() => _spot = spot),
          ),
      ],
      confirmLabel: context.tr('transfer_receive_btn'),
      onConfirm: _submit,
    );
  }
}
