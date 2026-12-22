import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/default_locations.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

class InventoryManagementProvider with ChangeNotifier {
  final FirestoreService _firestoreService;

  List<InventoryItem> _inventoryItems = [];
  List<InventoryLocation> _locations = [];
  List<Supplier> _suppliers = [];
  List<TemperatureLog> _temperatureLogs = [];
  List<CleaningTask> _cleaningTasks = [];

  StreamSubscription<List<InventoryItem>>? _inventorySubscription;
  String? _watchingRestaurantId;

  bool _isLoading = false;
  String? _error;

  List<InventoryItem> get inventoryItems => _inventoryItems;
  List<InventoryLocation> get locations => _locations;
  List<Supplier> get suppliers => _suppliers;
  List<TemperatureLog> get temperatureLogs => _temperatureLogs;
  List<CleaningTask> get cleaningTasks => _cleaningTasks;
  bool get isLoading => _isLoading;
  String? get error => _error;

  InventoryManagementProvider(this._firestoreService);

  @override
  void dispose() {
    _inventorySubscription?.cancel();
    super.dispose();
  }

  /// Suscribe en tiempo real al inventario de [restaurantId] para que todos
  /// los puestos (cocina, barra, salón, depósito) vean cambios y alertas 86
  /// al instante y con soporte de caché offline de Firestore.
  void startWatchingInventory(String restaurantId) {
    if (_watchingRestaurantId == restaurantId &&
        _inventorySubscription != null) {
      return;
    }
    _inventorySubscription?.cancel();
    _watchingRestaurantId = restaurantId;
    _isLoading = true;
    notifyListeners();

    _inventorySubscription =
        _firestoreService.watchInventoryItems(restaurantId).listen(
      (items) {
        _inventoryItems = items;
        _error = null;
        _isLoading = false;
        notifyListeners();
      },
      onError: (e) {
        _error = 'Error sincronizando inventario: $e';
        _isLoading = false;
        notifyListeners();
      },
    );
  }

  void stopWatchingInventory() {
    _inventorySubscription?.cancel();
    _inventorySubscription = null;
    _watchingRestaurantId = null;
  }

  void clear() {
    stopWatchingInventory();
    _inventoryItems = [];
    _locations = [];
    _suppliers = [];
    _temperatureLogs = [];
    _cleaningTasks = [];
    _error = null;
    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadInventoryItems(String restaurantId) async {
    _setLoading(true);
    try {
      _inventoryItems =
          await _firestoreService.getInventoryItemsByRestaurant(restaurantId);
      _error = null;
    } catch (e) {
      _error = 'Failed to load inventory items: $e';
    } finally {
      _setLoading(false);
    }
  }

  Future<void> loadLocationsForRestaurant(String restaurantId) async {
    try {
      _locations = await _firestoreService.getLocations(restaurantId);
      _locations.sort((a, b) => a.name.compareTo(b.name));
      _error = null;
      notifyListeners();
    } catch (e) {
      _error = 'Failed to load locations: $e';
      notifyListeners();
    }
  }

  Future<void> loadSuppliers(String restaurantId) async {
    try {
      _suppliers = await _firestoreService.getSuppliers(restaurantId);
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to load suppliers: $e');
    }
  }

  Future<void> loadTemperatureLogs(String restaurantId) async {
    try {
      _temperatureLogs =
          await _firestoreService.getTemperatureLogs(restaurantId);
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to load temperature logs: $e');
    }
  }

  Future<void> loadCleaningTasks(String restaurantId) async {
    try {
      _cleaningTasks = await _firestoreService.getCleaningTasks(restaurantId);
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to load cleaning tasks: $e');
    }
  }

  Future<InventoryLocation> addLocation(
    String name,
    String restaurantId,
    String? description, {
    bool isColdStorage = false,
    double? minTempCelsius,
    double? maxTempCelsius,
  }) async {
    try {
      final newLocation = InventoryLocation(
        id: const Uuid().v4(),
        name: name,
        description: description,
        restaurantId: restaurantId,
        isColdStorage: isColdStorage,
        minTempCelsius: minTempCelsius,
        maxTempCelsius: maxTempCelsius,
      );
      await _firestoreService.createLocation(newLocation);
      _locations.add(newLocation);
      _locations.sort((a, b) => a.name.compareTo(b.name));
      notifyListeners();
      return newLocation;
    } catch (e) {
      throw Exception('Failed to add location: $e');
    }
  }

  Future<void> updateLocation(InventoryLocation location) async {
    await _firestoreService.updateLocation(location);
    final idx = _locations.indexWhere((l) => l.id == location.id);
    if (idx != -1) {
      _locations[idx] = location;
      _locations.sort((a, b) => a.name.compareTo(b.name));
      notifyListeners();
    }
  }

  Future<void> deleteLocation(String locationId, String restaurantId) async {
    try {
      await _firestoreService.deleteLocation(locationId, restaurantId);
      _locations.removeWhere((l) => l.id == locationId);
      notifyListeners();
    } catch (e) {
      throw Exception('Failed to delete location: $e');
    }
  }

  Future<int> seedDefaultLocations(String restaurantId) async {
    try {
      final existing = await _firestoreService.getLocations(restaurantId);
      final existingNames =
          existing.map((l) => l.name.trim().toLowerCase()).toSet();

      var added = 0;
      for (final spec in kDefaultLocationSpecs) {
        if (existingNames.contains(spec.name.toLowerCase())) continue;

        final location = InventoryLocation(
          id: const Uuid().v4(),
          name: spec.name,
          restaurantId: restaurantId,
          isColdStorage: spec.isColdStorage,
          minTempCelsius: spec.minTempCelsius,
          maxTempCelsius: spec.maxTempCelsius,
        );
        await _firestoreService.createLocation(location);
        added++;
      }

      _locations = await _firestoreService.getLocations(restaurantId);
      _locations.sort((a, b) => a.name.compareTo(b.name));
      notifyListeners();
      return added;
    } catch (e) {
      throw Exception('Failed to seed default locations: $e');
    }
  }

  // --- Proveedores ---

  Future<Supplier> saveSupplier(Supplier supplier) async {
    await _firestoreService.saveSupplier(supplier);
    final idx = _suppliers.indexWhere((s) => s.id == supplier.id);
    if (idx != -1) {
      _suppliers[idx] = supplier;
    } else {
      _suppliers.add(supplier);
    }
    _suppliers.sort((a, b) => a.name.compareTo(b.name));
    notifyListeners();
    return supplier;
  }

  Future<void> deleteSupplier(String supplierId, String restaurantId) async {
    await _firestoreService.deleteSupplier(supplierId, restaurantId);
    _suppliers.removeWhere((s) => s.id == supplierId);
    notifyListeners();
  }

  // --- HACCP Temperaturas ---

  Future<TemperatureLog> recordTemperature({
    required InventoryLocation location,
    required double temperatureCelsius,
    required String recordedBy,
    String? notes,
  }) async {
    final inRange = location.isTemperatureInRange(temperatureCelsius);
    final now = Timestamp.now();
    final log = TemperatureLog(
      id: const Uuid().v4(),
      locationId: location.id,
      locationName: location.name,
      temperatureCelsius: temperatureCelsius,
      isInRange: inRange,
      notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
      recordedBy: recordedBy,
      timestamp: now,
      restaurantId: location.restaurantId,
    );

    await _firestoreService.addTemperatureLog(log);
    final updatedLoc = location.copyWith(
      lastTempCelsius: temperatureCelsius,
      lastTempAt: now,
    );
    await _firestoreService.updateLocation(updatedLoc);

    _temperatureLogs.insert(0, log);
    final idx = _locations.indexWhere((l) => l.id == location.id);
    if (idx != -1) _locations[idx] = updatedLoc;
    notifyListeners();
    return log;
  }

  // --- Limpieza / Stewarding ---

  Future<int> seedDefaultCleaningTasks(
    String restaurantId, {
    String? lang,
  }) async {
    final existing = await _firestoreService.getCleaningTasks(restaurantId);
    final existingTitles =
        existing.map((t) => t.title.trim().toLowerCase()).toSet();

    var added = 0;
    for (final raw in HospitalityPresets.localizedCleaningTasks(lang)) {
      final title = raw['title']!;
      if (existingTitles.contains(title.toLowerCase())) continue;
      final task = CleaningTask(
        id: const Uuid().v4(),
        title: title,
        zone: raw['zone']!,
        frequency: raw['frequency']!,
        chemicalNotes: raw['chemicalNotes'],
        restaurantId: restaurantId,
      );
      await _firestoreService.saveCleaningTask(task);
      added++;
    }

    _cleaningTasks = await _firestoreService.getCleaningTasks(restaurantId);
    notifyListeners();
    return added;
  }

  Future<void> saveCleaningTask(CleaningTask task) async {
    await _firestoreService.saveCleaningTask(task);
    final idx = _cleaningTasks.indexWhere((t) => t.id == task.id);
    if (idx != -1) {
      _cleaningTasks[idx] = task;
    } else {
      _cleaningTasks.add(task);
    }
    notifyListeners();
  }

  Future<void> completeCleaningTask(
    CleaningTask task,
    String completedBy,
  ) async {
    final updated = task.copyWith(
      lastCompletedAt: Timestamp.now(),
      lastCompletedBy: completedBy,
    );
    await saveCleaningTask(updated);
  }

  Future<void> deleteCleaningTask(String taskId, String restaurantId) async {
    await _firestoreService.deleteCleaningTask(taskId, restaurantId);
    _cleaningTasks.removeWhere((t) => t.id == taskId);
    notifyListeners();
  }

  // --- Inventario CRUD y Operaciones avanzadas ---

  Future<void> addInventoryItem(
    InventoryItem item,
    String restaurantId, {
    String? userEmail,
    String? userId,
  }) async {
    try {
      await _firestoreService.createInventoryItem(item, restaurantId);
      final idx = _inventoryItems.indexWhere((i) => i.id == item.id);
      if (idx == -1) {
        _inventoryItems.add(item);
      } else {
        _inventoryItems[idx] = item;
      }

      await _safeLog(ActivityLogEntry(
        id: const Uuid().v4(),
        timestamp: Timestamp.now(),
        eventType: 'ITEM_CREATED',
        details: {
          'productId': item.productId,
          'productName': item.productName,
          'initialQuantity': item.quantity,
          'unit': item.inventoryUnit,
          'itemType': item.itemType.name,
        },
        userId: userId,
        userEmail: userEmail,
        restaurantId: restaurantId,
      ));

      notifyListeners();
    } catch (e) {
      throw Exception('Failed to add inventory item: $e');
    }
  }

  Future<void> updateInventoryItem(
    InventoryItem item,
    String restaurantId, {
    String? userEmail,
    String? userId,
    bool logActivity = true,
  }) async {
    try {
      await _firestoreService.updateInventoryItem(item, restaurantId);

      if (logActivity) {
        await _safeLog(ActivityLogEntry(
          id: const Uuid().v4(),
          timestamp: Timestamp.now(),
          eventType: 'ITEM_EDITED',
          details: {
            'productId': item.productId,
            'productName': item.productName,
            'changes': AppStrings.translate(
                AppStrings.currentLocaleCode, 'event_item_edited'),
          },
          userId: userId,
          userEmail: userEmail,
          restaurantId: restaurantId,
        ));
      }

      final index = _inventoryItems.indexWhere((i) => i.id == item.id);
      if (index != -1) {
        _inventoryItems[index] = item;
        notifyListeners();
      }
    } catch (e) {
      throw Exception('Failed to update inventory item: $e');
    }
  }

  Future<void> deleteInventoryItem(
    String itemId,
    String restaurantId, {
    String? userEmail,
    String? userId,
  }) async {
    try {
      final index = _inventoryItems.indexWhere((i) => i.id == itemId);
      final removedItem = index != -1 ? _inventoryItems[index] : null;

      await _firestoreService.deleteInventoryItem(itemId, restaurantId);

      if (index != -1) {
        _inventoryItems.removeAt(index);
      }

      await _safeLog(ActivityLogEntry(
        id: const Uuid().v4(),
        timestamp: Timestamp.now(),
        eventType: 'ITEM_DELETED',
        details: {
          'productId': removedItem?.productId,
          'productName': removedItem?.productName ??
              AppStrings.translate(
                  AppStrings.currentLocaleCode, 'unknown_product_fallback'),
          'lastQuantity': removedItem?.quantity,
        },
        userId: userId,
        userEmail: userEmail,
        restaurantId: restaurantId,
      ));

      notifyListeners();
    } catch (e) {
      throw Exception('Failed to delete inventory item: $e');
    }
  }

  Future<void> updateInventoryQuantity(
    String itemId,
    String restaurantId,
    double newQuantity,
    String userEmail, {
    String? userId,
  }) async {
    try {
      final item =
          await _firestoreService.getInventoryItem(itemId, restaurantId);
      final double oldQuantity = item.quantity;
      final clampedQty = newQuantity < 0 ? 0.0 : newQuantity;

      final updatedItem = item.copyWith(
        quantity: clampedQty,
        isOutOfService86: clampedQty <= 0 ? true : item.isOutOfService86,
        lastUpdated: Timestamp.now(),
      );

      await _firestoreService.updateInventoryItem(updatedItem, restaurantId);

      await _safeLog(ActivityLogEntry(
        id: const Uuid().v4(),
        timestamp: Timestamp.now(),
        eventType: 'STOCK_CHANGE',
        details: {
          'productId': item.productId,
          'productName': item.productName,
          'diff': clampedQty - oldQuantity,
          'final': clampedQty,
        },
        userId: userId,
        userEmail: userEmail,
        restaurantId: restaurantId,
      ));

      final index = _inventoryItems.indexWhere((i) => i.id == itemId);
      if (index != -1) {
        _inventoryItems[index] = updatedItem;
        notifyListeners();
      }
    } catch (e) {
      throw Exception('Failed to update inventory quantity: $e');
    }
  }

  /// Registra una merma, desperdicio o rotura de vajilla/equipo con impacto
  /// monetario estimado y motivo trazable.
  Future<void> recordWasteOrBreakage({
    required InventoryItem item,
    required String restaurantId,
    required double lostQuantity,
    required String reason,
    required String userEmail,
    String? userId,
    String? notes,
  }) async {
    if (lostQuantity <= 0) return;
    final newQty = (item.quantity - lostQuantity).clamp(0.0, double.infinity);
    final unitCost = item.averageCostPrice ?? item.lastPurchasePrice ?? 0.0;
    final estimatedLoss = unitCost * lostQuantity;

    final updated = item.copyWith(
      quantity: newQty,
      lastUpdated: Timestamp.now(),
    );
    await _firestoreService.updateInventoryItem(updated, restaurantId);

    await _safeLog(ActivityLogEntry(
      id: const Uuid().v4(),
      timestamp: Timestamp.now(),
      eventType: 'WASTE_OR_BREAKAGE',
      details: {
        'productId': item.productId,
        'productName': item.productName,
        'itemType': item.itemType.name,
        'quantity': lostQuantity,
        'unit': item.inventoryUnit,
        'reason': reason,
        'unitCost': unitCost,
        'estimatedLoss': estimatedLoss,
        'diff': -lostQuantity,
        'final': newQty,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
      userId: userId,
      userEmail: userEmail,
      restaurantId: restaurantId,
    ));

    final idx = _inventoryItems.indexWhere((i) => i.id == item.id);
    if (idx != -1) {
      _inventoryItems[idx] = updated;
      notifyListeners();
    }
  }

  /// Traslada o presta un utensilio/equipo/insumo a otra ubicación o estación
  /// (ej. Cocina Central → Banquetes).
  Future<void> transferItem({
    required InventoryItem item,
    required String restaurantId,
    String? toLocationId,
    String? toLocationName,
    String? toSubLocation,
    String? toStation,
    EquipmentStatus? newStatus,
    required String userEmail,
    String? userId,
    String? notes,
  }) async {
    final updated = item.copyWith(
      locationId: toLocationId ?? item.locationId,
      subLocation: toSubLocation ?? item.subLocation,
      station: toStation ?? item.station,
      equipmentStatus: newStatus ?? item.equipmentStatus,
      lastUpdated: Timestamp.now(),
    );
    await _firestoreService.updateInventoryItem(updated, restaurantId);

    await _safeLog(ActivityLogEntry(
      id: const Uuid().v4(),
      timestamp: Timestamp.now(),
      eventType: 'EQUIPMENT_TRANSFER',
      details: {
        'productId': item.productId,
        'productName': item.productName,
        'fromStation': item.station,
        'toStation': toStation ?? item.station,
        'toLocation': toLocationName,
        'toSubLocation': toSubLocation,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
      userId: userId,
      userEmail: userEmail,
      restaurantId: restaurantId,
    ));

    final idx = _inventoryItems.indexWhere((i) => i.id == item.id);
    if (idx != -1) {
      _inventoryItems[idx] = updated;
      notifyListeners();
    }
  }

  /// Cambia el estado operativo de un equipo/utensilio (ej. reportar falla).
  Future<void> updateEquipmentStatus({
    required InventoryItem item,
    required String restaurantId,
    required EquipmentStatus status,
    required String userEmail,
    String? userId,
    String? issueNotes,
  }) async {
    final updatedNotes = (issueNotes != null && issueNotes.trim().isNotEmpty)
        ? issueNotes.trim()
        : item.technicalNotes;
    final updated = item.copyWith(
      equipmentStatus: status,
      technicalNotes: updatedNotes,
      lastUpdated: Timestamp.now(),
    );
    await _firestoreService.updateInventoryItem(updated, restaurantId);

    await _safeLog(ActivityLogEntry(
      id: const Uuid().v4(),
      timestamp: Timestamp.now(),
      eventType: 'MAINTENANCE_REPORTED',
      details: {
        'productId': item.productId,
        'productName': item.productName,
        'status': HospitalityPresets.equipmentStatusLabel(status),
        'notes': issueNotes?.trim() ?? '',
      },
      userId: userId,
      userEmail: userEmail,
      restaurantId: restaurantId,
    ));

    final idx = _inventoryItems.indexWhere((i) => i.id == item.id);
    if (idx != -1) {
      _inventoryItems[idx] = updated;
      notifyListeners();
    }
  }

  Future<void> toggleOutOfService86({
    required InventoryItem item,
    required String restaurantId,
    required bool is86,
  }) async {
    final updated = item.copyWith(
      isOutOfService86: is86,
      lastUpdated: Timestamp.now(),
    );
    await _firestoreService.updateInventoryItem(updated, restaurantId);
    final idx = _inventoryItems.indexWhere((i) => i.id == item.id);
    if (idx != -1) {
      _inventoryItems[idx] = updated;
      notifyListeners();
    }
  }

  /// Recepción profesional de compra: soporta entrega parcial, factor de
  /// conversión (cajas → unidades), actualización de precio promedio ponderado
  /// y fecha de vencimiento del nuevo lote.
  Future<void> receivePurchaseItem({
    required InventoryItem item,
    required String restaurantId,
    required double receivedOrderQty,
    double? unitPurchasePrice,
    DateTime? newExpiryDate,
    required bool clearFromShoppingList,
    required String userEmail,
    String? userId,
  }) async {
    if (receivedOrderQty <= 0) return;

    final factor = (item.conversionFactorToProductUnit != null &&
            item.conversionFactorToProductUnit! > 0)
        ? item.conversionFactorToProductUnit!
        : 1.0;
    final addedStock = receivedOrderQty * factor;
    final newQuantity = item.quantity + addedStock;

    double? newAvgCost = item.averageCostPrice;
    double? newLastPrice = item.lastPurchasePrice;
    if (unitPurchasePrice != null && unitPurchasePrice > 0) {
      // Costo por unidad de inventario
      final unitInventoryCost = unitPurchasePrice / factor;
      newLastPrice = unitInventoryCost;
      final prevCost = item.averageCostPrice ?? item.lastPurchasePrice;
      if (prevCost != null && item.quantity > 0) {
        newAvgCost =
            ((item.quantity * prevCost) + (addedStock * unitInventoryCost)) /
                newQuantity;
      } else {
        newAvgCost = unitInventoryCost;
      }
    }

    final remainingToBuy = clearFromShoppingList
        ? 0.0
        : ((item.quantityToBuy ?? 0) - receivedOrderQty)
            .clamp(0.0, double.infinity);

    final updated = item.copyWith(
      quantity: newQuantity,
      lastPurchasePrice: newLastPrice,
      averageCostPrice: newAvgCost,
      expiryDate: newExpiryDate != null
          ? Timestamp.fromDate(newExpiryDate)
          : item.expiryDate,
      onShoppingList: clearFromShoppingList ? false : remainingToBuy > 0,
      quantityToBuy: remainingToBuy,
      isOutOfService86: newQuantity > 0 ? false : item.isOutOfService86,
      lastUpdated: Timestamp.now(),
    );

    await _firestoreService.updateInventoryItem(updated, restaurantId);

    await _safeLog(ActivityLogEntry(
      id: const Uuid().v4(),
      timestamp: Timestamp.now(),
      eventType: 'STOCK_CHANGE',
      details: {
        'productId': item.productId,
        'productName': item.productName,
        'diff': addedStock,
        'final': newQuantity,
        'source': 'PURCHASE_RECEIPT',
        if (unitPurchasePrice != null) 'purchasePrice': unitPurchasePrice,
      },
      userId: userId,
      userEmail: userEmail,
      restaurantId: restaurantId,
    ));

    final idx = _inventoryItems.indexWhere((i) => i.id == item.id);
    if (idx != -1) {
      _inventoryItems[idx] = updated;
      notifyListeners();
    }
  }

  /// Aplica un conteo físico (stock-take) sobre un mapa `{itemId: realQty}`,
  /// actualizando `lastStockTakeDate` y registrando diferencias reales.
  Future<int> applyStockTake({
    required String restaurantId,
    required Map<String, double> countedQuantities,
    required String userEmail,
    String? userId,
  }) async {
    int updatedCount = 0;
    final now = Timestamp.now();

    for (final entry in countedQuantities.entries) {
      final idx = _inventoryItems.indexWhere((i) => i.id == entry.key);
      if (idx == -1) continue;
      final item = _inventoryItems[idx];
      final realQty = entry.value < 0 ? 0.0 : entry.value;
      final diff = realQty - item.quantity;

      final updated = item.copyWith(
        quantity: realQty,
        lastStockTakeDate: now,
        lastUpdated: now,
      );
      await _firestoreService.updateInventoryItem(updated, restaurantId);
      _inventoryItems[idx] = updated;
      updatedCount++;

      if (diff != 0) {
        await _safeLog(ActivityLogEntry(
          id: const Uuid().v4(),
          timestamp: now,
          eventType: 'STOCK_TAKE',
          details: {
            'productId': item.productId,
            'productName': item.productName,
            'diff': diff,
            'final': realQty,
          },
          userId: userId,
          userEmail: userEmail,
          restaurantId: restaurantId,
        ));
      }
    }

    notifyListeners();
    return updatedCount;
  }

  Future<void> _safeLog(ActivityLogEntry entry) async {
    try {
      await _firestoreService.logActivity(entry);
    } catch (logError) {
      debugPrint('Non-critical: Failed to log activity: $logError');
    }
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }
}
