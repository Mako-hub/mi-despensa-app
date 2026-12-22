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
      throw Exception('Error sharing PDF: $e');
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
      throw Exception('Error sharing CSV: $e');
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
      throw Exception('Error printing document: $e');
    }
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
          _t(lang, 'pdf_col_unit_cost'),
          _t(lang, 'pdf_col_total_value'),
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
        final today = DateTime(now.year, now.month, now.day);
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
                ? exp.difference(today).inDays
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
        final grouped = Map<String, List<Map<String, dynamic>>>.from(
            movementData['movementData'] ?? {});
        grouped.forEach((productName, events) {
          for (final m in events) {
            final ts = m['timestamp'];
            final dateStr = ts != null
                ? DateFormat.yMd(lang).add_Hm().format((ts as dynamic).toDate())
                : '';
            rows.add([
              dateStr,
              productName,
              m['eventType'] ?? '',
              m['user'] ?? _t(lang, 'pdf_system_user'),
              (m['details'] ?? {}).toString(),
            ]);
          }
        });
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
