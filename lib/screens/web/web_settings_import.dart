import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/inventory/csv_import_screen.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:provider/provider.dart';

typedef _Row = (int, ParsedCsvItem);

/// Importar productos: el CSV a la izquierda y cómo va a quedar a la derecha.
class WebSettingsImport extends StatefulWidget {
  final String restaurantId;

  const WebSettingsImport({super.key, required this.restaurantId});

  @override
  State<WebSettingsImport> createState() => _WebSettingsImportState();
}

class _WebSettingsImportState extends State<WebSettingsImport> {
  final _csv = TextEditingController();
  List<ParsedCsvItem> _rows = const [];
  bool _importing = false;

  @override
  void dispose() {
    _csv.dispose();
    super.dispose();
  }

  void _parse() => setState(() => _rows = CsvInventoryParser.parse(_csv.text));

  void _loadSample() {
    _csv.text = CsvInventoryParser.sampleTemplate;
    _parse();
  }

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    setState(() => _importing = true);
    final result = await importCsvItems(
      _rows,
      restaurantId: widget.restaurantId,
      inventory: context.read<InventoryManagementProvider>(),
      catalog: context.read<ProductCatalogProvider>(),
      firestore: context.read<FirestoreService>(),
      user: context.read<AppConfigProvider>().currentUser,
    );
    messenger.showSnackBar(SnackBar(content: Text(result.message(lang))));
    if (!mounted) return;
    setState(() => _importing = false);
    // Si se cortó, el texto queda para seguir con el resto.
    if (result.error == null) {
      _csv.clear();
      _parse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryManagementProvider>();
    final present = csvRowsInInventory(
      _rows,
      items: inventory.inventoryItems,
      locations: inventory.locations,
    );
    final pending = _rows.length - present.length;
    return WebTablePage(
      toolbar: [
        WebButton(
          dense: true,
          icon: Icons.description_outlined,
          label: context.tr('load_sample_template'),
          enabled: !_importing,
          onPressed: _loadSample,
        ),
        WebPrimaryButton(
          dense: true,
          icon: Icons.upload_file_rounded,
          label: context.tr('csv_import_btn', {'count': pending}),
          enabled: pending > 0 && !_importing,
          onPressed: _import,
        ),
      ],
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: TextField(
                key: const ValueKey('csv_text'),
                controller: _csv,
                enabled: !_importing,
                expands: true,
                maxLines: null,
                textAlignVertical: TextAlignVertical.top,
                style: webMono(context, fontSize: 11.5),
                decoration: const InputDecoration(
                  hintText: CsvInventoryParser.sampleTemplate,
                  hintMaxLines: 12,
                  contentPadding: EdgeInsets.all(12),
                ),
                onChanged: (_) => _parse(),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: _rows.isEmpty
                ? WebTableEmpty(
                    icon: Icons.table_rows_outlined,
                    title: context.tr('csv_bulk_title'),
                    message: context.tr('csv_bulk_subtitle'),
                  )
                : _buildPreview(present),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(Set<int> present) {
    final lang = context.langCode;
    WebColumn<_Row> number(String label, double? Function(ParsedCsvItem) of) =>
        WebColumn(
          label: context.tr(label),
          width: 82,
          alignEnd: true,
          cell: (_, row) => WebCellText(
            switch (of(row.$2)) {
              final value? => formatQuantity(value),
              null => null,
            },
            mono: true,
          ),
        );
    WebColumn<_Row> text(String label, String? Function(ParsedCsvItem) of,
            {double minTableWidth = 0}) =>
        WebColumn(
          label: context.tr(label),
          flex: 2,
          minTableWidth: minTableWidth,
          cell: (_, row) => WebCellText(of(row.$2), tooltip: true),
        );
    return WebDataTable<_Row>(
      rows: _rows.indexed.toList(),
      idOf: (row) => '${row.$1}',
      columns: [
        WebColumn(
          label: context.tr('web_inv_col_product'),
          flex: 3,
          cell: (_, row) =>
              WebCellText(row.$2.name, strong: true, tooltip: true),
        ),
        WebColumn(
          label: context.tr('web_col_status'),
          width: 74,
          cell: (_, row) => WebCellText(
            present.contains(row.$1) ? context.tr('csv_row_existing') : null,
          ),
        ),
        number('web_inv_col_stock', (item) => item.quantity),
        text('pdf_col_unit', (item) => item.unit),
        number('web_inv_col_min', (item) => item.minStock),
        text('locations', (item) => item.locationName),
        text('categories', (item) => item.categoryName, minTableWidth: 620),
        text(
          'web_inv_col_station',
          (item) => switch (item.station) {
            final station? => HospitalityPresets.stationLabel(station, lang),
            null => null,
          },
          minTableWidth: 720,
        ),
      ],
    );
  }
}
