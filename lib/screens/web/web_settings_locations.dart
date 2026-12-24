import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_settings_form.dart';
import 'package:mi_despensa_app/screens/web/web_settings_list.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/utils/catalog_rules.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/item_group.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/location_labels.dart';
import 'package:provider/provider.dart';

/// Ubicaciones: dónde se guarda cada producto y qué equipos son de frío.
class WebSettingsLocations extends StatefulWidget {
  final String restaurantId;
  final WebFormController form;
  final bool loading;

  const WebSettingsLocations({
    super.key,
    required this.restaurantId,
    required this.form,
    required this.loading,
  });

  @override
  State<WebSettingsLocations> createState() => _WebSettingsLocationsState();
}

class _WebSettingsLocationsState extends State<WebSettingsLocations> {
  static const _texts = WebSettingsTexts(
    title: 'locations',
    add: 'new_location_title',
    edit: 'edit_location_title',
    deleteTitle: 'delete_location_title',
    deleteMessage: 'delete_location_msg',
    deleted: 'location_deleted_msg',
    emptyTitle: 'no_fridges_title',
    emptyMessage: 'no_fridges_msg',
  );

  bool _busy = false;

  Future<void> _run(Future<void> Function() task) async {
    setState(() => _busy = true);
    await task();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _addSuggested() async {
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    String message;
    try {
      final added = await context
          .read<InventoryManagementProvider>()
          .seedDefaultLocations(widget.restaurantId);
      message = added == 0
          ? AppStrings.translate(lang, 'suggested_locations_exist')
          : AppStrings.translate(
              lang, 'suggested_locations_added', {'count': added});
    } catch (e) {
      message = AppStrings.translate(lang, 'locations_add_error', {'error': e});
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  static String? _rangeOf(InventoryLocation location) {
    if (!location.isColdStorage) return null;
    String side(double? value) => value == null ? '—' : formatQuantity(value);
    return '${side(location.minTempCelsius)} … '
        '${side(location.maxTempCelsius)} °C';
  }

  static String? _lastOf(InventoryLocation location) =>
      switch (location.lastTempCelsius) {
        final celsius? when location.isColdStorage =>
          '${celsius.toStringAsFixed(1)} °C',
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryManagementProvider>();
    final locations = inventory.locations;
    return WebSettingsList<InventoryLocation>(
      restaurantId: widget.restaurantId,
      form: widget.form,
      group: ItemGroup.location,
      texts: _texts,
      rows: locations,
      loading: widget.loading,
      idOf: (location) => location.id,
      nameOf: (location) => location.name,
      searchIn: (_) => const [],
      error: inventory.error,
      toolbar: [
        WebButton(
          dense: true,
          icon: Icons.qr_code_2_rounded,
          label: context.tr('print_labels_title'),
          enabled: !_busy && locations.isNotEmpty,
          onPressed: () => _run(() => shareLocationLabels(
                context,
                locations,
                context.read<AppConfigProvider>().selectedRestaurant?.name ??
                    '',
              )),
        ),
        WebButton(
          dense: true,
          icon: Icons.auto_awesome_outlined,
          label: context.tr('add_suggested_locations_btn'),
          enabled: !_busy,
          onPressed: () => _run(_addSuggested),
        ),
      ],
      columns: [
        WebColumn(
          label: context.tr('web_set_cold'),
          width: 90,
          sortKey: (location) => location.isColdStorage ? 0 : 1,
          text: (location) => location.isColdStorage ? 'HACCP' : null,
          cell: (_, location) =>
              WebCellText(location.isColdStorage ? 'HACCP' : null),
        ),
        WebColumn(
          label: context.tr('web_col_range'),
          width: 140,
          text: _rangeOf,
          cell: (_, location) => WebCellText(_rangeOf(location), mono: true),
        ),
        WebColumn(
          label: context.tr('web_col_last_measure'),
          width: 130,
          alignEnd: true,
          sortKey: (location) =>
              location.isColdStorage ? location.lastTempCelsius : null,
          text: _lastOf,
          cell: (_, location) => WebCellText(
            _lastOf(location),
            mono: true,
            color: switch (location.lastTempCelsius) {
              final celsius? when !location.isTemperatureInRange(celsius) =>
                WebPalette.danger(context),
              _ => null,
            },
          ),
        ),
      ],
      fieldsOf: (location) => [
        WebFormField(
          'name',
          context.tr('name'),
          initial: location?.name ?? '',
          hint: context.tr('location_name_hint'),
        ),
        WebFormField(
          'cold',
          context.tr('cold_haccp_switch'),
          isSwitch: true,
          initial: location?.isColdStorage ?? false ? formOn : '',
        ),
        WebFormField(
          'min',
          context.tr('min_temp_label'),
          initial: formatQuantity(location?.minTempCelsius ?? 0),
          onlyWith: 'cold',
        ),
        WebFormField(
          'max',
          context.tr('max_temp_label'),
          initial: formatQuantity(location?.maxTempCelsius ?? 4),
          onlyWith: 'cold',
        ),
      ],
      validate: (values, location) {
        final lang = context.langCodeRead;
        final name = catalogNameError(
          values['name'] ?? '',
          [
            for (final other in locations)
              if (other.id != location?.id) other.name,
          ],
          duplicateKey: 'duplicate_location_error',
          lang: lang,
        );
        final range = values['cold'] == formOn
            ? coldRangeError(values['min'] ?? '', values['max'] ?? '',
                lang: lang)
            : null;
        return {
          if (name != null) 'name': name,
          if (range != null) 'min': range,
        };
      },
      onSave: (values, location) => _save(values, location),
      onDelete: (location) =>
          inventory.deleteLocation(location.id, widget.restaurantId),
    );
  }

  Future<String> _save(FormValues values, InventoryLocation? location) async {
    final inventory = context.read<InventoryManagementProvider>();
    final lang = context.langCodeRead;
    final name = values['name'] ?? '';
    final cold = values['cold'] == formOn;
    double? limit(String id) =>
        cold ? FormValidators.parseLocalizedDouble(values[id]) : null;
    if (location == null) {
      await inventory.addLocation(
        name,
        widget.restaurantId,
        null,
        isColdStorage: cold,
        minTempCelsius: limit('min'),
        maxTempCelsius: limit('max'),
      );
    } else {
      await inventory.updateLocation(InventoryLocation(
        id: location.id,
        name: name,
        description: location.description,
        restaurantId: widget.restaurantId,
        isColdStorage: cold,
        minTempCelsius: limit('min'),
        maxTempCelsius: limit('max'),
      ));
    }
    return AppStrings.translate(lang, 'location_saved_msg', {'name': name});
  }
}
