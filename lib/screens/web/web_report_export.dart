import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';

enum ReportFormat {
  pdf(Icons.picture_as_pdf_outlined, 'PDF'),
  csv(Icons.table_chart_outlined, 'CSV'),
  print(Icons.print_outlined, null);

  final IconData icon;

  /// null = se traduce.
  final String? fixedLabel;

  const ReportFormat(this.icon, this.fixedLabel);

  String label(BuildContext context) => fixedLabel ?? context.tr('print');
}

/// Lo que se exporta de un reporte, armado recién al pedirlo.
class ReportExport {
  final ReportType type;

  /// Clave del título y sus datos; el nombre del local se agrega solo.
  final String titleKey;
  final Map<String, Object?> titleParams;
  final List<InventoryItem>? items;
  final Map<String, dynamic>? valuation;
  final Map<String, dynamic>? movements;

  const ReportExport({
    required this.type,
    required this.titleKey,
    this.titleParams = const {},
    this.items,
    this.valuation,
    this.movements,
  });

  Future<void> send(BuildContext context, ReportFormat format) async {
    final sharing = context.read<SharingService>();
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    final restaurant =
        context.read<AppConfigProvider>().selectedRestaurant?.name ??
            AppStrings.translate(lang, 'restaurant_fallback');
    final title = AppStrings.translate(
        lang, titleKey, {...titleParams, 'name': restaurant});
    try {
      switch (format) {
        case ReportFormat.pdf:
          await sharing.sharePdf(
            reportType: type,
            title: title,
            restaurantName: restaurant,
            inventoryItems: items,
            valuationData: valuation,
            movementData: movements,
          );
        case ReportFormat.csv:
          await sharing.shareCsv(
            reportType: type,
            title: title,
            inventoryItems: items,
            valuationData: valuation,
            movementData: movements,
          );
        case ReportFormat.print:
          await sharing.printDocument(
            reportType: type,
            title: title,
            restaurantName: restaurant,
            inventoryItems: items,
            valuationData: valuation,
            movementData: movements,
          );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(AppStrings.translate(
            lang, 'report_generation_error', {'error': e})),
      ));
    }
  }
}

/// PDF, CSV e imprimir, siempre a la vista. [export] es null si no hay datos.
class WebExportButtons extends StatefulWidget {
  final ReportExport Function()? export;

  const WebExportButtons({super.key, required this.export});

  @override
  State<WebExportButtons> createState() => _WebExportButtonsState();
}

class _WebExportButtonsState extends State<WebExportButtons> {
  bool _busy = false;

  Future<void> _send(ReportExport export, ReportFormat format) async {
    setState(() => _busy = true);
    await export.send(context, format);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final export = widget.export;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, format) in ReportFormat.values.indexed) ...[
          if (index > 0) const SizedBox(width: 6),
          WebButton(
            dense: true,
            icon: format.icon,
            label: format.label(context),
            enabled: !_busy && export != null,
            onPressed: export == null ? null : () => _send(export(), format),
          ),
        ],
      ],
    );
  }
}

/// Las mismas opciones en un menú, para el inventario completo.
class WebExportMenu extends StatelessWidget {
  final String label;
  final ReportExport Function()? export;

  const WebExportMenu({super.key, required this.label, required this.export});

  @override
  Widget build(BuildContext context) {
    final export = this.export;
    return MenuAnchor(
      menuChildren: [
        for (final format in ReportFormat.values)
          MenuItemButton(
            leadingIcon: Icon(format.icon, size: 17),
            onPressed:
                export == null ? null : () => export().send(context, format),
            child: Text(format.label(context)),
          ),
      ],
      builder: (context, menu, _) => WebButton(
        icon: Icons.download_rounded,
        label: label,
        enabled: export != null,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}
