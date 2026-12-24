import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';

/// Búsqueda y filtros del inventario web, siempre a la vista y en una línea.
class WebInventoryFilters extends StatelessWidget {
  /// Por debajo, los nombres largos se recortan para no pasar de una línea.
  static const double _wideMinWidth = 1280;
  static const double _narrowLabelWidth = 84;

  final InventoryQuery query;
  final TextEditingController searchController;
  final InventoryNames names;
  final Set<String> stations;
  final ValueChanged<InventoryQuery> onChanged;
  final VoidCallback onClear;

  const WebInventoryFilters({
    super.key,
    required this.query,
    required this.searchController,
    required this.names,
    required this.stations,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.langCode;
    return WebSheetToolbar(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _wideMinWidth;
          final labelWidth =
              wide ? WebFilterMenu.defaultLabelWidth : _narrowLabelWidth;
          return Row(spacing: 5, children: [
            Expanded(
              child: WebSearchField(
                controller: searchController,
                onChanged: (text) => onChanged(query.copyWith(search: text)),
              ),
            ),
            WebFilterMenu(
              maxLabelWidth: labelWidth,
              label: context.tr('filter_type'),
              allLabel: context.tr('all_types'),
              options: {
                for (final type in ItemType.values)
                  type.name: HospitalityPresets.itemTypeLabel(type, lang),
              },
              selected: query.type?.name,
              onSelected: (name) => onChanged(query.copyWith(
                  type: () =>
                      name == null ? null : ItemType.values.byName(name))),
            ),
            WebFilterMenu(
              maxLabelWidth: labelWidth,
              label: context.tr('filter_location'),
              allLabel: context.tr('all_locations'),
              options: names.locations,
              selected: query.locationId,
              onSelected: (id) =>
                  onChanged(query.copyWith(locationId: () => id)),
            ),
            WebFilterMenu(
              maxLabelWidth: labelWidth,
              label: context.tr('filter_category'),
              allLabel: context.tr('all_categories'),
              options: names.categories,
              selected: query.categoryId,
              onSelected: (id) =>
                  onChanged(query.copyWith(categoryId: () => id)),
            ),
            WebFilterMenu(
              maxLabelWidth: labelWidth,
              label: context.tr('web_inv_col_supplier'),
              allLabel: context.tr('web_inv_all_suppliers'),
              options: names.suppliers,
              selected: query.supplierId,
              onSelected: (id) =>
                  onChanged(query.copyWith(supplierId: () => id)),
            ),
            WebFilterMenu(
              maxLabelWidth: labelWidth,
              label: context.tr('web_inv_col_station'),
              allLabel: context.tr('web_inv_all_posts'),
              options: {
                for (final station in stations)
                  station: HospitalityPresets.stationLabel(station, lang),
              },
              selected: query.station,
              onSelected: (station) =>
                  onChanged(query.copyWith(station: () => station)),
            ),
            if (query.hasFilters) _buildClear(context, wide: wide),
          ]);
        },
      ),
    );
  }

  Widget _buildClear(BuildContext context, {required bool wide}) {
    final label = context.tr('clear_filters');
    const icon = Icon(Icons.filter_alt_off_outlined, size: 14);
    final style = TextButton.styleFrom(
      foregroundColor: WebPalette.primaryInk(context),
      minimumSize: const Size(WebSheet.controlHeight, WebSheet.controlHeight),
      padding: EdgeInsets.symmetric(horizontal: wide ? 8 : 0),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: webSans(context, fontSize: 11.5, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(WebSheet.controlRadius),
      ),
    );
    return wide
        ? TextButton.icon(
            style: style,
            onPressed: onClear,
            icon: icon,
            label: Text(label),
          )
        : Tooltip(
            message: label,
            child: TextButton(style: style, onPressed: onClear, child: icon),
          );
  }
}
