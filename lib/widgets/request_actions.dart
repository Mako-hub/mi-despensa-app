import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/stock_request.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/utils/company_summary.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/operations_actions.dart';

String requestQuantity(StockRequest request) =>
    '${formatQuantity(request.quantity)} ${request.unit}';

/// Situación de un pedido, vista desde [venueId].
String requestStatusLabel(StockRequest request, String venueId, String lang) =>
    AppStrings.translate(
        lang,
        switch (request.status) {
          RequestStatus.open => request.isForVenue(venueId)
              ? 'request_to_answer'
              : 'request_waiting',
          RequestStatus.accepted => 'request_accepted',
          RequestStatus.declined => 'request_declined',
          RequestStatus.cancelled => 'transfer_cancelled',
        });

/// Pedir stock a otro local de la empresa y responder lo que piden.
class RequestActions extends OperationsActions {
  const RequestActions(super.restaurantId);

  /// Los otros locales que tienen [product], y cuánto.
  static Map<CompanyVenue, double> sourcesOf(
          CompanyProduct product, InventoryManagementProvider inventory) =>
      {
        for (final venue in inventory.otherVenues)
          if (product.quantities[venue.id] case final available?
              when available > 0)
            venue: available,
      };

  /// Los [CompanyProduct.id] que este local ya pidió y esperan respuesta.
  Set<String> waiting(InventoryManagementProvider inventory) => {
        for (final request in inventory.requests)
          if (request.isOpen && !request.isForVenue(restaurantId))
            '${request.productId}/${request.unit}',
      };

  /// Pide [product] a uno de [sources], los locales con stock y cuánto tienen.
  Future<void> ask(BuildContext context, CompanyProduct product,
      Map<CompanyVenue, double> sources) async {
    final inventory = context.read<InventoryManagementProvider>();
    final config = context.read<AppConfigProvider>();
    final answer = await showDialog<_Ask>(
      context: context,
      builder: (_) => _AskDialog(product: product, sources: sources),
    );
    final user = config.currentUser;
    if (answer == null || user == null || !context.mounted) return;
    final lang = context.langCodeRead;
    final name = staffName(context);
    await run(context, () async {
      await inventory.requestStock(
        from: answer.venue,
        restaurantId: restaurantId,
        restaurantName: config.selectedRestaurant?.name ?? '',
        productId: product.productId,
        productName: product.name,
        unit: product.unit,
        quantity: answer.quantity,
        note: answer.note,
        user: user,
        userName: name,
      );
      return AppStrings.translate(
          lang, 'request_sent_msg', {'venue': answer.venue.name});
    });
  }

  /// Acepta: pide cuánto y de dónde sale, y crea el envío.
  Future<void> accept(BuildContext context, StockRequest request) async {
    final inventory = context.read<InventoryManagementProvider>();
    final config = context.read<AppConfigProvider>();
    final categories = context.read<ProductCatalogProvider>().categories;
    final items = inventory.stockFor(request);
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.trRead('transfer_no_stock'))));
      return;
    }
    final answer = await showDialog<_Answer>(
      context: context,
      builder: (_) => _AnswerDialog(
        request: request,
        items: items,
        locations: {for (final l in inventory.locations) l.id: l.name},
      ),
    );
    final user = config.currentUser;
    if (answer == null || user == null || !context.mounted) return;
    final lang = context.langCodeRead;
    final name = staffName(context);
    await run(context, () async {
      await inventory.sendTransfer(
        item: answer.item,
        restaurantId: restaurantId,
        restaurantName: config.selectedRestaurant?.name ?? '',
        to: inventory.otherVenues
                .where((venue) => venue.id == request.toVenueId)
                .firstOrNull ??
            CompanyVenue(id: request.toVenueId, name: request.toVenueName),
        quantity: answer.quantity,
        categoryName: categories
            .where((category) => category.id == answer.item.categoryId)
            .firstOrNull
            ?.name,
        note: request.note,
        request: request,
        user: user,
        userName: name,
      );
      return AppStrings.translatePlural(
          lang, 'transfer_sent_msg', 1, {'venue': request.toVenueName});
    });
  }

  Future<void> decline(BuildContext context, StockRequest request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('request_decline_title')),
        content: Text(ctx.tr('request_decline_msg', {
          'venue': request.toVenueName,
          'qty': requestQuantity(request),
          'name': request.productName,
        })),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('transfer_keep')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('request_decline_btn')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _close(
        context, request, RequestStatus.declined, 'request_declined_msg');
  }

  Future<void> cancel(BuildContext context, StockRequest request) => _close(
      context, request, RequestStatus.cancelled, 'request_cancelled_msg');

  Future<void> _close(BuildContext context, StockRequest request,
      RequestStatus status, String message) async {
    final inventory = context.read<InventoryManagementProvider>();
    final user = context.read<AppConfigProvider>().currentUser;
    if (user == null) return;
    final lang = context.langCodeRead;
    final name = staffName(context);
    await run(context, () async {
      await inventory.closeRequest(request, status, user: user, userName: name);
      return AppStrings.translate(lang, message);
    });
  }
}

double? _quantityIn(String text, double max) {
  final value = FormValidators.parseLocalizedDouble(text) ?? 0;
  return value > 0 && value <= max ? value : null;
}

typedef _Ask = ({CompanyVenue venue, double quantity, String note});

class _AskDialog extends StatefulWidget {
  final CompanyProduct product;
  final Map<CompanyVenue, double> sources;

  const _AskDialog({required this.product, required this.sources});

  @override
  State<_AskDialog> createState() => _AskDialogState();
}

class _AskDialogState extends State<_AskDialog> {
  final _quantity = TextEditingController();
  final _note = TextEditingController();

  /// De entrada, el que más tiene.
  late CompanyVenue _venue =
      widget.sources.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  bool _submitted = false;

  @override
  void dispose() {
    _quantity.dispose();
    _note.dispose();
    super.dispose();
  }

  double get _available => widget.sources[_venue]!;

  void _submit() {
    final quantity = _quantityIn(_quantity.text, _available);
    if (quantity == null) {
      setState(() => _submitted = true);
      return;
    }
    Navigator.pop<_Ask>(
        context, (venue: _venue, quantity: quantity, note: _note.text));
  }

  @override
  Widget build(BuildContext context) => operationDialog(
        context,
        title: context.tr('request_title', {'name': widget.product.name}),
        fields: [
          DropdownButtonFormField<CompanyVenue>(
            value: _venue,
            isExpanded: true,
            decoration:
                InputDecoration(labelText: context.tr('request_from_venue')),
            items: [
              for (final MapEntry(key: venue, value: available)
                  in widget.sources.entries)
                DropdownMenuItem(
                  value: venue,
                  child: Text(
                    '${venue.name} · ${context.tr('transfer_available', {
                          'qty': '${formatQuantity(available)} '
                              '${widget.product.unit}',
                        })}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (venue) => setState(() => _venue = venue ?? _venue),
          ),
          TextField(
            controller: _quantity,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: context.tr('request_quantity'),
              suffixText: widget.product.unit,
              errorText:
                  _submitted && _quantityIn(_quantity.text, _available) == null
                      ? context.tr('transfer_quantity_error',
                          {'max': formatQuantity(_available)})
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
        confirmLabel: context.tr('request_btn'),
        onConfirm: _submit,
      );
}

typedef _Answer = ({InventoryItem item, double quantity});

class _AnswerDialog extends StatefulWidget {
  final StockRequest request;

  /// De dónde puede salir, primero donde más hay.
  final List<InventoryItem> items;
  final Map<String, String> locations;

  const _AnswerDialog({
    required this.request,
    required this.items,
    required this.locations,
  });

  @override
  State<_AnswerDialog> createState() => _AnswerDialogState();
}

class _AnswerDialogState extends State<_AnswerDialog> {
  late InventoryItem _item = widget.items.first;
  late final _quantity = TextEditingController(
      text: formatQuantity(widget.request.quantity < _item.quantity
          ? widget.request.quantity
          : _item.quantity));

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  void _submit() {
    final quantity = _quantityIn(_quantity.text, _item.quantity);
    if (quantity == null) return;
    Navigator.pop<_Answer>(context, (item: _item, quantity: quantity));
  }

  String _labelOf(InventoryItem item) =>
      '${widget.locations[item.locationId] ?? context.tr('no_location_short')}'
      ' · ${context.tr('transfer_available', {
            'qty': '${formatQuantity(item.quantity)} ${item.inventoryUnit}',
          })}';

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final note = request.note;
    return operationDialog(
      context,
      title: context.tr('request_answer_title', {'name': request.productName}),
      fields: [
        Text(context.tr('request_summary', {
          'venue': request.toVenueName,
          'qty': requestQuantity(request),
          'user': request.requestedByName,
        })),
        if (note != null) Text('“$note”'),
        DropdownButtonFormField<InventoryItem>(
          value: _item,
          isExpanded: true,
          decoration:
              InputDecoration(labelText: context.tr('request_take_from')),
          items: [
            for (final item in widget.items)
              DropdownMenuItem(
                value: item,
                child: Text(_labelOf(item), overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (item) => setState(() => _item = item ?? _item),
        ),
        TextField(
          controller: _quantity,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: context.tr('transfer_quantity'),
            suffixText: request.unit,
            errorText: _quantityIn(_quantity.text, _item.quantity) == null
                ? context.tr('transfer_quantity_error',
                    {'max': formatQuantity(_item.quantity)})
                : null,
          ),
        ),
      ],
      confirmLabel: context.tr('transfer_send_btn'),
      onConfirm: _submit,
    );
  }
}
