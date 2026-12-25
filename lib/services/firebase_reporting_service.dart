import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/reporting_service.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';

class FirebaseReportingService implements ReportingService {
  final FirestoreService _firestoreService;

  FirebaseReportingService(this._firestoreService);

  @override
  Future<Map<String, dynamic>> generateInventoryValuationReport(
      String restaurantId, DateTime startDate, DateTime endDate) async {
    try {
      final List<InventoryItem> items =
          await _firestoreService.getInventoryItemsByRestaurant(restaurantId);

      double totalValue = 0;
      final List<InventoryItem> valuedItems = [];
      int unvaluedCount = 0;

      for (final item in items) {
        final double? unitValue =
            item.averageCostPrice ?? item.lastPurchasePrice;
        if (unitValue != null) {
          final double itemValue = unitValue * item.quantity;
          totalValue += itemValue;
          valuedItems.add(item);
        } else {
          unvaluedCount++;
        }
      }

      valuedItems.sort((a, b) {
        final valA =
            (a.averageCostPrice ?? a.lastPurchasePrice ?? 0) * a.quantity;
        final valB =
            (b.averageCostPrice ?? b.lastPurchasePrice ?? 0) * b.quantity;
        return valB.compareTo(valA);
      });

      return {
        'totalValue': totalValue,
        'itemCount': valuedItems.length,
        'unvaluedCount': unvaluedCount,
        'totalItems': items.length,
        'items': valuedItems,
        'generatedAt': DateTime.now(),
        'dateRange': {'start': startDate, 'end': endDate},
      };
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_generar_informe_de_valoracion', {'error': '$e'}));
    }
  }

  @override
  Future<List<InventoryItem>> generateLowStockReport(
      String restaurantId) async {
    try {
      final List<InventoryItem> items = await _firestoreService
          .getInventoryItemsByRestaurant(restaurantId, withCosts: false);
      final lowStock =
          items.where((item) => item.quantity < item.minimumStockLevel).toList()
            ..sort((a, b) {
              final deficitA = a.minimumStockLevel - a.quantity;
              final deficitB = b.minimumStockLevel - b.quantity;
              return deficitB.compareTo(deficitA);
            });
      return lowStock;
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_generar_informe_de_stock_bajo', {'error': '$e'}));
    }
  }

  @override
  Future<Map<String, dynamic>> generateInventoryMovementReport(
      String restaurantId, DateTime startDate, DateTime endDate) async {
    try {
      final List<ActivityLogEntry> logs =
          await _firestoreService.getActivityLogs(
        restaurantId: restaurantId,
        startDate: startDate,
        endDate: endDate,
      );

      final inventoryLogs = logs
          .where((log) =>
              log.eventType == 'INVENTORY_UPDATED' ||
              log.eventType == 'INVENTORY_ITEM_CREATED' ||
              log.eventType == 'ITEM_CREATED' ||
              log.eventType == 'ITEM_EDITED' ||
              log.eventType == 'ITEM_DELETED' ||
              log.eventType == 'STOCK_CHANGE' ||
              log.eventType == 'STOCK_TAKE' ||
              log.eventType == 'WASTE_OR_BREAKAGE' ||
              log.eventType == 'AREA_WITHDRAWAL' ||
              log.eventType == 'EQUIPMENT_TRANSFER' ||
              log.eventType == 'MAINTENANCE_REPORTED' ||
              log.eventType == 'CLEANING_DONE' ||
              log.eventType == 'TRANSFER_SENT' ||
              log.eventType == 'TRANSFER_RECEIVED' ||
              log.eventType == 'TRANSFER_CANCELLED')
          .toList();

      final Map<String, List<Map<String, dynamic>>> movementData = {};

      for (final log in inventoryLogs) {
        final String productName = log.details['productName'] ??
            AppStrings.translate(
                AppStrings.currentLocaleCode, 'unknown_product_fallback');
        if (!movementData.containsKey(productName)) {
          movementData[productName] = [];
        }

        movementData[productName]!.add({
          'timestamp': log.timestamp,
          'eventType': log.eventType,
          'details': log.details,
          'user': log.userEmail ??
              AppStrings.translate(
                  AppStrings.currentLocaleCode, 'pdf_system_user'),
        });
      }

      return {
        'movementData': movementData,
        'totalEvents': inventoryLogs.length,
        'dateRange': {'start': startDate, 'end': endDate},
        'generatedAt': DateTime.now(),
      };
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_generar_informe_de_movimientos', {'error': '$e'}));
    }
  }

  @override
  Future<List<InventoryItem>> generateExpiryReport(
      String restaurantId, int daysThreshold) async {
    try {
      final List<InventoryItem> items = await _firestoreService
          .getInventoryItemsByRestaurant(restaurantId, withCosts: false);
      final DateTime thresholdDate =
          DateTime.now().add(Duration(days: daysThreshold));

      final expiring = items.where((item) {
        if (item.expiryDate == null) return false;
        final DateTime expiryDate = item.expiryDate!.toDate();
        return expiryDate.isBefore(thresholdDate) ||
            expiryDate.isAtSameMomentAs(thresholdDate);
      }).toList()
        ..sort((a, b) => a.expiryDate!.compareTo(b.expiryDate!));

      return expiring;
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_generar_informe_de_vencimientos', {'error': '$e'}));
    }
  }
}
