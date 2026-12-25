import 'dart:convert';
import 'dart:typed_data';
import 'package:csv/csv.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/utils/currency.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/movement.dart';

enum ReportType {
  inventory,
  inventoryValuation,
  lowStock,
  expiry,
  movements,
}

abstract class SharingService {
  Future<void> sharePdf({
    required ReportType reportType,
    required String title,
    required String restaurantName,
    List<InventoryItem>? inventoryItems,
    Map<String, dynamic>? valuationData,
    Map<String, dynamic>? movementData,
  });

  Future<void> shareCsv({
    required ReportType reportType,
    required String title,
    List<InventoryItem>? inventoryItems,
    Map<String, dynamic>? valuationData,
    Map<String, dynamic>? movementData,
  });

  Future<void> printDocument({
    required ReportType reportType,
    required String title,
    required String restaurantName,
    List<InventoryItem>? inventoryItems,
    Map<String, dynamic>? valuationData,
    Map<String, dynamic>? movementData,
  });

  /// Abre la ventana de impresión con [sheet].
  Future<void> printSheet(
    PrintSheet sheet, {
    required String restaurantName,
    required String lang,
  });

  /// Abre la ventana de impresión con las etiquetas en una misma hoja.
  Future<void> printLabels(
    List<QrLabelSpec> labels, {
    required String title,
    required String restaurantName,
    required String lang,
  });
}

class SharingServiceImpl implements SharingService {
  SharingServiceImpl();

  String _t(String lang, String key, [Map<String, Object?>? params]) =>
      AppStrings.translate(lang, key, params);

  Future<Uint8List> _buildPdfBytes({
    required ReportType reportType,
    required String title,
    required String restaurantName,
    required String lang,
    List<InventoryItem>? inventoryItems,
    Map<String, dynamic>? valuationData,
    Map<String, dynamic>? movementData,
  }) async {
    switch (reportType) {
      case ReportType.inventoryValuation:
        if (valuationData == null) {
          throw ArgumentError(
              'valuationData is required for inventoryValuation report');
        }
        return PdfService.generateInventoryValuationPdf(
          valuationData,
          title,
          restaurantName,
          lang: lang,
        );
      case ReportType.lowStock:
        if (inventoryItems == null) {
          throw ArgumentError('inventoryItems is required for lowStock report');
        }
        return PdfService.generateLowStockPdf(
          inventoryItems,
          title,
          restaurantName,
          lang: lang,
        );
      case ReportType.expiry:
        if (inventoryItems == null) {
          throw ArgumentError('inventoryItems is required for expiry report');
        }
        return PdfService.generateExpiryPdf(
          inventoryItems,
          title,
          restaurantName,
          lang: lang,
        );
      case ReportType.movements:
        if (movementData == null) {
          throw ArgumentError('movementData is required for movements report');
        }
        return PdfService.generateMovementPdf(
          movementData,
          title,
          restaurantName,
          lang: lang,
        );
      case ReportType.inventory:
        if (inventoryItems == null) {
          throw ArgumentError(
              'inventoryItems is required for inventory report');
        }
        return PdfService.generateInventoryPdf(
          inventoryItems,
          title,
          restaurantName,
          lang: lang,
        );
    }
  }

  @override
  Future<void> sharePdf({
    required ReportType reportType,
    required String title,
    required String restaurantName,
    List<InventoryItem>? inventoryItems,
    Map<String, dynamic>? valuationData,
    Map<String, dynamic>? movementData,
  }) async {
    try {
      final lang = AppStrings.currentLocaleCode;
      final pdfBytes = await _buildPdfBytes(
        reportType: reportType,
        title: title,
        restaurantName: restaurantName,
        lang: lang,
        inventoryItems: inventoryItems,
        valuationData: valuationData,
        movementData: movementData,
      );

      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              pdfBytes,
              mimeType: 'application/pdf',
              name: '${_getFileName(title)}.pdf',
            ),
          ],
          text: title,
          downloadFallbackEnabled: true,
        ),
      );
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_compartir_pdf', {'error': '$e'}));
    }
  }

  @override
  Future<void> shareCsv({
    required ReportType reportType,
    required String title,
    List<InventoryItem>? inventoryItems,
    Map<String, dynamic>? valuationData,
    Map<String, dynamic>? movementData,
  }) async {
    try {
      final lang = AppStrings.currentLocaleCode;
      final csvBytes = await _generateCsv(
        reportType: reportType,
        title: title,
        lang: lang,
        inventoryItems: inventoryItems,
        valuationData: valuationData,
        movementData: movementData,
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              csvBytes,
              mimeType: 'text/csv',
              name: '${_getFileName(title)}.csv',
            ),
          ],
          text: title,
          downloadFallbackEnabled: true,
        ),
      );
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_compartir_csv', {'error': '$e'}));
    }
  }

  @override
  Future<void> printDocument({
    required ReportType reportType,
    required String title,
    required String restaurantName,
    List<InventoryItem>? inventoryItems,
    Map<String, dynamic>? valuationData,
    Map<String, dynamic>? movementData,
  }) async {
    try {
      final lang = AppStrings.currentLocaleCode;
      final pdfBytes = await _buildPdfBytes(
        reportType: reportType,
        title: title,
        restaurantName: restaurantName,
        lang: lang,
        inventoryItems: inventoryItems,
        valuationData: valuationData,
        movementData: movementData,
      );

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdfBytes,
        name: title,
      );
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_imprimir_documento', {'error': '$e'}));
    }
  }

  @override
  Future<void> printSheet(
    PrintSheet sheet, {
    required String restaurantName,
    required String lang,
  }) async {
    final bytes = await buildSheetPdf(
      sheet,
      restaurantName: restaurantName,
      lang: lang,
    );
    await Printing.layoutPdf(onLayout: (_) => bytes, name: sheet.title);
  }

  @override
  Future<void> printLabels(
    List<QrLabelSpec> labels, {
    required String title,
    required String restaurantName,
    required String lang,
  }) async {
    final bytes = await PdfService.generateQrLabelsPdf(
      [
        for (final label in labels)
          QrLabelSpec(
            code: label.code,
            title: printableText(label.title),
            subtitle: printableText(label.subtitle ?? ''),
          ),
      ],
      printableText(title),
      printableText(restaurantName),
      lang: lang,
    );
    await Printing.layoutPdf(onLayout: (_) => bytes, name: title);
  }

  Future<Uint8List> _generateCsv({
    required ReportType reportType,
    required String title,
    required String lang,
    List<InventoryItem>? inventoryItems,
    Map<String, dynamic>? valuationData,
    Map<String, dynamic>? movementData,
  }) async {
    final List<List<dynamic>> rows = [];

    switch (reportType) {
      case ReportType.inventoryValuation:
        if (valuationData == null) {
          throw ArgumentError('Valuation data missing');
        }
        rows.add([
          _t(lang, 'pdf_col_product'),
          _t(lang, 'pdf_col_qty'),
          _t(lang, 'pdf_col_unit'),
          labelWithCurrency(_t(lang, 'pdf_col_unit_cost')),
          labelWithCurrency(_t(lang, 'pdf_col_total_value')),
        ]);
        final items = valuationData['items'] as List<InventoryItem>? ?? [];
        for (final item in items) {
          final unitValue =
              item.averageCostPrice ?? item.lastPurchasePrice ?? 0;
          final totalValue = unitValue * item.quantity;
          rows.add([
            item.productName,
            item.quantity,
            item.inventoryUnit,
            unitValue,
            totalValue,
          ]);
        }
        break;

      case ReportType.lowStock:
        if (inventoryItems == null) {
          throw ArgumentError('Inventory items missing');
        }
        rows.add([
          _t(lang, 'pdf_col_product'),
          _t(lang, 'pdf_col_current_qty'),
          _t(lang, 'pdf_col_min_stock'),
          _t(lang, 'pdf_col_deficit'),
          _t(lang, 'pdf_col_unit'),
          _t(lang, 'pdf_col_needs_buy'),
        ]);
        for (final item in inventoryItems) {
          final deficit = item.minimumStockLevel - item.quantity;
          rows.add([
            item.productName,
            item.quantity,
            item.minimumStockLevel,
            deficit > 0 ? deficit : 0,
            item.inventoryUnit,
            deficit > 0 ? _t(lang, 'yes') : _t(lang, 'no'),
          ]);
        }
        break;

      case ReportType.expiry:
        if (inventoryItems == null) {
          throw ArgumentError('Inventory items missing');
        }
        rows.add([
          _t(lang, 'pdf_col_product'),
          _t(lang, 'pdf_col_qty'),
          _t(lang, 'pdf_col_unit'),
          _t(lang, 'pdf_col_expiry_date'),
          _t(lang, 'pdf_col_days_left'),
        ]);
        final now = DateTime.now();
        for (final item in inventoryItems) {
          final exp = item.expiryDate?.toDate();
          rows.add([
            item.productName,
            item.quantity,
            item.inventoryUnit,
            exp != null
                ? DateFormat.yMd(lang).format(exp)
                : _t(lang, 'pdf_not_available'),
            exp != null
                ? daysToExpiry(item, now)
                : _t(lang, 'pdf_not_available'),
          ]);
        }
        break;

      case ReportType.movements:
        if (movementData == null) {
          throw ArgumentError('Movement data missing');
        }
        rows.add([
          _t(lang, 'pdf_col_date'),
          _t(lang, 'pdf_col_product'),
          _t(lang, 'pdf_col_event'),
          _t(lang, 'pdf_col_user'),
          _t(lang, 'pdf_col_detail'),
        ]);
        final date = DateFormat.yMd(lang).add_Hm();
        for (final movement in Movement.fromReport(movementData, lang)) {
          rows.add([
            if (movement.date case final day?) date.format(day) else '',
            movement.product,
            Movement.typeLabel(movement.type, lang),
            movement.user,
            movement.describe(lang),
          ]);
        }
        break;

      case ReportType.inventory:
        if (inventoryItems == null) {
          throw ArgumentError('Inventory items missing');
        }
        rows.add([
          _t(lang, 'pdf_col_product'),
          _t(lang, 'pdf_col_qty'),
          _t(lang, 'pdf_col_unit'),
          _t(lang, 'pdf_col_min_stock'),
          _t(lang, 'pdf_col_max_stock'),
          _t(lang, 'pdf_col_last_update'),
        ]);
        for (final item in inventoryItems) {
          rows.add([
            item.productName,
            item.quantity,
            item.inventoryUnit,
            item.minimumStockLevel,
            item.maximumStockLevel ?? _t(lang, 'pdf_not_available'),
            DateFormat.yMd(lang).format(item.lastUpdated.toDate()),
          ]);
        }
        break;
    }

    final String csv = const ListToCsvConverter().convert(rows);
    return Uint8List.fromList(utf8.encode(csv));
  }

  String _getFileName(String title) {
    final now = DateTime.now();
    final formattedDate = DateFormat('yyyyMMdd_HHmmss').format(now);
    final cleanTitle = title.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    return '${cleanTitle}_$formattedDate';
  }
}
