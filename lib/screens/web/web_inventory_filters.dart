import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';

/// Búsqueda y filtros del inventario web, siempre a la vista.
class WebInventoryFilters extends StatelessWidget {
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          WebSearchField(
            controller: searchController,
            onChanged: (text) => onChanged(query.copyWith(search: text)),
          ),
          WebSegmentedControl<StockFilter>(
            segments: [
              for (final (value, label) in const [
                (StockFilter.all, 'filter_all'),
                (StockFilter.low, 'filter_low'),
                (StockFilter.out, 'filter_out'),
                (StockFilter.expiring, 'filter_expiring'),
              ])
                WebSegment(value: value, label: context.tr(label)),
            ],
            selected: query.stock,
            onChanged: (stock) => onChanged(query.copyWith(stock: stock)),
          ),
          WebFilterMenu(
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
            label: context.tr('filter_location'),
            allLabel: context.tr('all_locations'),
            options: names.locations,
            selected: query.locationId,
            onSelected: (id) => onChanged(query.copyWith(locationId: () => id)),
          ),
          WebFilterMenu(
            label: context.tr('filter_category'),
            allLabel: context.tr('all_categories'),
            options: names.categories,
            selected: query.categoryId,
            onSelected: (id) => onChanged(query.copyWith(categoryId: () => id)),
          ),
          WebFilterMenu(
            label: context.tr('web_inv_col_supplier'),
            allLabel: context.tr('web_inv_all_suppliers'),
            options: names.suppliers,
            selected: query.supplierId,
            onSelected: (id) => onChanged(query.copyWith(supplierId: () => id)),
          ),
          WebFilterMenu(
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
          if (query.hasFilters)
            WebButton(
              icon: Icons.filter_alt_off_outlined,
              label: context.tr('clear_filters'),
              onPressed: onClear,
            ),
        ],
      ),
    );
  }
}
