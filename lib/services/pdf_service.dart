import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:intl/intl.dart';

class QrLabelSpec {
  final String code;
  final String title;
  final String? subtitle;

  const QrLabelSpec({
    required this.code,
    required this.title,
    this.subtitle,
  });
}

class PdfService {
  static Future<File> generateInventoryPdf(
    List<InventoryItem> items,
    String title,
    String restaurantName,
  ) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(title, restaurantName),
          pw.SizedBox(height: 20),
          _buildInventoryTable(items),
          pw.SizedBox(height: 20),
          _buildSummary(items),
        ],
      ),
    );

    return _savePdf(pdf, title);
  }

  static Future<File> generateInventoryValuationPdf(
    Map<String, dynamic> reportData,
    String title,
    String restaurantName,
  ) async {
    final pdf = pw.Document();
    final List<InventoryItem> items =
        List<InventoryItem>.from(reportData['items'] ?? []);
    final double totalValue = (reportData['totalValue'] as num?)?.toDouble() ?? 0;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(title, restaurantName),
          pw.SizedBox(height: 20),
          _buildValuationTable(items),
          pw.SizedBox(height: 20),
          _buildValuationSummary(totalValue, items.length),
        ],
      ),
    );

    return _savePdf(pdf, title);
  }

  static Future<File> generateLowStockPdf(
    List<InventoryItem> items,
    String title,
    String restaurantName,
  ) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(title, restaurantName),
          pw.SizedBox(height: 20),
          _buildLowStockTable(items),
          pw.SizedBox(height: 20),
          _buildLowStockSummary(items),
        ],
      ),
    );

    return _savePdf(pdf, title);
  }

  static Future<File> generateExpiryPdf(
    List<InventoryItem> items,
    String title,
    String restaurantName,
  ) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(title, restaurantName),
          pw.SizedBox(height: 20),
          _buildExpiryTable(items),
          pw.SizedBox(height: 20),
          _buildExpirySummary(items),
        ],
      ),
    );

    return _savePdf(pdf, title);
  }

  static Future<File> generateMovementPdf(
    Map<String, dynamic> reportData,
    String title,
    String restaurantName,
  ) async {
    final pdf = pw.Document();
    final movementData = Map<String, List<Map<String, dynamic>>>.from(
      reportData['movementData'] ?? {},
    );
    final totalEvents = (reportData['totalEvents'] as int?) ?? 0;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(title, restaurantName),
          pw.SizedBox(height: 20),
          _buildMovementTable(movementData),
          pw.SizedBox(height: 20),
          pw.Text(
            'Total de movimientos registrados: $totalEvents',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );

    return _savePdf(pdf, title);
  }

  static Future<File> generatePurchaseOrderPdf(
    List<InventoryItem> items,
    String title,
    String restaurantName,
  ) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(title, restaurantName),
          pw.SizedBox(height: 20),
          _buildPurchaseOrderTable(items),
          pw.SizedBox(height: 20),
          _buildPurchaseOrderSummary(items),
        ],
      ),
    );

    return _savePdf(pdf, title);
  }

  static Future<File> generateQrLabelsPdf(
    List<QrLabelSpec> labels,
    String title,
    String restaurantName,
  ) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (pw.Context context) => [
          _buildHeader(title, restaurantName),
          pw.SizedBox(height: 16),
          pw.Wrap(
            spacing: 12,
            runSpacing: 12,
            children: labels.map((label) {
              return pw.Container(
                width: 170,
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey500, width: 1),
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: label.code,
                      width: 96,
                      height: 96,
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      label.title,
                      textAlign: pw.TextAlign.center,
                      maxLines: 2,
                      style: pw.TextStyle(
                        fontSize: 10.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    if (label.subtitle != null && label.subtitle!.isNotEmpty) ...[
                      pw.SizedBox(height: 2),
                      pw.Text(
                        label.subtitle!,
                        textAlign: pw.TextAlign.center,
                        maxLines: 2,
                        style: const pw.TextStyle(
                          fontSize: 8.5,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );

    return _savePdf(pdf, title);
  }

  static Future<File> generateTemperatureHaccpPdf(
    List<TemperatureLog> logs,
    String title,
    String restaurantName,
  ) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(title, restaurantName),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            context: null,
            border: pw.TableBorder.all(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            headers: ['Fecha y Hora', 'Equipo / Cámara', 'Temp.', 'Estado', 'Registró'],
            data: logs.map((log) {
              return [
                DateFormat('dd/MM/yyyy HH:mm').format(log.timestamp.toDate()),
                log.locationName,
                '${log.temperatureCelsius.toStringAsFixed(1)} °C',
                log.isInRange ? 'OK' : 'FUERA DE RANGO',
                log.recordedBy,
              ];
            }).toList(),
          ),
        ],
      ),
    );

    return _savePdf(pdf, title);
  }

  static Future<File> _savePdf(pw.Document pdf, String title) async {
    final String dir = (await getApplicationDocumentsDirectory()).path;
    final String path = '$dir/${_getFileName(title)}.pdf';
    final File file = File(path);
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  static pw.Widget _buildHeader(String title, String restaurantName) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          title,
          style: pw.TextStyle(
            fontSize: 22,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text(
          'Restaurante: $restaurantName',
          style: const pw.TextStyle(fontSize: 15),
        ),
        pw.Text(
          'Fecha: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}',
          style: const pw.TextStyle(fontSize: 13),
        ),
        pw.Divider(thickness: 2),
      ],
    );
  }

  static pw.Widget _buildInventoryTable(List<InventoryItem> items) {
    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: [
        'Producto',
        'Cantidad',
        'Unidad',
        'Stock Mín',
        'Última Actualización'
      ],
      data: items
          .map((item) => [
                item.productName,
                item.quantity.toStringAsFixed(2),
                item.inventoryUnit,
                item.minimumStockLevel.toStringAsFixed(2),
                DateFormat('yyyy-MM-dd').format(item.lastUpdated.toDate()),
              ])
          .toList(),
    );
  }

  static pw.Widget _buildValuationTable(List<InventoryItem> items) {
    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: [
        'Producto',
        'Cantidad',
        'Unidad',
        'Costo Unitario',
        'Valor Total'
      ],
      data: items.map((item) {
        final unitCost = item.averageCostPrice ?? item.lastPurchasePrice ?? 0;
        final totalValue = unitCost * item.quantity;

        return [
          item.productName,
          item.quantity.toStringAsFixed(2),
          item.inventoryUnit,
          '\$${unitCost.toStringAsFixed(2)}',
          '\$${totalValue.toStringAsFixed(2)}',
        ];
      }).toList(),
    );
  }

  static pw.Widget _buildLowStockTable(List<InventoryItem> items) {
    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: [
        'Producto',
        'Cantidad Actual',
        'Stock Mínimo',
        'Déficit',
        'Unidad'
      ],
      data: items.map((item) {
        final deficit = item.minimumStockLevel - item.quantity;

        return [
          item.productName,
          item.quantity.toStringAsFixed(2),
          item.minimumStockLevel.toStringAsFixed(2),
          deficit > 0 ? deficit.toStringAsFixed(2) : '0.00',
          item.inventoryUnit,
        ];
      }).toList(),
    );
  }

  static pw.Widget _buildExpiryTable(List<InventoryItem> items) {
    final now = DateTime.now();
    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: ['Producto', 'Cantidad', 'Vencimiento', 'Estado'],
      data: items.map((item) {
        final exp = item.expiryDate?.toDate();
        final expStr =
            exp != null ? DateFormat('dd/MM/yyyy').format(exp) : 'Sin fecha';
        String status = 'Sin fecha';
        if (exp != null) {
          final days = exp.difference(DateTime(now.year, now.month, now.day)).inDays;
          if (days < 0) {
            status = 'Vencido hace ${days.abs()} d';
          } else if (days == 0) {
            status = 'Vence hoy';
          } else {
            status = 'En $days d';
          }
        }
        return [
          item.productName,
          '${item.quantity.toStringAsFixed(1)} ${item.inventoryUnit}',
          expStr,
          status,
        ];
      }).toList(),
    );
  }

  static pw.Widget _buildExpirySummary(List<InventoryItem> items) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final expiredCount = items
        .where((i) => i.expiryDate != null && i.expiryDate!.toDate().isBefore(today))
        .length;
    final soonCount = items.length - expiredCount;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Resumen de Vencimientos',
          style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        pw.Text('Total en alerta: ${items.length}'),
        pw.Text('Productos vencidos: $expiredCount'),
        pw.Text('Próximos a vencer: $soonCount'),
      ],
    );
  }

  static pw.Widget _buildMovementTable(
      Map<String, List<Map<String, dynamic>>> movementData) {
    final rows = <List<String>>[];
    movementData.forEach((productName, events) {
      for (final m in events) {
        final type = (m['eventType'] ?? '').toString();
        final details = Map<String, dynamic>.from(m['details'] ?? {});
        final ts = m['timestamp'];
        final dateStr = ts != null
            ? DateFormat('dd/MM/yyyy HH:mm').format((ts as dynamic).toDate())
            : '-';
        rows.add([
          dateStr,
          productName,
          _describeMovement(type, details),
          (m['user'] ?? 'Sistema').toString(),
        ]);
      }
    });

    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: ['Fecha', 'Producto', 'Detalle', 'Usuario'],
      data: rows,
    );
  }

  static String _describeMovement(String type, Map<String, dynamic> details) {
    switch (type) {
      case 'ITEM_CREATED':
        return 'Creado (stock inicial: ${details['initialQuantity'] ?? 0})';
      case 'ITEM_EDITED':
        return 'Datos editados';
      case 'ITEM_DELETED':
        return 'Producto eliminado';
      case 'STOCK_CHANGE':
        final diff = (details['diff'] as num?) ?? 0;
        final sign = diff > 0 ? '+' : '';
        return 'Stock $sign$diff (final: ${details['final'] ?? '-'})';
      case 'STOCK_TAKE':
        final diff = (details['diff'] as num?) ?? 0;
        final sign = diff > 0 ? '+' : '';
        return 'Conteo físico $sign$diff (real: ${details['final'] ?? '-'})';
      case 'WASTE_OR_BREAKAGE':
        return 'Merma/Rotura -${details['quantity'] ?? 0} (${details['reason'] ?? 'Sin motivo'})';
      case 'EQUIPMENT_TRANSFER':
        return 'Traslado a ${details['toLocation'] ?? details['toStation'] ?? 'otro sector'}';
      case 'MAINTENANCE_REPORTED':
        return 'Estado: ${details['status'] ?? 'mantenimiento'} ${details['notes'] ?? ''}';
      default:
        return type;
    }
  }

  static pw.Widget _buildSummary(List<InventoryItem> items) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Resumen del Inventario',
          style: pw.TextStyle(
            fontSize: 16,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text('Total de productos: ${items.length}'),
        pw.Text(
            'Productos con stock bajo: ${items.where((item) => item.quantity < item.minimumStockLevel).length}'),
        pw.Text(
            'Productos en lista de compras: ${items.where((item) => item.onShoppingList).length}'),
      ],
    );
  }

  static pw.Widget _buildPurchaseOrderTable(List<InventoryItem> items) {
    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: [
        'Producto',
        'Cantidad a Comprar',
        'Unidad',
        'Notas',
      ],
      data: items.map((item) {
        return [
          item.productName,
          (item.quantityToBuy ?? 0).toStringAsFixed(2),
          item.inventoryUnit,
          '',
        ];
      }).toList(),
    );
  }

  static pw.Widget _buildPurchaseOrderSummary(List<InventoryItem> items) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Resumen de Orden de Compra',
          style: pw.TextStyle(
            fontSize: 16,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text('Total de artículos: ${items.length}'),
        pw.Text(
            'Total de unidades a comprar: ${items.fold<double>(0, (sum, item) => sum + (item.quantityToBuy ?? 0)).toStringAsFixed(2)}'),
      ],
    );
  }

  static pw.Widget _buildValuationSummary(double totalValue, int itemCount) {
    final average = itemCount > 0 ? totalValue / itemCount : 0.0;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Resumen de Valoración',
          style: pw.TextStyle(
            fontSize: 16,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text(
            'Valor total del inventario: \$${totalValue.toStringAsFixed(2)}'),
        pw.Text('Número de productos valorados: $itemCount'),
        pw.Text(
            'Valor promedio por producto: \$${average.toStringAsFixed(2)}'),
      ],
    );
  }

  static pw.Widget _buildLowStockSummary(List<InventoryItem> items) {
    final lowStockItems =
        items.where((item) => item.quantity < item.minimumStockLevel).toList();
    final totalDeficit = lowStockItems.fold<double>(
        0, (sum, item) => sum + (item.minimumStockLevel - item.quantity));

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Resumen de Stock Bajo',
          style: pw.TextStyle(
            fontSize: 16,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text('Productos con stock bajo: ${lowStockItems.length}'),
        pw.Text('Déficit total: ${totalDeficit.toStringAsFixed(2)} unidades'),
        pw.Text(
            'Productos que necesitan atención inmediata: ${lowStockItems.where((item) => item.quantity <= item.minimumStockLevel * 0.5).length}'),
      ],
    );
  }

  static String _getFileName(String title) {
    final now = DateTime.now();
    final formattedDate = DateFormat('yyyyMMdd_HHmmss').format(now);
    final cleanTitle = title.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    return '${cleanTitle}_$formattedDate';
  }
}
