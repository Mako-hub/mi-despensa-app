import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/reporting_service.dart';

class ReportingProvider with ChangeNotifier {
  final ReportingService _reportingService;

  Map<String, dynamic>? _inventoryValuationReport;
  List<InventoryItem>? _lowStockReport;
  Map<String, dynamic>? _inventoryMovementReport;
  List<InventoryItem>? _expiryReport;

  int _movementRequest = 0;
  bool _isGeneratingReport = false;
  String? _currentError;

  Map<String, dynamic>? get inventoryValuationReport =>
      _inventoryValuationReport;
  List<InventoryItem>? get lowStockReport => _lowStockReport;
  Map<String, dynamic>? get inventoryMovementReport => _inventoryMovementReport;
  List<InventoryItem>? get expiryReport => _expiryReport;
  bool get isGeneratingReport => _isGeneratingReport;
  String? get currentError => _currentError;

  ReportingProvider(this._reportingService);

  Future<void> generateInventoryValuationReport(
      String restaurantId, DateTime startDate, DateTime endDate) async {
    _setGeneratingReport(true);
    _currentError = null;

    try {
      _inventoryValuationReport = await _reportingService
          .generateInventoryValuationReport(restaurantId, startDate, endDate);
    } catch (e) {
      _currentError = AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_create_report', {'error': '$e'});
    } finally {
      _setGeneratingReport(false);
    }
  }

  Future<void> generateLowStockReport(String restaurantId) async {
    _setGeneratingReport(true);
    _currentError = null;

    try {
      _lowStockReport =
          await _reportingService.generateLowStockReport(restaurantId);
    } catch (e) {
      _currentError = AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_create_report', {'error': '$e'});
    } finally {
      _setGeneratingReport(false);
    }
  }

  Future<void> generateInventoryMovementReport(
      String restaurantId, DateTime startDate, DateTime endDate) async {
    final request = ++_movementRequest;
    _setGeneratingReport(true);
    _currentError = null;

    Map<String, dynamic>? report;
    String? error;
    try {
      report = await _reportingService.generateInventoryMovementReport(
          restaurantId, startDate, endDate);
    } catch (e) {
      error = AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_create_report', {'error': '$e'});
    }
    // Ya se pidió otro período o local: esta respuesta no debe pisarlo.
    if (request != _movementRequest) return;
    _inventoryMovementReport = report ?? _inventoryMovementReport;
    _currentError = error;
    _setGeneratingReport(false);
  }

  Future<void> generateExpiryReport(
      String restaurantId, int daysThreshold) async {
    _setGeneratingReport(true);
    _currentError = null;

    try {
      _expiryReport = await _reportingService.generateExpiryReport(
          restaurantId, daysThreshold);
    } catch (e) {
      _currentError = AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_create_report', {'error': '$e'});
    } finally {
      _setGeneratingReport(false);
    }
  }

  void clearReports() {
    // Un reporte que llegue tarde ya no corresponde.
    _movementRequest++;
    _isGeneratingReport = false;
    _inventoryValuationReport = null;
    _lowStockReport = null;
    _inventoryMovementReport = null;
    _expiryReport = null;
    _currentError = null;
    notifyListeners();
  }

  void _setGeneratingReport(bool generating) {
    _isGeneratingReport = generating;
    notifyListeners();
  }
}
