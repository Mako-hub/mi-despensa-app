import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/area.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/stock_request.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/default_locations.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/item_group.dart';
import 'package:mi_despensa_app/utils/menu_calculator.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import 'package:mi_despensa_app/utils/item_costs.dart';

class InventoryManagementProvider with ChangeNotifier {
  final FirestoreService _firestoreService;

  List<InventoryItem> _inventoryItems = [];
  List<InventoryLocation> _locations = [];
  List<Supplier> _suppliers = [];
  List<TemperatureLog> _temperatureLogs = [];
  List<CleaningTask> _cleaningTasks = [];
  List<StockTransfer> _transfers = const [];
  List<StockRequest> _requests = const [];
  List<CompanyVenue> _companyVenues = const [];
  List<Area> _areas = const [];
  List<SupplierOrder> _orders = const [];
  Map<String, double> _onTheWay = const {};
  String? _ordersError;
  String? _transfersError;

  StreamSubscription<List<InventoryItem>>? _inventorySubscription;
  StreamSubscription<List<StockTransfer>>? _transfersSubscription;
  StreamSubscription<List<StockRequest>>? _requestsSubscription;
  StreamSubscription<List<CompanyVenue>>? _venuesSubscription;
  StreamSubscription<List<Area>>? _areasSubscription;
  StreamSubscription<List<SupplierOrder>>? _ordersSubscription;
  String? _watchingRestaurantId;
  bool _watchingCosts = false;

  String? _cleaningError;

  /// Conteo web a medio cargar, por id de ítem: sobrevive al cambio de pantalla.
  final Map<String, String> stockCountDraft = {};
  String? _stockCountOwner;
  bool _isSavingStockCount = false;

  bool get isSavingStockCount => _isSavingStockCount;
  String? get cleaningError => _cleaningError;

  /// El borrador de [owner] (local y usuario); el de otro se descarta.
  Map<String, String> stockCountDraftOf(String owner) {
    if (_stockCountOwner != owner) stockCountDraft.clear();
    _stockCountOwner = owner;
    return stockCountDraft;
  }

  bool _isLoading = false;
  String? _error;
  String? _suppliersError;

  List<InventoryItem> get inventoryItems => _inventoryItems;
  List<InventoryLocation> get locations => _locations;
  List<Supplier> get suppliers => _suppliers;
  List<TemperatureLog> get temperatureLogs => _temperatureLogs;
  List<CleaningTask> get cleaningTasks => _cleaningTasks;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get suppliersError => _suppliersError;

  /// Envíos desde y hacia el local activo, del más nuevo al más viejo.
  List<StockTransfer> get transfers => _transfers;
  String? get transfersError => _transfersError;

  /// Envíos que esperan que alguien los cuente en el local activo.
  List<StockTransfer> get incomingTransfers => [
        for (final transfer in _transfers)
          if (transfer.isPending && transfer.toVenueId == _watchingRestaurantId)
            transfer,
      ];

  /// Pedidos del local activo a otros y de otros a él, del más nuevo al más
  /// viejo.
  List<StockRequest> get requests => _requests;

  /// Pedidos de otros locales que esperan respuesta.
  List<StockRequest> get incomingRequests => [
        for (final request in _requests)
          if (request.isOpen && request.fromVenueId == _watchingRestaurantId)
            request,
      ];

  /// Los demás locales de la empresa, por nombre.
  List<CompanyVenue> get otherVenues => [
        for (final venue in _companyVenues)
          if (venue.id != _watchingRestaurantId) venue,
      ];

  /// Nombre de la empresa del local activo, si un ADMIN ya lo dejó a mano.
  String? get companyName => _companyVenues
      .where((venue) => venue.id == _watchingRestaurantId)
      .firstOrNull
      ?.companyName;

  /// Áreas del local activo, por nombre. Sin áreas no se ofrece retirar.
  List<Area> get areas => _areas;

  /// Pedidos a proveedores del local activo, del más nuevo al más viejo.
  List<SupplierOrder> get orders => _orders;
  String? get ordersError => _ordersError;

  /// Lo pedido de un artículo que todavía no llegó, en su unidad de inventario.
  double onTheWay(String itemId) => _onTheWay[itemId] ?? 0;

  InventoryManagementProvider(this._firestoreService);

  @override
  void dispose() {
    _inventorySubscription?.cancel();
    _cancelTransfers();
    _cancelOrders();
    super.dispose();
  }

  /// Suscribe en tiempo real al inventario de [restaurantId] para que todos
  /// los puestos (cocina, barra, salón, depósito) vean cambios y alertas 86
  /// al instante y con soporte de caché offline de Firestore.
  /// [withCosts] trae también los precios, si el usuario los puede ver.
  void startWatchingInventory(String restaurantId, {bool withCosts = true}) {
    if (_watchingRestaurantId == restaurantId &&
        _watchingCosts == withCosts &&
        _inventorySubscription != null) {
      return;
    }
    _inventorySubscription?.cancel();
    // No mostrar los artículos de un local como si fueran de otro.
    if (_watchingRestaurantId != null &&
        (_watchingRestaurantId != restaurantId ||
            _watchingCosts != withCosts)) {
      _inventoryItems = [];
      _locations = [];
      _suppliers = [];
      _temperatureLogs = [];
      _cleaningTasks = [];
    }
    if (_watchingRestaurantId != restaurantId) _watchTransfers(restaurantId);
    _watchOrders(restaurantId, withCosts);
    _watchingRestaurantId = restaurantId;
    _watchingCosts = withCosts;
    _isLoading = true;
    notifyListeners();

    _inventorySubscription = _firestoreService
        .watchInventoryItems(restaurantId, withCosts: withCosts)
        .listen(
      (items) {
        _inventoryItems = items;
        _error = null;
        _isLoading = false;
        notifyListeners();
      },
      onError: (e) {
        _error = AppStrings.translate(AppStrings.currentLocaleCode,
            'error_load_inventory', {'error': '$e'});
        // El stream terminó: sin esto los cambios propios no se verían.
        _inventorySubscription = null;
        _isLoading = false;
        notifyListeners();
      },
    );
  }

  void _watchOrders(String restaurantId, bool withCosts) {
    _cancelOrders();
    _ordersSubscription = _firestoreService
        .watchOrders(restaurantId, withCosts: withCosts)
        .listen(
      (orders) {
        _orders = orders;
        _onTheWay = pendingByItem(orders);
        _ordersError = null;
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Failed to watch orders: $e');
        _ordersError = '$e';
        notifyListeners();
      },
    );
  }

  void _cancelOrders() {
    _ordersSubscription?.cancel();
    _ordersSubscription = null;
    _orders = const [];
    _onTheWay = const {};
    _ordersError = null;
  }

  void _watchTransfers(String restaurantId) {
    _cancelTransfers();
    _transfersSubscription =
        _firestoreService.watchTransfers(restaurantId).listen(
      (transfers) {
        _transfers = transfers;
        _transfersError = null;
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Failed to watch transfers: $e');
        _transfersError = '$e';
        notifyListeners();
      },
    );
    _requestsSubscription =
        _firestoreService.watchRequests(restaurantId).listen(
      (requests) {
        _requests = requests;
        notifyListeners();
      },
      onError: (Object e) => debugPrint('Failed to watch requests: $e'),
    );
    _venuesSubscription =
        _firestoreService.watchCompanyVenues(restaurantId).listen(
      (venues) {
        _companyVenues = [
          ...venues
        ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        notifyListeners();
      },
      onError: (Object e) => debugPrint('Failed to watch venues: $e'),
    );
    _areasSubscription = _firestoreService.watchAreas(restaurantId).listen(
      (areas) {
        _areas = [...areas]..sort((a, b) =>
            InventoryQuery.fold(a.name).compareTo(InventoryQuery.fold(b.name)));
        notifyListeners();
      },
      onError: (Object e) => debugPrint('Failed to watch areas: $e'),
    );
  }

  void _cancelTransfers() {
    _transfersSubscription?.cancel();
    _requestsSubscription?.cancel();
    _venuesSubscription?.cancel();
    _areasSubscription?.cancel();
    _transfersSubscription = null;
    _requestsSubscription = null;
    _venuesSubscription = null;
    _areasSubscription = null;
    _transfers = const [];
    _requests = const [];
    _companyVenues = const [];
    _areas = const [];
    _transfersError = null;
  }

  /// Si una respuesta de [restaurantId] todavía sirve: pudo llegar después de
  /// cambiar de local.
  bool _isCurrent(String restaurantId) =>
      _watchingRestaurantId == null || _watchingRestaurantId == restaurantId;

  void stopWatchingInventory() {
    _inventorySubscription?.cancel();
    _inventorySubscription = null;
    _cancelTransfers();
    _cancelOrders();
    _watchingRestaurantId = null;
  }

  void clear() {
    stopWatchingInventory();
    _inventoryItems = [];
    _locations = [];
    _suppliers = [];
    _temperatureLogs = [];
    _cleaningTasks = [];
    stockCountDraft.clear();
    _error = null;
    _suppliersError = null;
    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadInventoryItems(String restaurantId,
      {bool withCosts = true}) async {
    _setLoading(true);
    try {
      _inventoryItems = await _firestoreService
          .getInventoryItemsByRestaurant(restaurantId, withCosts: withCosts);
      _error = null;
    } catch (e) {
      _error = AppStrings.translate(AppStrings.currentLocaleCode,
          'error_load_inventory', {'error': '$e'});
    } finally {
      _setLoading(false);
    }
  }

  Future<void> loadLocationsForRestaurant(String restaurantId) async {
    try {
      final locations = await _firestoreService.getLocations(restaurantId);
      if (!_isCurrent(restaurantId)) return;
      _locations = locations..sort((a, b) => a.name.compareTo(b.name));
      _error = null;
      notifyListeners();
    } catch (e) {
      if (!_isCurrent(restaurantId)) return;
      _error = AppStrings.translate(AppStrings.currentLocaleCode,
          'error_load_locations', {'error': '$e'});
      notifyListeners();
    }
  }

  Future<void> loadSuppliers(String restaurantId) async {
    try {
      final suppliers = await _firestoreService.getSuppliers(restaurantId);
      if (!_isCurrent(restaurantId)) return;
      _suppliers = suppliers;
      _suppliersError = null;
      notifyListeners();
    } catch (e) {
      if (!_isCurrent(restaurantId)) return;
      _suppliersError = AppStrings.translate(AppStrings.currentLocaleCode,
          'error_load_suppliers', {'error': '$e'});
      notifyListeners();
    }
  }

  Future<void> loadTemperatureLogs(String restaurantId) async {
    try {
      final logs = await _firestoreService.getTemperatureLogs(restaurantId);
      if (!_isCurrent(restaurantId)) return;
      _temperatureLogs = logs;
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to load temperature logs: $e');
    }
  }

  /// Mediciones de un período, sin tocar las que muestra la pantalla.
  Future<List<TemperatureLog>> temperatureLogsBetween(
          String restaurantId, DateTime start, DateTime end) =>
      _firestoreService.getTemperatureLogsBetween(restaurantId, start, end);

  Future<void> loadCleaningTasks(String restaurantId) async {
    try {
      final tasks = await _firestoreService.getCleaningTasks(restaurantId);
      if (!_isCurrent(restaurantId)) return;
      _cleaningTasks = tasks;
      _cleaningError = null;
    } catch (e) {
      debugPrint('Failed to load cleaning tasks: $e');
      if (!_isCurrent(restaurantId)) return;
      _cleaningError = '$e';
    }
    notifyListeners();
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
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_agregar_ubicacion', {'error': '$e'}));
    }
  }

  Future<void> updateLocation(InventoryLocation location) async {
    await _firestoreService.updateLocation(location);
    final idx = _locations.indexWhere((l) => l.id == location.id);
    if (idx != -1) {
      _locations[idx] = location.copyWith(
        lastTempCelsius: _locations[idx].lastTempCelsius,
        lastTempAt: _locations[idx].lastTempAt,
      );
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
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_eliminar_ubicacion', {'error': '$e'}));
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
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_crear_ubicaciones_por_defecto', {'error': '$e'}));
    }
  }

  /// Cuántos productos tienen [id], preguntado al servidor: la lista en
  /// pantalla puede estar vacía por una falla de carga.
  Future<int> countItems(String restaurantId, ItemGroup group, String id) =>
      _firestoreService.countInventoryItems(restaurantId, group, id);

  /// Pasa a [to] los productos de [from]. Devuelve cuántos eran.
  Future<int> moveItems(
      String restaurantId, ItemGroup group, String from, String to) async {
    final moved = await _firestoreService.moveInventoryItems(
        restaurantId, group, from, to);
    if (!_isCurrent(restaurantId)) return moved;
    _inventoryItems = [
      for (final item in _inventoryItems)
        group.idOf(item) == from ? group.assign(item, to) : item,
    ];
    notifyListeners();
    return moved;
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

  // --- Áreas ---

  Future<void> saveArea(String restaurantId, String name, {String? id}) =>
      _firestoreService.saveAreas(
          restaurantId, [Area(id: id ?? const Uuid().v4(), name: name.trim())]);

  /// Agrega las sugeridas que falten. Devuelve cuántas.
  Future<int> addSuggestedAreas(String restaurantId, String lang) async {
    final used = {for (final area in _areas) InventoryQuery.fold(area.name)};
    final missing = [
      for (final key in suggestedAreaKeys)
        if (AppStrings.translate(lang, key) case final name
            when !used.contains(InventoryQuery.fold(name)))
          Area(id: const Uuid().v4(), name: name),
    ];
    if (missing.isNotEmpty) {
      await _firestoreService.saveAreas(restaurantId, missing);
    }
    return missing.length;
  }

  Future<void> deleteArea(String restaurantId, String areaId) =>
      _firestoreService.deleteArea(restaurantId, areaId);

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

    await _firestoreService.recordTemperature(log);

    _temperatureLogs = [log, ..._temperatureLogs];
    _locations = [
      for (final current in _locations)
        current.id == location.id
            ? current.copyWith(
                lastTempCelsius: temperatureCelsius, lastTempAt: now)
            : current,
    ];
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
    String completedBy, {
    String? userEmail,
    String? userId,
  }) async {
    final now = Timestamp.now();
    await _firestoreService.completeCleaningTask(
      task.id,
      task.restaurantId,
      completedAt: now,
      completedBy: completedBy,
      // La tarea guarda solo la última vez: todas quedan en el historial.
      log: _logEntry(
        'CLEANING_DONE',
        task.restaurantId,
        {
          'taskId': task.id,
          'productName': task.title,
          'zone': task.zone,
          'completedBy': completedBy,
        },
        userEmail: userEmail,
        userId: userId,
      ),
    );
    _cleaningTasks = [
      for (final current in _cleaningTasks)
        current.id == task.id
            ? current.copyWith(
                lastCompletedAt: now, lastCompletedBy: completedBy)
            : current,
    ];
    notifyListeners();
  }

  Future<void> deleteCleaningTask(String taskId, String restaurantId) async {
    await _firestoreService.deleteCleaningTask(taskId, restaurantId);
    _cleaningTasks.removeWhere((t) => t.id == taskId);
    notifyListeners();
  }

  // --- Inventario CRUD y Operaciones avanzadas ---

  ActivityLogEntry _logEntry(
    String eventType,
    String restaurantId,
    Map<String, dynamic> details, {
    String? userEmail,
    String? userId,
  }) =>
      ActivityLogEntry(
        id: const Uuid().v4(),
        timestamp: Timestamp.now(),
        eventType: eventType,
        details: details,
        userId: userId,
        userEmail: userEmail,
        restaurantId: restaurantId,
      );

  InventoryItem? _localItem(String itemId) {
    for (final item in _inventoryItems) {
      if (item.id == itemId) return item;
    }
    return null;
  }

  Map<String, dynamic> _changesBetween(
      InventoryItem before, InventoryItem after) {
    final previous = before.toMap();
    final changes = {
      for (final field in after.toMap().entries)
        if (field.value != previous[field.key]) field.key: field.value,
    };
    // Los precios se guardan juntos: uno solo borraría el otro.
    return changes.keys.any(itemCostFields.contains)
        ? {...changes, ...splitCosts(after.toMap(), itemCostFields).costs}
        : changes;
  }

  /// Guarda solo los campos que difieren entre [before] y [after]. Con
  /// [relative] el stock se suma o resta en el servidor en vez de fijarse.
  Future<void> _saveChanges(
    InventoryItem before,
    InventoryItem after,
    String restaurantId, {
    bool relative = false,
    ActivityLogEntry? log,
  }) async {
    final changes = _changesBetween(before, after);
    final delta = relative ? after.quantity - before.quantity : 0.0;
    if (relative) changes.remove('quantity');
    if (delta == 0 && changes.keys.every((key) => key == 'lastUpdated')) return;

    await _firestoreService.patchInventoryItem(before.id, restaurantId, changes,
        quantityDelta: delta, log: log);

    // Con la sincronización activa el stream ya trajo el cambio; repetirlo acá
    // contaría dos veces la diferencia.
    if (_inventorySubscription != null) return;
    final current = _localItem(before.id);
    if (current == null) return;
    final updated = InventoryItem.fromMap({
      ...current.toMap(),
      ...changes,
      if (relative) 'quantity': current.quantity + delta,
    }, current.id);
    _inventoryItems = [
      for (final item in _inventoryItems)
        item.id == updated.id ? updated : item,
    ];
    notifyListeners();
  }

  /// [product] es su ficha de catálogo, si hay que crearla con el artículo.
  Future<void> addInventoryItem(
    InventoryItem item,
    String restaurantId, {
    Product? product,
    String? userEmail,
    String? userId,
  }) async {
    try {
      await _firestoreService.createInventoryItem(
        item,
        restaurantId,
        product: product,
        log: _logEntry(
          'ITEM_CREATED',
          restaurantId,
          {
            'productId': item.productId,
            'productName': item.productName,
            'initialQuantity': item.quantity,
            'unit': item.inventoryUnit,
            'itemType': item.itemType.name,
          },
          userEmail: userEmail,
          userId: userId,
        ),
      );
      if (_localItem(item.id) == null) {
        _inventoryItems = [..._inventoryItems, item];
      }
      notifyListeners();
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_agregar_articulo', {'error': '$e'}));
    }
  }

  /// [original] es la versión que vio el usuario al empezar a editar: lo que
  /// otra persona haya cambiado mientras tanto se conserva.
  Future<void> updateInventoryItem(
    InventoryItem item,
    String restaurantId, {
    required InventoryItem original,
    String? userEmail,
    String? userId,
    bool logActivity = true,
  }) async {
    try {
      await _saveChanges(
        original,
        item,
        restaurantId,
        log: logActivity
            ? _logEntry(
                'ITEM_EDITED',
                restaurantId,
                {
                  'productId': item.productId,
                  'productName': item.productName,
                  'changes': AppStrings.translate(
                      AppStrings.currentLocaleCode, 'event_item_edited'),
                  if (item.quantity != original.quantity) ...{
                    'diff': item.quantity - original.quantity,
                    'final': item.quantity,
                  },
                },
                userEmail: userEmail,
                userId: userId,
              )
            : null,
      );
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_actualizar_articulo', {'error': '$e'}));
    }
  }

  Future<void> deleteInventoryItem(
    String itemId,
    String restaurantId, {
    String? userEmail,
    String? userId,
  }) async {
    try {
      final removedItem = _localItem(itemId);
      await _firestoreService.deleteInventoryItem(
        itemId,
        restaurantId,
        log: _logEntry(
          'ITEM_DELETED',
          restaurantId,
          {
            'productId': removedItem?.productId,
            'productName': removedItem?.productName ??
                AppStrings.translate(
                    AppStrings.currentLocaleCode, 'unknown_product_fallback'),
            'lastQuantity': removedItem?.quantity,
          },
          userEmail: userEmail,
          userId: userId,
        ),
      );
      _inventoryItems =
          _inventoryItems.where((item) => item.id != itemId).toList();
      notifyListeners();
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_eliminar_articulo', {'error': '$e'}));
    }
  }

  /// Fija el stock en un valor exacto, contado por el usuario. Para sumar o
  /// restar usar [adjustInventoryQuantity].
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
      await _changeStock(
          item, restaurantId, newQuantity < 0 ? 0.0 : newQuantity, userEmail,
          userId: userId, relative: false);
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_actualizar_cantidad', {'error': '$e'}));
    }
  }

  /// Suma o resta [delta] al stock, sin bajar de cero.
  Future<void> adjustInventoryQuantity(
    InventoryItem item,
    String restaurantId,
    double delta,
    String userEmail, {
    String? userId,
  }) async {
    try {
      final current = _localItem(item.id) ?? item;
      final target = current.quantity + delta;
      await _changeStock(
          current, restaurantId, target < 0 ? 0.0 : target, userEmail,
          userId: userId, relative: true);
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_actualizar_cantidad', {'error': '$e'}));
    }
  }

  Future<void> _changeStock(
    InventoryItem item,
    String restaurantId,
    double quantity,
    String userEmail, {
    required String? userId,
    required bool relative,
  }) async {
    if (quantity == item.quantity) return;
    await _saveChanges(
      item,
      item.copyWith(
        quantity: quantity,
        isOutOfService86: quantity <= 0 ? true : item.isOutOfService86,
        lastUpdated: Timestamp.now(),
      ),
      restaurantId,
      relative: relative,
      log: _logEntry(
        'STOCK_CHANGE',
        restaurantId,
        {
          'productId': item.productId,
          'productName': item.productName,
          'diff': quantity - item.quantity,
          'final': quantity,
        },
        userEmail: userEmail,
        userId: userId,
      ),
    );
  }

  /// Registra una merma, desperdicio o rotura con su costo estimado. No se
  /// puede perder más de lo que hay: devuelve la cantidad realmente registrada.
  Future<double> recordWasteOrBreakage({
    required InventoryItem item,
    required String restaurantId,
    required double lostQuantity,
    required String reason,
    required String userEmail,
    String? userId,
    String? notes,
  }) async {
    final current = _localItem(item.id) ?? item;
    final lost =
        lostQuantity < current.quantity ? lostQuantity : current.quantity;
    if (lost <= 0) return 0;
    final newQty = current.quantity - lost;
    final unitCost = current.averageCostPrice ?? current.lastPurchasePrice;

    await _saveChanges(
      current,
      current.copyWith(
        quantity: newQty,
        isOutOfService86: newQty <= 0 ? true : current.isOutOfService86,
        lastUpdated: Timestamp.now(),
      ),
      restaurantId,
      relative: true,
      log: _logEntry(
        'WASTE_OR_BREAKAGE',
        restaurantId,
        {
          'productId': current.productId,
          'productName': current.productName,
          'itemType': current.itemType.name,
          'quantity': lost,
          'unit': current.inventoryUnit,
          'reason': reason,
          'itemId': current.id,
          if (unitCost != null) ...{
            'unitCost': unitCost,
            'estimatedLoss': unitCost * lost,
          },
          'diff': -lost,
          'final': newQty,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
        userEmail: userEmail,
        userId: userId,
      ),
    );
    return lost;
  }

  /// Descuenta lo que se lleva [area]. No sale más de lo que hay: devuelve la
  /// cantidad realmente retirada.
  Future<double> withdrawStock({
    required InventoryItem item,
    required String restaurantId,
    required double quantity,
    required Area area,
    required String userEmail,
    String? userId,
  }) async {
    final current = _localItem(item.id) ?? item;
    final taken = quantity < current.quantity ? quantity : current.quantity;
    if (taken <= 0) return 0;
    final left = current.quantity - taken;
    final cost = unitCost(current);
    await _saveChanges(
      current,
      current.copyWith(
        quantity: left,
        isOutOfService86: left <= 0 ? true : current.isOutOfService86,
        lastUpdated: Timestamp.now(),
      ),
      restaurantId,
      relative: true,
      log: _logEntry(
        'AREA_WITHDRAWAL',
        restaurantId,
        {
          'productId': current.productId,
          'productName': current.productName,
          'itemId': current.id,
          'quantity': taken,
          'unit': current.inventoryUnit,
          'areaId': area.id,
          'area': area.name,
          'diff': -taken,
          'final': left,
          if (cost != null) ...{
            'unitCost': cost,
            'estimatedLoss': cost * taken,
          },
        },
        userEmail: userEmail,
        userId: userId,
      ),
    );
    return taken;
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
    await _saveChanges(
      item,
      updated,
      restaurantId,
      log: _logEntry(
        'EQUIPMENT_TRANSFER',
        restaurantId,
        {
          'productId': item.productId,
          'productName': item.productName,
          'fromStation': item.station,
          'toStation': toStation ?? item.station,
          'toLocation': toLocationName,
          'toSubLocation': toSubLocation,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
        userEmail: userEmail,
        userId: userId,
      ),
    );
  }

  // --- Envíos entre locales ---

  /// Manda [quantity] de [item] a otro local: sale ya del stock y queda en
  /// camino hasta que allá lo cuenten.
  Future<void> sendTransfer({
    required InventoryItem item,
    required String restaurantId,
    required String restaurantName,
    required CompanyVenue to,
    required double quantity,
    String? categoryName,
    String? note,
    StockRequest? request,
    required AppUser user,
    required String userName,
  }) async {
    final current = _localItem(item.id) ?? item;
    if (quantity <= 0 || quantity > current.quantity) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_cantidad_invalida', {'name': item.productName}));
    }
    final left = current.quantity - quantity;
    final trimmed = note?.trim() ?? '';
    final transfer = StockTransfer(
      id: const Uuid().v4(),
      fromVenueId: restaurantId,
      fromVenueName: restaurantName,
      toVenueId: to.id,
      toVenueName: to.name,
      itemId: current.id,
      productId: current.productId,
      productName: current.productName,
      unit: current.inventoryUnit,
      quantity: quantity,
      item: StockTransfer.itemDataOf(current),
      categoryName: categoryName,
      note: trimmed.isEmpty ? null : trimmed,
      sentBy: user.uid,
      sentByName: userName,
      sentAt: Timestamp.now(),
    );
    final currency = _companyVenues
        .where((venue) => venue.id == restaurantId)
        .firstOrNull
        ?.currency;
    final costs = splitCosts(current.toMap(), itemCostFields).costs;
    await _firestoreService.sendTransfer(
      transfer,
      request: request?.close(
        RequestStatus.accepted,
        by: user.uid,
        byName: userName,
        transferId: transfer.id,
      ),
      itemChanges: {
        'lastUpdated': Timestamp.now(),
        if (left <= 0) 'isOutOfService86': true,
      },
      // Un precio en otra moneda no le sirve al destino.
      costs: currency == to.currency && costs.values.any((c) => c != null)
          ? costs
          : const {},
      log: _transferLog('TRANSFER_SENT', restaurantId, transfer, user,
          diff: -quantity, finalQuantity: left),
    );
  }

  /// Le pide [quantity] de un producto a [from], otro local de la empresa. No
  /// mueve stock: eso pasa si lo acepta.
  Future<void> requestStock({
    required CompanyVenue from,
    required String restaurantId,
    required String restaurantName,
    required String productId,
    required String productName,
    required String unit,
    required double quantity,
    String? note,
    required AppUser user,
    required String userName,
  }) {
    final trimmed = note?.trim() ?? '';
    return _firestoreService.createRequest(StockRequest(
      id: const Uuid().v4(),
      fromVenueId: from.id,
      fromVenueName: from.name,
      toVenueId: restaurantId,
      toVenueName: restaurantName,
      productId: productId,
      productName: productName,
      unit: unit,
      quantity: quantity,
      note: trimmed.isEmpty ? null : trimmed,
      requestedBy: user.uid,
      requestedByName: userName,
      requestedAt: Timestamp.now(),
    ));
  }

  /// Rechaza un pedido recibido o cancela uno propio.
  Future<void> closeRequest(
    StockRequest request,
    RequestStatus status, {
    required AppUser user,
    required String userName,
  }) =>
      _firestoreService
          .closeRequest(request.close(status, by: user.uid, byName: userName));

  /// Artículos del local con stock para responder [request].
  List<InventoryItem> stockFor(StockRequest request) => [
        for (final item in _inventoryItems)
          if (item.productId == request.productId &&
              item.inventoryUnit == request.unit &&
              item.quantity > 0)
            item,
      ]..sort((a, b) => b.quantity.compareTo(a.quantity));

  /// Artículos del local donde se puede sumar lo que llega: el mismo producto
  /// contado en la misma unidad.
  List<InventoryItem> matchesFor(StockTransfer transfer) => [
        for (final item in _inventoryItems)
          if (item.productId == transfer.productId &&
              item.inventoryUnit == transfer.unit)
            item,
      ];

  /// Da por recibido lo contado y lo suma a [into] o, si es null, a un artículo
  /// nuevo en [locationId]. De eso, [returnedQuantity] no hace falta y vuelve al
  /// origen.
  Future<void> receiveTransfer({
    required StockTransfer transfer,
    required double receivedQuantity,
    double returnedQuantity = 0,
    InventoryItem? into,
    String? locationId,
    String? categoryId,
    required AppUser user,
    required String userName,
  }) async {
    if (receivedQuantity < 0 ||
        receivedQuantity > transfer.quantity ||
        returnedQuantity < 0 ||
        returnedQuantity > receivedQuantity) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_cantidad_invalida', {'name': transfer.productName}));
    }
    final closed = transfer.close(
      TransferStatus.received,
      by: user.uid,
      byName: userName,
      receivedQuantity: receivedQuantity,
      returnedQuantity: returnedQuantity,
      returnId: returnedQuantity > 0 ? const Uuid().v4() : null,
    );
    final kept = closed.kept;
    final current = into == null ? null : _localItem(into.id) ?? into;
    final arrived = kept > 0;
    await _firestoreService.receiveTransfer(
      closed,
      returning: switch (closed.returnId) {
        final id? => transfer.returning(
            id: id,
            quantity: returnedQuantity,
            itemId: current?.id ?? transfer.id,
            by: user.uid,
            byName: userName,
          ),
        null => null,
      },
      created: arrived && current == null
          ? transfer.toItem(
              id: transfer.id,
              quantity: kept,
              locationId: locationId,
              categoryId: categoryId,
            )
          : null,
      itemId: arrived ? current?.id : null,
      itemChanges: arrived && current != null
          ? await _mergeChanges(current, transfer, kept)
          : const {},
      log: _transferLog('TRANSFER_RECEIVED', transfer.toVenueId, closed, user,
          diff: kept, finalQuantity: (current?.quantity ?? 0) + kept),
    );
  }

  Future<Map<String, dynamic>> _mergeChanges(
      InventoryItem item, StockTransfer transfer, double received) async {
    final hasStock = item.quantity > 0;
    final arriving = transfer.item['expiryDate'] as Timestamp?;
    final expiry = item.expiryDate;
    // Con dos partidas juntas manda la que vence antes.
    final keepsExpiry = hasStock &&
        expiry != null &&
        (arriving == null || expiry.compareTo(arriving) <= 0);
    return {
      'lastUpdated': Timestamp.now(),
      if (item.isOutOfService86) 'isOutOfService86': false,
      if (arriving != null && !keepsExpiry) 'expiryDate': arriving,
      if (_watchingCosts) ...await _mergedCosts(item, transfer, received),
    };
  }

  /// Costo promedio con lo que llega. Sin poder ver los precios, el artículo
  /// conserva el suyo.
  Future<Map<String, dynamic>> _mergedCosts(
      InventoryItem item, StockTransfer transfer, double received) async {
    final Map<String, dynamic>? sent;
    try {
      sent = await _firestoreService.getTransferCosts(transfer);
    } on Exception catch (e) {
      debugPrint('Non-critical: transfer costs failed: $e');
      return const {};
    }
    final last = (sent?['lastPurchasePrice'] as num?)?.toDouble();
    final cost = (sent?['averageCostPrice'] as num?)?.toDouble() ?? last;
    if (cost == null) return const {};
    final previous = item.averageCostPrice ?? item.lastPurchasePrice;
    final stock = item.quantity;
    return {
      'averageCostPrice': previous == null || stock <= 0
          ? cost
          : (stock * previous + received * cost) / (stock + received),
      'lastPurchasePrice': item.lastPurchasePrice ?? last,
    };
  }

  /// Anula un envío que nadie recibió: el stock vuelve al local.
  Future<void> cancelTransfer({
    required StockTransfer transfer,
    required AppUser user,
    required String userName,
  }) async {
    final item = _localItem(transfer.itemId);
    // Sin la lista no se sabe si el artículo sigue ahí, y crearlo lo pisaría.
    if (item == null && (_isLoading || _error != null)) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'err_inventario_sin_cargar'));
    }
    await _firestoreService.cancelTransfer(
      transfer.close(TransferStatus.cancelled, by: user.uid, byName: userName),
      restored: item == null
          ? transfer.toItem(id: transfer.itemId, quantity: transfer.quantity)
          : null,
      itemChanges: {
        'lastUpdated': Timestamp.now(),
        if (item != null && item.quantity <= 0) 'isOutOfService86': false,
      },
      log: _transferLog(
          'TRANSFER_CANCELLED', transfer.fromVenueId, transfer, user,
          diff: transfer.quantity,
          finalQuantity: (item?.quantity ?? 0) + transfer.quantity),
    );
  }

  ActivityLogEntry _transferLog(
    String eventType,
    String restaurantId,
    StockTransfer transfer,
    AppUser user, {
    required double diff,
    required double finalQuantity,
  }) =>
      _logEntry(
        eventType,
        restaurantId,
        {
          'transferId': transfer.id,
          'productId': transfer.productId,
          'productName': transfer.productName,
          'unit': transfer.unit,
          'venue': transfer.otherVenueName(restaurantId),
          'sent': transfer.quantity,
          if (transfer.returnedQuantity > 0)
            'returned': transfer.returnedQuantity,
          'diff': diff,
          'final': finalQuantity,
        },
        userEmail: user.email,
        userId: user.uid,
      );

  /// Cambia el estado operativo de un equipo/utensilio (ej. reportar falla).
  Future<void> updateEquipmentStatus({
    required InventoryItem item,
    required String restaurantId,
    required EquipmentStatus status,
    required String userEmail,
    String? userId,
    String? issueNotes,
  }) async {
    final issue = issueNotes?.trim() ?? '';
    final updated = InventoryItem.fromMap({
      ...item.toMap(),
      'equipmentStatus': status.name,
      // La falla dura hasta que se repara; queda igual en el historial.
      'issueNotes': status != EquipmentStatus.maintenance
          ? null
          : issue.isEmpty
              ? item.issueNotes
              : issue,
      'lastUpdated': Timestamp.now(),
    }, item.id);
    await _saveChanges(
      item,
      updated,
      restaurantId,
      log: _logEntry(
        'MAINTENANCE_REPORTED',
        restaurantId,
        {
          'productId': item.productId,
          'productName': item.productName,
          'status': HospitalityPresets.equipmentStatusLabel(status),
          'notes': issueNotes?.trim() ?? '',
        },
        userEmail: userEmail,
        userId: userId,
      ),
    );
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
    await _saveChanges(item, updated, restaurantId);
  }

  /// Lleva a Compras los faltantes del menú y devuelve cuántos ítems quedaron
  /// en la lista. Conserva la cantidad pedida si ya era mayor, así repetir el
  /// envío no duplica el pedido.
  Future<int> addShortagesToShoppingList(
      String restaurantId, List<IngredientShortage> shortages) async {
    return _orderItems(restaurantId, {
      for (final shortage in shortages)
        if (shortage.item case final item?) item: shortage.quantity,
    });
  }

  /// Agrega los ítems a Compras con lo que falta para llegar al stock máximo
  /// (o al mínimo, si no hay máximo), sin contar lo que ya está en camino. Como
  /// poco, una unidad de compra.
  Future<int> addItemsToShoppingList(
          String restaurantId, List<InventoryItem> items) =>
      _orderItems(restaurantId, {
        for (final item in items)
          item: (item.maximumStockLevel ?? item.minimumStockLevel) -
              item.quantity -
              onTheWay(item.id),
      });

  Future<int> _orderItems(
      String restaurantId, Map<InventoryItem, double> missingByItem) async {
    final quantities = <String, double>{};
    missingByItem.forEach((item, missing) {
      final needed =
          missing > 0 ? MenuCalculator.purchaseQuantity(item, missing) : 1.0;
      final ordered = item.onShoppingList ? (item.quantityToBuy ?? 0.0) : 0.0;
      quantities[item.id] = needed > ordered ? needed : ordered;
    });
    if (quantities.isEmpty) return 0;

    await _firestoreService.setShoppingQuantities(restaurantId, quantities);
    _inventoryItems = [
      for (final item in _inventoryItems)
        quantities.containsKey(item.id)
            ? item.copyWith(
                onShoppingList: true, quantityToBuy: quantities[item.id])
            : item,
    ];
    notifyListeners();
    return quantities.length;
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

    final factor = purchaseFactor(item);
    final addedStock = receivedOrderQty * factor;
    final received = itemAfterReceipt(
      item,
      added: addedStock,
      unitCost: unitPurchasePrice == null ? null : unitPurchasePrice / factor,
      expiry: newExpiryDate,
    );

    final remainingToBuy = clearFromShoppingList
        ? 0.0
        : ((item.quantityToBuy ?? 0) - receivedOrderQty)
            .clamp(0.0, double.infinity);

    final updated = received.copyWith(
      onShoppingList: clearFromShoppingList ? false : remainingToBuy > 0,
      quantityToBuy: remainingToBuy,
    );

    await _saveChanges(
      item,
      updated,
      restaurantId,
      relative: true,
      log: _logEntry(
        'STOCK_CHANGE',
        restaurantId,
        {
          'productId': item.productId,
          'productName': item.productName,
          'diff': addedStock,
          'final': updated.quantity,
          'source': 'PURCHASE_RECEIPT',
          if (unitPurchasePrice != null) 'purchasePrice': unitPurchasePrice,
        },
        userEmail: userEmail,
        userId: userId,
      ),
    );
  }

  /// Anota el pedido de [items] a un proveedor. No toca el stock: eso pasa al
  /// recibirlo. Devuelve enseguida el pedido; [saved] termina al guardarse.
  ({SupplierOrder order, Future<void> saved}) placeOrder({
    required String restaurantId,
    required Supplier? supplier,
    required List<InventoryItem> items,
    required AppUser user,
    required String userName,
    DateTime? expectedAt,
    String? note,
  }) {
    final last = _orders.fold(
        0, (max, order) => order.number > max ? order.number : max);
    final order = SupplierOrder(
      id: const Uuid().v4(),
      number: last + 1,
      supplierId: supplier?.id,
      supplierName: supplier?.name ?? '',
      lines: [
        for (final item in PurchaseGroup(supplier, items).receivable)
          OrderLine(
            itemId: item.id,
            productId: item.productId,
            productName: item.productName,
            unit: item.inventoryUnit,
            factor: purchaseFactor(item),
            ordered: item.quantityToBuy!,
            expectedPrice: purchaseUnitPrice(item),
          ),
      ],
      createdAt: Timestamp.now(),
      createdBy: user.uid,
      createdByName: userName,
      expectedAt: expectedAt == null ? null : Timestamp.fromDate(expectedAt),
      note: note,
    );
    return (
      order: order,
      saved: _firestoreService.createOrder(restaurantId, order),
    );
  }

  /// Ingresa al stock lo que llegó de [order]. Con todo resuelto lo cierra.
  Future<void> receiveOrder({
    required SupplierOrder order,
    required String restaurantId,
    required List<LineReceipt> receipts,
    required AppUser user,
    required String userName,
  }) {
    final byItem = {
      for (final receipt in receipts)
        if (receipt.hasEffect) receipt.line.itemId: receipt,
    };
    if (byItem.isEmpty) return Future.value();
    final done = order.lines
        .every((line) => byItem[line.itemId]?.settles ?? line.isSettled);
    return _firestoreService.receiveOrder(
      restaurantId,
      order.id,
      [
        for (final receipt in byItem.values)
          (
            receipt: receipt,
            stock: receipt.quantity <= 0
                ? null
                : _stockReceipt(order, receipt, restaurantId, user),
          ),
      ],
      orderChanges: done ? _closing(OrderStatus.received, user, userName) : {},
    );
  }

  ({Map<String, dynamic> changes, double added, ActivityLogEntry log})?
      _stockReceipt(SupplierOrder order, LineReceipt receipt,
          String restaurantId, AppUser user) {
    final line = receipt.line;
    final item = _localItem(line.itemId);
    if (item == null) return null;
    final added = receipt.quantity * line.factor;
    final price = receipt.price;
    final updated = itemAfterReceipt(
      item,
      added: added,
      unitCost: price == null ? null : price / line.factor,
      expiry: receipt.expiry,
    );
    return (
      changes: {..._changesBetween(item, updated)}..remove('quantity'),
      added: added,
      log: _logEntry(
        'STOCK_CHANGE',
        restaurantId,
        {
          'productId': item.productId,
          'productName': item.productName,
          'diff': added,
          'final': updated.quantity,
          'source': 'PURCHASE_RECEIPT',
          'orderNumber': order.number,
          if (price != null) 'purchasePrice': price,
        },
        userEmail: user.email,
        userId: user.uid,
      ),
    );
  }

  /// Cancela [order] entero. Con [backToList], sus productos vuelven a la lista
  /// de compras; lo que ya se había vuelto a anotar no se pisa.
  Future<void> cancelOrder({
    required SupplierOrder order,
    required String restaurantId,
    required bool backToList,
    required AppUser user,
    required String userName,
  }) =>
      _firestoreService.cancelOrder(
        restaurantId,
        order,
        _closing(OrderStatus.cancelled, user, userName),
        toList: {
          if (backToList)
            for (final line in order.lines)
              if (_localItem(line.itemId) case final item?
                  when !item.onShoppingList)
                line.itemId: line.ordered,
        },
      );

  Map<String, dynamic> _closing(
          OrderStatus status, AppUser user, String userName) =>
      {
        'status': status.name,
        'closedAt': Timestamp.now(),
        'closedBy': user.uid,
        'closedByName': userName,
      };

  /// Aplica un conteo físico (stock-take) sobre un mapa `{itemId: realQty}`,
  /// actualizando `lastStockTakeDate` y registrando diferencias reales.
  Future<int> applyStockTake({
    required String restaurantId,
    required Map<String, double> countedQuantities,
    required String userEmail,
    String? userId,
  }) async {
    final sent = {
      for (final id in countedQuantities.keys) id: stockCountDraft[id],
    };
    _isSavingStockCount = true;
    notifyListeners();
    try {
      final count = await _applyStockTake(
        restaurantId: restaurantId,
        countedQuantities: countedQuantities,
        userEmail: userEmail,
        userId: userId,
      );
      stockCountDraft.removeWhere((id, text) => sent[id] == text);
      return count;
    } finally {
      _isSavingStockCount = false;
      notifyListeners();
    }
  }

  Future<int> _applyStockTake({
    required String restaurantId,
    required Map<String, double> countedQuantities,
    required String userEmail,
    required String? userId,
  }) async {
    int updatedCount = 0;
    final now = Timestamp.now();

    for (final entry in countedQuantities.entries) {
      final item = _localItem(entry.key);
      if (item == null) continue;
      final realQty = entry.value < 0 ? 0.0 : entry.value;
      final diff = realQty - item.quantity;

      final updated = item.copyWith(
        quantity: realQty,
        lastStockTakeDate: now,
        lastUpdated: now,
      );
      await _saveChanges(
        item,
        updated,
        restaurantId,
        log: diff == 0
            ? null
            : _logEntry(
                'STOCK_TAKE',
                restaurantId,
                {
                  'productId': item.productId,
                  'productName': item.productName,
                  'diff': diff,
                  'final': realQty,
                },
                userEmail: userEmail,
                userId: userId,
              ),
      );
      updatedCount++;
    }

    return updatedCount;
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }
}
