import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/area.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/utils/catalog_rules.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/operations_actions.dart';
import 'package:mi_despensa_app/widgets/simple_scanner_screen.dart';

/// Áreas y retiros de stock, en Android y en la web.
class AreaActions extends OperationsActions {
  /// Cuánto se espera al servidor antes de avisar que no hay conexión.
  static const _slowAfter = Duration(seconds: 3);

  const AreaActions(super.restaurantId);

  /// Si se ofrece "Retirar": hace falta que el local tenga áreas.
  static bool canWithdraw(BuildContext context, String restaurantId) =>
      context.watch<AppConfigProvider>().canAdjustStock(restaurantId) &&
      context.select<InventoryManagementProvider, bool>(
          (inventory) => inventory.areas.isNotEmpty);

  /// Los equipos y utensilios no se consumen.
  static bool isWithdrawable(InventoryItem item) =>
      !item.isAsset && item.quantity > 0;

  Future<void> addSuggested(BuildContext context) {
    final inventory = context.read<InventoryManagementProvider>();
    final lang = context.langCodeRead;
    return run(context, () async {
      final added = await inventory.addSuggestedAreas(restaurantId, lang);
      return added == 0
          ? AppStrings.translate(lang, 'suggested_areas_exist')
          : AppStrings.translatePlural(lang, 'suggested_areas_added', added);
    });
  }

  /// Crea un área o cambia el nombre de [existing].
  Future<void> edit(BuildContext context, [Area? existing]) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _AreaDialog(existing: existing),
    );
    if (name == null || !context.mounted) return;
    final inventory = context.read<InventoryManagementProvider>();
    final lang = context.langCodeRead;
    await run(context, () async {
      await inventory.saveArea(restaurantId, name, id: existing?.id);
      return AppStrings.translate(lang, 'area_saved_msg', {'name': name});
    });
  }

  Future<void> delete(BuildContext context, Area area) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('delete_area_title')),
        content: Text(ctx.tr('delete_area_msg', {'name': area.name})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final inventory = context.read<InventoryManagementProvider>();
    final lang = context.langCodeRead;
    await run(context, () async {
      await inventory.deleteArea(restaurantId, area.id);
      return AppStrings.translate(
          lang, 'area_deleted_msg', {'name': area.name});
    });
  }

  /// Pide producto, cantidad y área, y lo descuenta. Con [item] ya elegido
  /// solo pide lo demás.
  Future<void> withdraw(BuildContext context, {InventoryItem? item}) async {
    final order = await showDialog<_Withdrawal>(
      context: context,
      builder: (_) => _WithdrawDialog(item: item),
    );
    if (order == null || !context.mounted) return;
    final inventory = context.read<InventoryManagementProvider>();
    final config = context.read<AppConfigProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    final user = config.currentUser;
    unawaited(config.setLastArea(order.area.id));
    // Sin conexión el retiro queda en cola: hay que decirlo, o lo repetirían.
    final slow = Timer(
      _slowAfter,
      () => messenger.showSnackBar(SnackBar(
        content: Text(AppStrings.translate(lang, 'withdraw_pending_msg')),
      )),
    );
    await run(context, () async {
      try {
        final taken = await inventory.withdrawStock(
          item: order.item,
          restaurantId: restaurantId,
          quantity: order.quantity,
          area: order.area,
          userEmail: user?.email ?? AppStrings.translate(lang, 'unknown'),
          userId: user?.uid,
        );
        final name = order.item.productName;
        return taken <= 0
            ? AppStrings.translate(lang, 'withdraw_no_stock', {'name': name})
            : AppStrings.translate(lang, 'withdraw_done_msg', {
                'qty': '${formatQuantity(taken)} ${order.item.inventoryUnit}',
                'name': name,
                'area': order.area.name,
              });
      } finally {
        slow.cancel();
      }
    });
  }
}

class _AreaDialog extends StatefulWidget {
  final Area? existing;

  const _AreaDialog({this.existing});

  @override
  State<_AreaDialog> createState() => _AreaDialogState();
}

class _AreaDialogState extends State<_AreaDialog> {
  late final _name = TextEditingController(text: widget.existing?.name);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final error = catalogNameError(
      _name.text,
      [
        for (final area in context.read<InventoryManagementProvider>().areas)
          if (area.id != widget.existing?.id) area.name,
      ],
      duplicateKey: 'duplicate_area_error',
      lang: context.langCodeRead,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, _name.text.trim());
  }

  @override
  Widget build(BuildContext context) => operationDialog(
        context,
        title: context
            .tr(widget.existing == null ? 'new_area_title' : 'edit_area_title'),
        fields: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: context.tr('name'),
              hintText: context.tr('area_name_hint'),
              errorText: _error,
              counterText: '',
            ),
          ),
        ],
        confirmLabel: context.tr('save'),
        onConfirm: _submit,
      );
}

typedef _Withdrawal = ({InventoryItem item, double quantity, Area area});

class _WithdrawDialog extends StatefulWidget {
  final InventoryItem? item;

  const _WithdrawDialog({this.item});

  @override
  State<_WithdrawDialog> createState() => _WithdrawDialogState();
}

class _WithdrawDialogState extends State<_WithdrawDialog> {
  static const _maxMatches = 6;

  final _search = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  late String? _itemId = widget.item?.id;
  late String? _areaId = context.read<AppConfigProvider>().lastAreaId;
  String? _scanError;
  bool _submitted = false;

  @override
  void dispose() {
    _search.dispose();
    _quantity.dispose();
    super.dispose();
  }

  double? _validFor(InventoryItem item) {
    final value = FormValidators.parseLocalizedDouble(_quantity.text) ?? 0;
    return value > 0 && value <= item.quantity ? value : null;
  }

  /// Suma o resta uno, sin salirse de lo que hay.
  void _step(InventoryItem item, int by) {
    final value =
        (FormValidators.parseLocalizedDouble(_quantity.text) ?? 0) + by;
    if (value <= 0 || value > item.quantity) return;
    setState(() => _quantity.text = formatQuantity(value));
  }

  void _pick(InventoryItem item) => setState(() {
        _itemId = item.id;
        _scanError = null;
        _submitted = false;
        // Lo habitual es uno; si queda menos, lo que haya.
        _quantity.text =
            item.quantity < 1 ? formatQuantity(item.quantity) : '1';
      });

  Future<void> _scan(List<InventoryItem> items) async {
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const SimpleScannerScreen()),
    );
    final code = scanned?.trim() ?? '';
    if (code.isEmpty || !mounted) return;
    final matches = [
      for (final item in items)
        if (code == 'ITEM:${item.id}' || code == item.productBarcode?.trim())
          item,
    ];
    if (matches.length == 1) return _pick(matches.single);
    setState(() {
      // El mismo producto en varios lugares: se elige de cuál sale.
      if (matches.isNotEmpty) _search.text = matches.first.productName;
      _scanError = matches.isEmpty
          ? context.trRead('code_not_found_msg', {'code': code})
          : null;
    });
  }

  void _submit(InventoryItem? item, Area? area) {
    final quantity = item == null ? null : _validFor(item);
    if (item == null || area == null || quantity == null) {
      setState(() => _submitted = true);
      return;
    }
    Navigator.pop<_Withdrawal>(
        context, (item: item, quantity: quantity, area: area));
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryManagementProvider>();
    final items = [
      for (final item in inventory.inventoryItems)
        if (AreaActions.isWithdrawable(item)) item,
    ];
    final item = items.where((item) => item.id == _itemId).firstOrNull;
    final areas = inventory.areas;
    final area = areas.where((area) => area.id == _areaId).firstOrNull ??
        (areas.length == 1 ? areas.single : null);
    final places = {for (final l in inventory.locations) l.id: l.name};
    return operationDialog(
      context,
      title: context.tr('withdraw_btn'),
      fields: item == null
          ? _productFields(items, places)
          : [
              _buildProduct(item, places),
              _buildQuantity(item, area),
              _buildAreas(areas, area),
            ],
      confirmLabel: context.tr('withdraw_btn'),
      onConfirm: item == null ? null : () => _submit(item, area),
    );
  }

  String _summaryOf(InventoryItem item, Map<String, String> places) => [
        context.tr('transfer_available', {
          'qty': '${formatQuantity(item.quantity)} ${item.inventoryUnit}',
        }),
        if (places[item.locationId] case final place?) place,
      ].join(' · ');

  List<Widget> _productFields(
      List<InventoryItem> items, Map<String, String> places) {
    final text = InventoryQuery.fold(_search.text.trim());
    final matches = [
      for (final item in items)
        if (InventoryQuery.fold(item.productName).contains(text) ||
            (text.isNotEmpty && item.productBarcode?.trim() == text))
          item,
    ]..sort((a, b) => InventoryQuery.fold(a.productName)
        .compareTo(InventoryQuery.fold(b.productName)));
    return [
      TextField(
        controller: _search,
        autofocus: true,
        onChanged: (_) => setState(() => _scanError = null),
        onSubmitted: (_) {
          if (matches.length == 1) _pick(matches.single);
        },
        decoration: InputDecoration(
          labelText: context.tr('withdraw_search'),
          prefixIcon: const Icon(Icons.search_rounded),
          errorText: _scanError,
          errorMaxLines: 2,
          suffixIcon: kIsWeb
              ? null
              : IconButton(
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  tooltip: context.tr('scan_qr_tooltip'),
                  onPressed: () => _scan(items),
                ),
        ),
      ),
      if (matches.isEmpty) Text(context.tr('no_results_title')),
      for (final item in matches.take(_maxMatches))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(item.productName,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(_summaryOf(item, places)),
          onTap: () => _pick(item),
        ),
    ];
  }

  Widget _buildProduct(InventoryItem item, Map<String, String> places) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(item.productName,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(_summaryOf(item, places)),
        trailing: widget.item != null
            ? null
            : IconButton(
                icon: const Icon(Icons.swap_horiz_rounded),
                tooltip: context.tr('withdraw_change_product'),
                onPressed: () => setState(() => _itemId = null),
              ),
      );

  Widget _buildQuantity(InventoryItem item, Area? area) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton.filledTonal(
            icon: const Icon(Icons.remove_rounded),
            iconSize: 28,
            tooltip: '-1',
            onPressed: () => _step(item, -1),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _quantity,
              // En el teléfono el teclado taparía las áreas.
              autofocus: kIsWeb,
              textAlign: TextAlign.center,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(item, area),
              decoration: InputDecoration(
                labelText: context.tr('withdraw_quantity'),
                suffixText: item.inventoryUnit,
                errorMaxLines: 2,
                errorText: _validFor(item) == null &&
                        (_submitted || _quantity.text.trim().isNotEmpty)
                    ? context.tr('transfer_quantity_error',
                        {'max': formatQuantity(item.quantity)})
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            icon: const Icon(Icons.add_rounded),
            iconSize: 28,
            tooltip: '+1',
            onPressed: () => _step(item, 1),
          ),
        ],
      );

  Widget _buildAreas(List<Area> areas, Area? selected) {
    final theme = Theme.of(context);
    final missing = _submitted && selected == null;
    return Align(
      alignment: Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr(missing ? 'withdraw_pick_area' : 'withdraw_area'),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: missing ? theme.colorScheme.error : null,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final area in areas)
                ChoiceChip(
                  label: Text(area.name),
                  selected: area.id == selected?.id,
                  onSelected: (_) => setState(() => _areaId = area.id),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
