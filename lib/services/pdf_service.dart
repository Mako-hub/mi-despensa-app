import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';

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
  static String _t(
    String lang,
    String key, [
    Map<String, Object?>? params,
  ]) =>
      AppStrings.translate(lang, key, params);

  static String _lang(String? lang) => lang != null
      ? AppStrings.normalizeCode(lang)
      : AppStrings.currentLocaleCode;

  static Future<Uint8List> generateInventoryPdf(
    List<InventoryItem> items,
    String title,
    String restaurantName, {
    String? lang,
  }) async {
    final l = _lang(lang);
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(l, title, restaurantName),
          pw.SizedBox(height: 20),
          _buildInventoryTable(l, items),
          pw.SizedBox(height: 20),
          _buildSummary(l, items),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateInventoryValuationPdf(
    Map<String, dynamic> reportData,
    String title,
    String restaurantName, {
    String? lang,
  }) async {
    final l = _lang(lang);
    final pdf = pw.Document();
    final List<InventoryItem> items =
        List<InventoryItem>.from(reportData['items'] ?? []);
    final double totalValue =
        (reportData['totalValue'] as num?)?.toDouble() ?? 0;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(l, title, restaurantName),
          pw.SizedBox(height: 20),
          _buildValuationTable(l, items),
          pw.SizedBox(height: 20),
          _buildValuationSummary(l, totalValue, items.length),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateLowStockPdf(
    List<InventoryItem> items,
    String title,
    String restaurantName, {
    String? lang,
  }) async {
    final l = _lang(lang);
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(l, title, restaurantName),
          pw.SizedBox(height: 20),
          _buildLowStockTable(l, items),
          pw.SizedBox(height: 20),
          _buildLowStockSummary(l, items),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateExpiryPdf(
    List<InventoryItem> items,
    String title,
    String restaurantName, {
    String? lang,
  }) async {
    final l = _lang(lang);
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(l, title, restaurantName),
          pw.SizedBox(height: 20),
          _buildExpiryTable(l, items),
          pw.SizedBox(height: 20),
          _buildExpirySummary(l, items),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateMovementPdf(
    Map<String, dynamic> reportData,
    String title,
    String restaurantName, {
    String? lang,
  }) async {
    final l = _lang(lang);
    final pdf = pw.Document();
    final movementData = Map<String, List<Map<String, dynamic>>>.from(
      reportData['movementData'] ?? {},
    );
    final totalEvents = (reportData['totalEvents'] as int?) ?? 0;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(l, title, restaurantName),
          pw.SizedBox(height: 20),
          _buildMovementTable(l, movementData),
          pw.SizedBox(height: 20),
          pw.Text(
            _t(l, 'pdf_movements_total', {'count': totalEvents}),
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generatePurchaseOrderPdf(
    List<InventoryItem> items,
    String title,
    String restaurantName, {
    String? lang,
  }) async {
    final l = _lang(lang);
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(l, title, restaurantName),
          pw.SizedBox(height: 20),
          _buildPurchaseOrderTable(l, items),
          pw.SizedBox(height: 20),
          _buildPurchaseOrderSummary(l, items),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateQrLabelsPdf(
    List<QrLabelSpec> labels,
    String title,
    String restaurantName, {
    String? lang,
  }) async {
    final l = _lang(lang);
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (pw.Context context) => [
          _buildHeader(l, title, restaurantName),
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
                    if (label.subtitle != null &&
                        label.subtitle!.isNotEmpty) ...[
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

    return pdf.save();
  }

  static Future<Uint8List> generateTemperatureHaccpPdf(
    List<TemperatureLog> logs,
    String title,
    String restaurantName, {
    String? lang,
  }) async {
    final l = _lang(lang);
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          _buildHeader(l, title, restaurantName),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            context: null,
            border: pw.TableBorder.all(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            headers: [
              _t(l, 'pdf_col_date_time'),
              _t(l, 'pdf_col_equipment_zone'),
              _t(l, 'pdf_col_temp'),
              _t(l, 'pdf_col_status'),
              _t(l, 'pdf_col_recorded_by'),
            ],
            data: logs.map((log) {
              return [
                DateFormat.yMd(l).add_Hm().format(log.timestamp.toDate()),
                log.locationName,
                '${log.temperatureCelsius.toStringAsFixed(1)} °C',
                log.isInRange ? _t(l, 'pdf_haccp_ok') : _t(l, 'pdf_haccp_out'),
                log.recordedBy,
              ];
            }).toList(),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildHeader(
      String lang, String title, String restaurantName) {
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
          _t(lang, 'pdf_restaurant_line', {'name': restaurantName}),
          style: const pw.TextStyle(fontSize: 15),
        ),
        pw.Text(
          _t(lang, 'pdf_date_line',
              {'date': DateFormat.yMd(lang).add_Hm().format(DateTime.now())}),
          style: const pw.TextStyle(fontSize: 13),
        ),
        pw.Divider(thickness: 2),
      ],
    );
  }

  static pw.Widget _buildInventoryTable(
      String lang, List<InventoryItem> items) {
    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: [
        _t(lang, 'pdf_col_product'),
        _t(lang, 'pdf_col_qty'),
        _t(lang, 'pdf_col_unit'),
        _t(lang, 'pdf_col_min_stock'),
        _t(lang, 'pdf_col_last_update'),
      ],
      data: items
          .map((item) => [
                item.productName,
                item.quantity.toStringAsFixed(2),
                item.inventoryUnit,
                item.minimumStockLevel.toStringAsFixed(2),
                DateFormat.yMd(lang).format(item.lastUpdated.toDate()),
              ])
          .toList(),
    );
  }

  static pw.Widget _buildValuationTable(
      String lang, List<InventoryItem> items) {
    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: [
        _t(lang, 'pdf_col_product'),
        _t(lang, 'pdf_col_qty'),
        _t(lang, 'pdf_col_unit'),
        _t(lang, 'pdf_col_unit_cost'),
        _t(lang, 'pdf_col_total_value'),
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

  static pw.Widget _buildLowStockTable(String lang, List<InventoryItem> items) {
    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: [
        _t(lang, 'pdf_col_product'),
        _t(lang, 'pdf_col_current_qty'),
        _t(lang, 'pdf_col_min_stock'),
        _t(lang, 'pdf_col_deficit'),
        _t(lang, 'pdf_col_unit'),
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

  static pw.Widget _buildExpiryTable(String lang, List<InventoryItem> items) {
    final now = DateTime.now();
    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: [
        _t(lang, 'pdf_col_product'),
        _t(lang, 'pdf_col_qty'),
        _t(lang, 'pdf_col_expiry_date'),
        _t(lang, 'pdf_col_status'),
      ],
      data: items.map((item) {
        final exp = item.expiryDate?.toDate();
        final expStr = exp != null
            ? DateFormat.yMd(lang).format(exp)
            : _t(lang, 'pdf_no_date');
        String status = _t(lang, 'pdf_no_date');
        if (exp != null) {
          final days =
              exp.difference(DateTime(now.year, now.month, now.day)).inDays;
          if (days < 0) {
            status = _t(lang, 'expired_days_ago', {'days': days.abs()});
          } else if (days == 0) {
            status = _t(lang, 'status_expires_today');
          } else {
            status = _t(lang, 'expires_in_days', {'days': days});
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

  static pw.Widget _buildExpirySummary(String lang, List<InventoryItem> items) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final expiredCount = items
        .where((i) =>
            i.expiryDate != null && i.expiryDate!.toDate().isBefore(today))
        .length;
    final soonCount = items.length - expiredCount;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _t(lang, 'pdf_expiry_summary'),
          style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        pw.Text(_t(lang, 'pdf_alert_total', {'count': items.length})),
        pw.Text(_t(lang, 'pdf_expired_count', {'count': expiredCount})),
        pw.Text(_t(lang, 'pdf_expiring_soon_count', {'count': soonCount})),
      ],
    );
  }

  static pw.Widget _buildMovementTable(
    String lang,
    Map<String, List<Map<String, dynamic>>> movementData,
  ) {
    final rows = <List<String>>[];
    movementData.forEach((productName, events) {
      for (final m in events) {
        final type = (m['eventType'] ?? '').toString();
        final details = Map<String, dynamic>.from(m['details'] ?? {});
        final ts = m['timestamp'];
        final dateStr = ts != null
            ? DateFormat.yMd(lang).add_Hm().format((ts as dynamic).toDate())
            : '-';
        rows.add([
          dateStr,
          productName,
          _describeMovement(lang, type, details),
          (m['user'] ?? _t(lang, 'pdf_system_user')).toString(),
        ]);
      }
    });

    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: [
        _t(lang, 'pdf_col_date'),
        _t(lang, 'pdf_col_product'),
        _t(lang, 'pdf_col_detail'),
        _t(lang, 'pdf_col_user'),
      ],
      data: rows,
    );
  }

  static String _describeMovement(
      String lang, String type, Map<String, dynamic> details) {
    switch (type) {
      case 'ITEM_CREATED':
        return _t(lang, 'event_item_created',
            {'qty': details['initialQuantity'] ?? 0});
      case 'ITEM_EDITED':
        return _t(lang, 'event_item_edited');
      case 'ITEM_DELETED':
        return _t(lang, 'event_item_deleted');
      case 'STOCK_CHANGE':
        final diff = (details['diff'] as num?) ?? 0;
        final sign = diff > 0 ? '+' : '';
        return _t(lang, 'event_stock_change', {
          'diff': '$sign$diff',
          'finalQty': details['final'] ?? '-',
        });
      case 'STOCK_TAKE':
        final diff = (details['diff'] as num?) ?? 0;
        final sign = diff > 0 ? '+' : '';
        return _t(lang, 'event_stock_take', {
          'diff': '$sign$diff',
          'finalQty': details['final'] ?? '-',
        });
      case 'WASTE_OR_BREAKAGE':
        final rawReason = (details['reason'] ?? '').toString();
        final reason = rawReason.isEmpty
            ? _t(lang, 'no_reason')
            : HospitalityPresets.wasteReasonLabel(rawReason, lang);
        return _t(lang, 'event_waste', {
          'qty': details['quantity'] ?? 0,
          'reason': reason,
        });
      case 'EQUIPMENT_TRANSFER':
        return _t(lang, 'event_transfer', {
          'target': details['toLocation'] ??
              details['toStation'] ??
              _t(lang, 'other_sector'),
        });
      case 'MAINTENANCE_REPORTED':
        return _t(lang, 'event_maintenance', {
          'status': details['status'] ?? _t(lang, 'maintenance_default'),
          'notes': details['notes'] ?? '',
        });
      default:
        return type;
    }
  }

  static pw.Widget _buildSummary(String lang, List<InventoryItem> items) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _t(lang, 'pdf_summary_title'),
          style: pw.TextStyle(
            fontSize: 16,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text(_t(lang, 'pdf_total_products', {'count': items.length})),
        pw.Text(_t(lang, 'pdf_low_stock_products', {
          'count': items
              .where((item) => item.quantity < item.minimumStockLevel)
              .length
        })),
        pw.Text(_t(lang, 'pdf_on_shopping_list', {
          'count': items.where((item) => item.onShoppingList).length,
        })),
      ],
    );
  }

  static pw.Widget _buildPurchaseOrderTable(
      String lang, List<InventoryItem> items) {
    return pw.TableHelper.fromTextArray(
      context: null,
      border: pw.TableBorder.all(),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      headers: [
        _t(lang, 'pdf_col_product'),
        _t(lang, 'pdf_col_qty_to_buy'),
        _t(lang, 'pdf_col_unit'),
        _t(lang, 'notes'),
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

  static pw.Widget _buildPurchaseOrderSummary(
      String lang, List<InventoryItem> items) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _t(lang, 'pdf_po_summary'),
          style: pw.TextStyle(
            fontSize: 16,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text(_t(lang, 'pdf_po_total_items', {'count': items.length})),
        pw.Text(_t(lang, 'pdf_po_total_units', {
          'value': items
              .fold<double>(0, (sum, item) => sum + (item.quantityToBuy ?? 0))
              .toStringAsFixed(2),
        })),
      ],
    );
  }

  static pw.Widget _buildValuationSummary(
      String lang, double totalValue, int itemCount) {
    final average = itemCount > 0 ? totalValue / itemCount : 0.0;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _t(lang, 'pdf_valuation_summary'),
          style: pw.TextStyle(
            fontSize: 16,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text(_t(lang, 'pdf_total_inventory_value',
            {'value': totalValue.toStringAsFixed(2)})),
        pw.Text(_t(lang, 'pdf_valued_products_count', {'count': itemCount})),
        pw.Text(
            _t(lang, 'pdf_avg_value', {'value': average.toStringAsFixed(2)})),
      ],
    );
  }

  static pw.Widget _buildLowStockSummary(
      String lang, List<InventoryItem> items) {
    final lowStockItems =
        items.where((item) => item.quantity < item.minimumStockLevel).toList();
    final totalDeficit = lowStockItems.fold<double>(
        0, (sum, item) => sum + (item.minimumStockLevel - item.quantity));

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _t(lang, 'pdf_low_stock_summary'),
          style: pw.TextStyle(
            fontSize: 16,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text(_t(
            lang, 'pdf_low_stock_products', {'count': lowStockItems.length})),
        pw.Text(_t(lang, 'pdf_total_deficit',
            {'value': totalDeficit.toStringAsFixed(2)})),
        pw.Text(_t(lang, 'pdf_critical_attention', {
          'count': lowStockItems
              .where((item) => item.quantity <= item.minimumStockLevel * 0.5)
              .length,
        })),
      ],
    );
  }
}
