import 'dart:io';
import 'package:share_plus/share_plus.dart';
import 'package:printing/printing.dart';
import 'package:csv/csv.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';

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

  Future<File> _buildPdfFile({
    required ReportType reportType,
    required String title,
    required String restaurantName,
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
        );
      case ReportType.lowStock:
        if (inventoryItems == null) {
          throw ArgumentError(
              'inventoryItems is required for lowStock report');
        }
        return PdfService.generateLowStockPdf(
          inventoryItems,
          title,
          restaurantName,
        );
      case ReportType.expiry:
        if (inventoryItems == null) {
          throw ArgumentError('inventoryItems is required for expiry report');
        }
        return PdfService.generateExpiryPdf(
          inventoryItems,
          title,
          restaurantName,
        );
      case ReportType.movements:
        if (movementData == null) {
          throw ArgumentError('movementData is required for movements report');
        }
        return PdfService.generateMovementPdf(
          movementData,
          title,
          restaurantName,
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
      final pdfFile = await _buildPdfFile(
        reportType: reportType,
        title: title,
        restaurantName: restaurantName,
        inventoryItems: inventoryItems,
        valuationData: valuationData,
        movementData: movementData,
      );

      await SharePlus.instance.share(
        ShareParams(files: [XFile(pdfFile.path)], text: title),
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
      final csvFile = await _generateCsv(
        reportType: reportType,
        title: title,
        inventoryItems: inventoryItems,
        valuationData: valuationData,
        movementData: movementData,
      );
      await SharePlus.instance.share(
        ShareParams(files: [XFile(csvFile.path)], text: title),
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
      final pdfFile = await _buildPdfFile(
        reportType: reportType,
        title: title,
        restaurantName: restaurantName,
        inventoryItems: inventoryItems,
        valuationData: valuationData,
        movementData: movementData,
      );

      final bytes = await pdfFile.readAsBytes();
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => bytes,
        name: title,
      );
    } catch (e) {
      throw Exception('Error printing document: $e');
    }
  }

  Future<File> _generateCsv({
    required ReportType reportType,
    required String title,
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
          'Producto',
          'Cantidad',
          'Unidad',
          'Costo Unitario',
          'Valor Total'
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
          'Producto',
          'Cantidad Actual',
          'Stock Mínimo',
          'Déficit',
          'Unidad',
          'Necesita Compra'
        ]);
        for (final item in inventoryItems) {
          final deficit = item.minimumStockLevel - item.quantity;
          rows.add([
            item.productName,
            item.quantity,
            item.minimumStockLevel,
            deficit > 0 ? deficit : 0,
            item.inventoryUnit,
            deficit > 0 ? 'Sí' : 'No',
          ]);
        }
        break;

      case ReportType.expiry:
        if (inventoryItems == null) {
          throw ArgumentError('Inventory items missing');
        }
        rows.add([
          'Producto',
          'Cantidad',
          'Unidad',
          'Fecha de Vencimiento',
          'Días Restantes'
        ]);
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        for (final item in inventoryItems) {
          final exp = item.expiryDate?.toDate();
          rows.add([
            item.productName,
            item.quantity,
            item.inventoryUnit,
            exp != null ? DateFormat('yyyy-MM-dd').format(exp) : 'N/A',
            exp != null ? exp.difference(today).inDays : 'N/A',
          ]);
        }
        break;

      case ReportType.movements:
        if (movementData == null) {
          throw ArgumentError('Movement data missing');
        }
        rows.add(['Fecha', 'Producto', 'Evento', 'Usuario', 'Detalle']);
        final grouped = Map<String, List<Map<String, dynamic>>>.from(
            movementData['movementData'] ?? {});
        grouped.forEach((productName, events) {
          for (final m in events) {
            final ts = m['timestamp'];
            final dateStr = ts != null
                ? DateFormat('yyyy-MM-dd HH:mm')
                    .format((ts as dynamic).toDate())
                : '';
            rows.add([
              dateStr,
              productName,
              m['eventType'] ?? '',
              m['user'] ?? 'Sistema',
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
          'Producto',
          'Cantidad',
          'Unidad',
          'Stock Mínimo',
          'Stock Máximo',
          'Última Actualización'
        ]);
        for (final item in inventoryItems) {
          rows.add([
            item.productName,
            item.quantity,
            item.inventoryUnit,
            item.minimumStockLevel,
            item.maximumStockLevel ?? 'N/A',
            DateFormat('yyyy-MM-dd').format(item.lastUpdated.toDate()),
          ]);
        }
        break;
    }

    final String csv = const ListToCsvConverter().convert(rows);
    final String dir = (await getApplicationDocumentsDirectory()).path;
    final String path = '$dir/${_getFileName(title)}.csv';
    final File file = File(path);
    await file.writeAsString(csv);

    return file;
  }

  String _getFileName(String title) {
    final now = DateTime.now();
    final formattedDate = DateFormat('yyyyMMdd_HHmmss').format(now);
    final cleanTitle = title.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    return '${cleanTitle}_$formattedDate';
  }
}
