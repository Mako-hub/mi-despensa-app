import 'package:mi_despensa_app/models/data_models.dart';

abstract class ReportingService {
  Future<Map<String, dynamic>> generateInventoryValuationReport(
      String restaurantId, DateTime startDate, DateTime endDate);
  Future<List<InventoryItem>> generateLowStockReport(String restaurantId);
  Future<Map<String, dynamic>> generateInventoryMovementReport(
      String restaurantId, DateTime startDate, DateTime endDate);
  Future<List<InventoryItem>> generateExpiryReport(
      String restaurantId, int daysThreshold);
}
