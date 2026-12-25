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
import 'package:mi_despensa_app/utils/browser_files.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:provider/provider.dart';

typedef _Row = (int, ParsedCsvItem);

/// Importar productos: el archivo, o su texto pegado, a la izquierda y cómo va
/// a quedar a la derecha.
class WebSettingsImport extends StatefulWidget {
  final String restaurantId;
  final BrowserFiles files;

  const WebSettingsImport({
    super.key,
    required this.restaurantId,
    this.files = browserFiles,
  });

  @override
  State<WebSettingsImport> createState() => _WebSettingsImportState();
}

class _WebSettingsImportState extends State<WebSettingsImport> {
  final _csv = TextEditingController();
  List<ParsedCsvItem> _rows = const [];
  bool _importing = false;

  /// Archivo cargado; con él no se muestra el cuadro para pegar.
  String? _fileName;
  CsvFileProblem? _problem;
  bool _dragging = false;
  int _reading = 0;
  late final void Function() _stopDrops;

  @override
  void initState() {
    super.initState();
    _stopDrops = widget.files.listenDrops(
      onHover: (over) {
        if (over != _dragging) setState(() => _dragging = over);
      },
      onFile: _open,
    );
  }

  @override
  void dispose() {
    _stopDrops();
    _csv.dispose();
    super.dispose();
  }

  void _parse() => setState(() {
        _problem = null;
        _rows = CsvInventoryParser.parse(_csv.text);
      });

  void _loadSample() {
    _fileName = null;
    _csv.text = CsvInventoryParser.sampleTemplate;
    _parse();
  }

  void _clear() {
    _fileName = null;
    _csv.clear();
    _parse();
  }

  void _pick() =>
      widget.files.pick(accept: '.csv,.tsv,.txt,text/csv', onFile: _open);

  void _downloadTemplate() => widget.files.download(
        'mi_despensa.csv',
        CsvInventoryParser.templateFile(context.langCodeRead),
      );

  Future<void> _open(BrowserFile file) async {
    if (_importing || !mounted) return;
    // Si llega otro mientras se lee, vale el último.
    final turn = ++_reading;
    var rows = const <ParsedCsvItem>[];
    CsvFileProblem? problem;
    try {
      if (file.size > CsvInventoryParser.maxFileBytes) {
        throw const CsvFileException(CsvFileProblem.tooBig);
      }
      rows = CsvInventoryParser.parseFile(await file.read());
    } on CsvFileException catch (error) {
      problem = error.problem;
    } catch (error) {
      // El navegador no lo pudo leer: una carpeta, o el archivo se movió.
      debugPrint('No se pudo leer ${file.name}: $error');
      problem = CsvFileProblem.notText;
    }
    if (!mounted || turn != _reading || _importing) return;
    _csv.clear();
    setState(() {
      _rows = rows;
      _problem = problem;
      _fileName = problem == null ? file.name : null;
    });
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
    // Si se cortó, los renglones quedan para seguir con el resto.
    if (result.error == null) _clear();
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
        WebButton(
          dense: true,
          icon: Icons.download_rounded,
          label: context.tr('csv_download_template'),
          onPressed: _downloadTemplate,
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildDropZone(),
                  if (_fileName == null) ...[
                    const SizedBox(height: 10),
                    Expanded(child: _buildPasteBox()),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: switch (_problem) {
              final problem? => WebTableEmpty(
                  icon: Icons.error_outline_rounded,
                  title: context.tr('csv_file_error_title'),
                  message: context.tr(problem.key),
                ),
              null when _rows.isEmpty => WebTableEmpty(
                  icon: Icons.table_rows_outlined,
                  title: context.tr('csv_bulk_title'),
                  message: context.tr('csv_bulk_subtitle_web'),
                ),
              null => _buildPreview(present),
            },
          ),
        ],
      ),
    );
  }

  /// Dónde soltar el archivo, o el que ya se cargó.
  Widget _buildDropZone() {
    final fileName = _fileName;
    final active = _dragging && !_importing;
    final tint =
        active ? WebPalette.primary(context) : WebPalette.muted(context);
    return Container(
      key: const ValueKey('csv_drop_zone'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        color: active
            ? WebPalette.primary(context).withValues(alpha: 0.10)
            : WebPalette.surface2(context),
        borderRadius: BorderRadius.circular(WebColors.radius),
        border: Border.all(
          color: active ? tint : WebPalette.border(context),
          width: 2,
        ),
      ),
      child: Column(
        children: [
          Icon(
            fileName == null || active
                ? Icons.file_download_outlined
                : Icons.description_outlined,
            size: 30,
            color: tint,
          ),
          const SizedBox(height: 8),
          Text(
            active
                ? context.tr('csv_drop_now')
                : fileName ?? context.tr('csv_drop_here'),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: webSans(
              context,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: WebPalette.title(context),
            ),
          ),
          if (fileName != null) ...[
            const SizedBox(height: 4),
            Text(
              context.tr('csv_preview_title', {'count': _rows.length}),
              style: webSans(context,
                  fontSize: 12, color: WebPalette.muted(context)),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              WebButton(
                dense: true,
                icon: Icons.folder_open_rounded,
                label: context.tr(
                    fileName == null ? 'csv_choose_file' : 'csv_change_file'),
                enabled: !_importing,
                onPressed: _pick,
              ),
              if (fileName != null)
                WebButton(
                  dense: true,
                  icon: Icons.close_rounded,
                  label: context.tr('csv_remove_file'),
                  enabled: !_importing,
                  onPressed: _clear,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPasteBox() => TextField(
        key: const ValueKey('csv_text'),
        controller: _csv,
        enabled: !_importing,
        expands: true,
        maxLines: null,
        textAlignVertical: TextAlignVertical.top,
        style: webMono(context, fontSize: 11.5),
        decoration: InputDecoration(
          hintText:
              '${context.tr('csv_paste_hint')}\n\n${CsvInventoryParser.sampleTemplate}',
          hintMaxLines: 14,
          contentPadding: const EdgeInsets.all(12),
        ),
        onChanged: (_) => _parse(),
      );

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
