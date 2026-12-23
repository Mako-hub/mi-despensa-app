import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/inventory/csv_import_screen.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/services/demo_seed_service.dart';
import 'package:mi_despensa_app/services/firebase_reporting_service.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/services/product_lookup_service.dart';
import 'package:mi_despensa_app/utils/default_locations.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/validators.dart';

class FakeAuthService implements AuthService {
  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _currentUser;
  bool emailVerified = true;
  int verificationEmailsSent = 0;

  void emitUser(AppUser? user) {
    _currentUser = user;
    _controller.add(user);
  }

  void dispose() {
    _controller.close();
  }

  @override
  bool get isCurrentUserEmailVerified => emailVerified;

  @override
  Future<void> sendEmailVerification() async {
    verificationEmailsSent++;
  }

  @override
  Future<bool> reloadAndCheckEmailVerified() async => emailVerified;

  @override
  Future<AppUser?> getCurrentUser() async => _currentUser;

  @override
  Stream<AppUser?> get onAuthStateChanged => _controller.stream;

  @override
  Future<AppUser> createUserWithEmailAndPassword(String email, String password,
      String name, UserRole role, List<String> assignedRestaurants) async {
    final user = AppUser(
      uid: 'uid-${email.hashCode}',
      email: email,
      name: name,
      role: role,
      assignedRestaurants: assignedRestaurants,
    );
    emitUser(user);
    return user;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<AppUser> signInWithEmailAndPassword(
      String email, String password) async {
    return _currentUser!;
  }

  @override
  Future<void> signOut() async {
    emitUser(null);
  }
}

class FakeFirestoreService implements FirestoreService {
  final Map<String, AppUser> users = {};
  final Map<String, Restaurant> restaurants = {};
  final Map<String, Product> products = {};
  final Map<String, Map<String, InventoryItem>> inventory = {};
  final Map<String, Map<String, InventoryLocation>> locations = {};
  final Map<String, Map<String, ProductCategory>> categories = {};
  final Map<String, Map<String, Supplier>> suppliers = {};
  final Map<String, List<TemperatureLog>> temperatureLogs = {};
  final Map<String, Map<String, CleaningTask>> cleaningTasks = {};
  final List<ActivityLogEntry> logs = [];

  @override
  Future<void> createUser(AppUser user) async {
    users[user.uid] = user;
  }

  @override
  Future<AppUser> getUser(String userId) async {
    final u = users[userId];
    if (u == null) throw Exception('User not found');
    return u;
  }

  @override
  Future<void> updateUser(AppUser user) async {
    users[user.uid] = user;
  }

  @override
  Future<void> deleteUser(String userId) async {
    users.remove(userId);
  }

  @override
  Future<List<AppUser>> getAllUsers() async => users.values.toList();

  @override
  Future<List<AppUser>> getUsersByRestaurant(String restaurantId) async {
    return users.values
        .where((u) => u.assignedRestaurants.contains(restaurantId))
        .toList();
  }

  @override
  Future<void> removeUserFromRestaurant(
      String userId, String restaurantId) async {
    final u = users[userId];
    if (u != null) {
      users[userId] = AppUser(
        uid: u.uid,
        email: u.email,
        name: u.name,
        role: u.role,
        assignedRestaurants:
            u.assignedRestaurants.where((id) => id != restaurantId).toList(),
      );
    }
    final r = restaurants[restaurantId];
    if (r != null) {
      final newRoles = Map<String, String>.from(r.userRoles)..remove(userId);
      restaurants[restaurantId] = r.copyWith(
        assignedUsers: r.assignedUsers.where((id) => id != userId).toList(),
        userRoles: newRoles,
      );
    }
  }

  @override
  Future<void> updateUserRoleInRestaurant(
      String userId, String restaurantId, UserRole newRole) async {
    final r = restaurants[restaurantId];
    if (r != null) {
      final newRoles = Map<String, String>.from(r.userRoles);
      newRoles[userId] = newRole.toString();
      restaurants[restaurantId] = r.copyWith(userRoles: newRoles);
    }
  }

  @override
  Future<void> createRestaurant(Restaurant restaurant) async {
    restaurants[restaurant.id] =
        restaurant.copyWith(locationsInitialized: true);
  }

  @override
  Future<Restaurant> getRestaurant(String restaurantId) async {
    final r = restaurants[restaurantId];
    if (r == null) throw Exception('Restaurant not found');
    return r;
  }

  @override
  Future<List<Restaurant>> getRestaurantsByUser(String userId) async {
    return restaurants.values
        .where((r) => r.assignedUsers.contains(userId))
        .toList();
  }

  @override
  Future<void> updateRestaurant(Restaurant restaurant) async {
    restaurants[restaurant.id] = restaurant;
  }

  @override
  Future<void> deleteRestaurant(String restaurantId) async {
    restaurants.remove(restaurantId);
    inventory.remove(restaurantId);
    locations.remove(restaurantId);
    categories.remove(restaurantId);
    for (final entry in users.entries.toList()) {
      final u = entry.value;
      if (u.assignedRestaurants.contains(restaurantId)) {
        users[entry.key] = AppUser(
          uid: u.uid,
          email: u.email,
          name: u.name,
          role: u.role,
          assignedRestaurants:
              u.assignedRestaurants.where((id) => id != restaurantId).toList(),
        );
      }
    }
  }

  @override
  Future<Restaurant?> getRestaurantByJoinCode(String joinCode) async {
    for (final r in restaurants.values) {
      if (r.joinCode.toUpperCase() == joinCode.toUpperCase()) return r;
    }
    return null;
  }

  @override
  Future<void> createProduct(Product product) async {
    products[product.id] = product;
  }

  @override
  Future<Product> getProduct(String productId) async {
    return products[productId]!;
  }

  @override
  Future<List<Product>> getAllProducts() async =>
      products.values.where((p) => !p.isArchived).toList();

  @override
  Future<List<Product>> getProductsByCategory(
      String categoryId, String restaurantId) async {
    return products.values
        .where((p) => p.categoryId == categoryId && !p.isArchived)
        .toList();
  }

  @override
  Future<void> createInventoryItem(
      InventoryItem item, String restaurantId) async {
    inventory.putIfAbsent(restaurantId, () => {})[item.id] = item;
  }

  @override
  Future<InventoryItem> getInventoryItem(
      String itemId, String restaurantId) async {
    return inventory[restaurantId]![itemId]!;
  }

  @override
  Future<List<InventoryItem>> getInventoryItemsByRestaurant(
      String restaurantId) async {
    return (inventory[restaurantId] ?? {}).values.toList();
  }

  @override
  Stream<List<InventoryItem>> watchInventoryItems(String restaurantId) {
    return Stream.value((inventory[restaurantId] ?? {}).values.toList());
  }

  @override
  Future<void> updateInventoryItem(
      InventoryItem item, String restaurantId) async {
    inventory.putIfAbsent(restaurantId, () => {})[item.id] = item;
  }

  @override
  Future<void> deleteInventoryItem(String itemId, String restaurantId) async {
    inventory[restaurantId]?.remove(itemId);
  }

  @override
  Future<List<InventoryLocation>> getLocations(String restaurantId) async {
    return (locations[restaurantId] ?? {}).values.toList();
  }

  @override
  Future<void> createLocation(InventoryLocation location) async {
    locations.putIfAbsent(location.restaurantId, () => {})[location.id] =
        location;
  }

  @override
  Future<void> updateLocation(InventoryLocation location) async {
    locations.putIfAbsent(location.restaurantId, () => {})[location.id] =
        location;
  }

  @override
  Future<void> deleteLocation(String locationId, String restaurantId) async {
    locations[restaurantId]?.remove(locationId);
  }

  @override
  Future<List<ProductCategory>> getAllCategories(String restaurantId) async {
    return (categories[restaurantId] ?? {}).values.toList();
  }

  @override
  Future<void> createCategory(ProductCategory category) async {
    categories.putIfAbsent(category.restaurantId!, () => {})[category.id] =
        category;
  }

  @override
  Future<void> deleteCategory(String categoryId, String restaurantId) async {
    categories[restaurantId]?.remove(categoryId);
  }

  @override
  Future<void> updateCategory(
      ProductCategory category, String restaurantId) async {
    categories.putIfAbsent(restaurantId, () => {})[category.id] = category;
  }

  @override
  Future<List<Supplier>> getSuppliers(String restaurantId) async {
    return (suppliers[restaurantId] ?? {}).values.toList();
  }

  @override
  Future<void> saveSupplier(Supplier supplier) async {
    suppliers.putIfAbsent(supplier.restaurantId, () => {})[supplier.id] =
        supplier;
  }

  @override
  Future<void> deleteSupplier(String supplierId, String restaurantId) async {
    suppliers[restaurantId]?.remove(supplierId);
  }

  @override
  Future<List<TemperatureLog>> getTemperatureLogs(String restaurantId,
      {int limit = 50}) async {
    return (temperatureLogs[restaurantId] ?? []).take(limit).toList();
  }

  @override
  Future<void> addTemperatureLog(TemperatureLog log) async {
    temperatureLogs.putIfAbsent(log.restaurantId, () => []).insert(0, log);
  }

  @override
  Future<List<CleaningTask>> getCleaningTasks(String restaurantId) async {
    return (cleaningTasks[restaurantId] ?? {}).values.toList();
  }

  @override
  Future<void> saveCleaningTask(CleaningTask task) async {
    cleaningTasks.putIfAbsent(task.restaurantId, () => {})[task.id] = task;
  }

  @override
  Future<void> deleteCleaningTask(String taskId, String restaurantId) async {
    cleaningTasks[restaurantId]?.remove(taskId);
  }

  @override
  Future<void> logActivity(ActivityLogEntry logEntry) async {
    logs.add(logEntry);
  }

  @override
  Future<List<ActivityLogEntry>> getActivityLogs({
    String? restaurantId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    return logs.where((l) {
      if (restaurantId != null && l.restaurantId != restaurantId) return false;
      final dt = l.timestamp.toDate();
      if (startDate != null && dt.isBefore(startDate)) return false;
      if (endDate != null && dt.isAfter(endDate)) return false;
      return true;
    }).toList();
  }

  @override
  Future<String> uploadImage(
    Uint8List imageBytes,
    String path, {
    String contentType = 'image/jpeg',
  }) async =>
      'https://example.com/$path';
}

InventoryItem _makeItem({
  required String id,
  required String name,
  required double qty,
  double minStock = 5,
  double? avgCost,
  double? lastPurchase,
  DateTime? expiry,
}) {
  return InventoryItem(
    id: id,
    productId: 'prod-$id',
    productName: name,
    productUnit: 'kg',
    quantity: qty,
    inventoryUnit: 'kg',
    minimumStockLevel: minStock,
    averageCostPrice: avgCost,
    lastPurchasePrice: lastPurchase,
    expiryDate: expiry != null ? Timestamp.fromDate(expiry) : null,
    onShoppingList: false,
    lastUpdated: Timestamp.now(),
  );
}

void main() {
  group('ProductLookupService & ExternalProduct', () {
    test('prioriza nombre en español y limpia categoría', () async {
      final mockClient = MockClient((request) async {
        expect(request.headers['User-Agent'], contains('MiDespensaApp'));
        return http.Response(
          json.encode({
            'status': 1,
            'product': {
              'product_name': 'Milk',
              'product_name_es': 'Leche Entera',
              'brands': 'La Serenísima, Mastellone',
              'image_front_url': 'https://img.example.com/leche.jpg',
              'categories_tags': ['es:lacteos-frescos'],
              'quantity': '1 L',
            },
          }),
          200,
        );
      });

      final service = ProductLookupService(client: mockClient);
      final result = await service.lookupByBarcode('7790742000105');

      expect(result, isNotNull);
      expect(result!.name, 'Leche Entera');
      expect(result.brand, 'La Serenísima');
      expect(result.imageUrl, 'https://img.example.com/leche.jpg');
      expect(result.category, 'lacteos frescos');
      expect(result.quantity, '1 L');
    });

    test('retorna null cuando el producto no existe (status 0)', () async {
      final mockClient = MockClient(
        (_) async => http.Response(json.encode({'status': 0}), 200),
      );
      final service = ProductLookupService(client: mockClient);
      expect(await service.lookupByBarcode('00000000'), isNull);
    });
  });

  group('AppConfigProvider - roles por restaurante y gestión de equipo', () {
    late FakeAuthService auth;
    late FakeFirestoreService firestore;
    late AppConfigProvider config;

    setUp(() {
      auth = FakeAuthService();
      firestore = FakeFirestoreService();
      config = AppConfigProvider(auth, firestore);
    });

    tearDown(() {
      config.dispose();
      auth.dispose();
    });

    test('usuario recién registrado (viewer) puede crear restaurante',
        () async {
      final newUser = AppUser(
        uid: 'u1',
        email: 'nuevo@test.com',
        name: 'Nuevo',
        role: UserRole.viewer,
        assignedRestaurants: [],
      );
      firestore.users['u1'] = newUser;
      auth.emitUser(newUser);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(config.currentUser?.uid, 'u1');
      expect(config.canCreateRestaurant, isTrue);
    });

    test('bloquea acceso hasta verificar correo y desbloquea al confirmar',
        () async {
      auth.emailVerified = false;
      final newUser = AppUser(
        uid: 'u-unverified',
        email: 'verify@test.com',
        name: 'Sin Verificar',
        role: UserRole.viewer,
        assignedRestaurants: [],
      );
      firestore.users['u-unverified'] = newUser;

      await config.syncAfterAuth(newUser);
      expect(config.currentUser?.uid, 'u-unverified');
      expect(config.isEmailVerified, isFalse);

      await config.resendVerificationEmail();
      expect(auth.verificationEmailsSent, 1);

      auth.emailVerified = true;
      final verified = await config.checkEmailVerified();
      expect(verified, isTrue);
      expect(config.isEmailVerified, isTrue);
    });

    test(
        'matriz de permisos por restaurante: viewer vs employee vs manager vs owner',
        () async {
      final res = Restaurant(
        id: 'r1',
        name: 'Resto 1',
        address: 'Calle 1',
        ownerId: 'u-owner',
        assignedUsers: ['u-owner', 'u-mgr', 'u-emp', 'u-view'],
        userRoles: {
          'u-owner': UserRole.owner.toString(),
          'u-mgr': UserRole.restaurantManager.toString(),
          'u-emp': UserRole.employee.toString(),
          'u-view': UserRole.viewer.toString(),
        },
        joinCode: 'JOIN01',
        locationsInitialized: true,
      );
      firestore.restaurants['r1'] = res;

      // Viewer
      auth.emitUser(AppUser(
          uid: 'u-view', role: UserRole.viewer, assignedRestaurants: ['r1']));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(config.canAdjustStock('r1'), isFalse);
      expect(config.canManageRestaurant('r1'), isFalse);
      expect(config.canManageStaff('r1'), isFalse);

      // Employee: ajusta stock pero NO administra catálogo ni personal
      auth.emitUser(AppUser(
          uid: 'u-emp',
          role: UserRole.viewer, // rol global distinto; vale el del restaurante
          assignedRestaurants: ['r1']));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(config.canAdjustStock('r1'), isTrue);
      expect(config.canManageRestaurant('r1'), isFalse);
      expect(config.canManageStaff('r1'), isFalse);

      // Restaurant Manager: ajusta stock y administra productos/zonas, NO personal
      auth.emitUser(AppUser(
          uid: 'u-mgr', role: UserRole.viewer, assignedRestaurants: ['r1']));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(config.canAdjustStock('r1'), isTrue);
      expect(config.canManageRestaurant('r1'), isTrue);
      expect(config.canManageStaff('r1'), isFalse);

      // Owner: todos los permisos
      auth.emitUser(AppUser(
          uid: 'u-owner', role: UserRole.owner, assignedRestaurants: ['r1']));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(config.canAdjustStock('r1'), isTrue);
      expect(config.canManageRestaurant('r1'), isTrue);
      expect(config.canManageStaff('r1'), isTrue);
    });

    test('revocar usuario lo quita solo del restaurante sin borrar su cuenta',
        () async {
      final owner = AppUser(
          uid: 'u-owner',
          email: 'owner@test.com',
          role: UserRole.owner,
          assignedRestaurants: ['r1']);
      final worker = AppUser(
          uid: 'u-worker',
          email: 'worker@test.com',
          role: UserRole.employee,
          assignedRestaurants: ['r1', 'r2']);
      firestore.users['u-owner'] = owner;
      firestore.users['u-worker'] = worker;
      firestore.restaurants['r1'] = Restaurant(
        id: 'r1',
        name: 'Resto 1',
        address: 'Dir 1',
        ownerId: 'u-owner',
        assignedUsers: ['u-owner', 'u-worker'],
        userRoles: {
          'u-owner': UserRole.owner.toString(),
          'u-worker': UserRole.employee.toString(),
        },
        joinCode: 'CODE11',
      );

      auth.emitUser(owner);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      await config.removeUserFromRestaurant('u-worker', 'r1');

      // La cuenta del trabajador sigue existiendo y conserva 'r2'
      expect(firestore.users.containsKey('u-worker'), isTrue);
      expect(firestore.users['u-worker']!.assignedRestaurants, ['r2']);
      // Ya no figura en el restaurante r1
      expect(firestore.restaurants['r1']!.assignedUsers.contains('u-worker'),
          isFalse);
      expect(firestore.restaurants['r1']!.userRoles.containsKey('u-worker'),
          isFalse);
    });

    test('joinRestaurantByCode preserva locationsInitialized y agrega miembro',
        () async {
      final user = AppUser(
          uid: 'u2',
          email: 'u2@test.com',
          role: UserRole.viewer,
          assignedRestaurants: []);
      firestore.users['u2'] = user;
      firestore.restaurants['r1'] = Restaurant(
        id: 'r1',
        name: 'Resto 1',
        address: 'Dir 1',
        ownerId: 'u-owner',
        assignedUsers: ['u-owner'],
        userRoles: {'u-owner': UserRole.owner.toString()},
        joinCode: 'XYZ999',
        locationsInitialized: true,
      );

      auth.emitUser(user);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      await config.joinRestaurantByCode('xyz999');

      expect(config.selectedRestaurant?.id, 'r1');
      expect(config.selectedRestaurant?.locationsInitialized, isTrue);
      expect(firestore.restaurants['r1']!.assignedUsers, contains('u2'));
    });

    test(
        'deleteSelectedRestaurant limpia restaurante y selecciona el siguiente',
        () async {
      final owner = AppUser(
          uid: 'u-owner',
          email: 'owner@test.com',
          role: UserRole.owner,
          assignedRestaurants: ['r1', 'r2']);
      firestore.users['u-owner'] = owner;
      firestore.restaurants['r1'] = Restaurant(
        id: 'r1',
        name: 'R1',
        address: 'D1',
        ownerId: 'u-owner',
        assignedUsers: ['u-owner'],
        userRoles: {'u-owner': UserRole.owner.toString()},
        joinCode: 'AAA111',
      );
      firestore.restaurants['r2'] = Restaurant(
        id: 'r2',
        name: 'R2',
        address: 'D2',
        ownerId: 'u-owner',
        assignedUsers: ['u-owner'],
        userRoles: {'u-owner': UserRole.owner.toString()},
        joinCode: 'BBB222',
      );

      auth.emitUser(owner);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(config.selectedRestaurant?.id, 'r1');

      await config.deleteSelectedRestaurant();

      expect(firestore.restaurants.containsKey('r1'), isFalse);
      expect(config.selectedRestaurant?.id, 'r2');
      expect(config.currentUser?.assignedRestaurants, ['r2']);
    });
  });

  group('InventoryManagementProvider', () {
    late FakeFirestoreService firestore;
    late InventoryManagementProvider provider;

    setUp(() {
      firestore = FakeFirestoreService();
      provider = InventoryManagementProvider(firestore);
    });

    test('crea, actualiza stock y elimina ítem registrando auditoría con email',
        () async {
      final item = _makeItem(id: 'i1', name: 'Tomate', qty: 10, minStock: 4);

      await provider.addInventoryItem(
        item,
        'r1',
        userEmail: 'chef@test.com',
        userId: 'u-chef',
      );
      expect(provider.inventoryItems.length, 1);
      expect(firestore.logs.last.eventType, 'ITEM_CREATED');
      expect(firestore.logs.last.userEmail, 'chef@test.com');

      await provider.updateInventoryQuantity(
        'i1',
        'r1',
        7,
        'chef@test.com',
        userId: 'u-chef',
      );
      expect(provider.inventoryItems.first.quantity, 7);
      expect(firestore.logs.last.eventType, 'STOCK_CHANGE');
      expect(firestore.logs.last.details['diff'], -3);

      await provider.deleteInventoryItem(
        'i1',
        'r1',
        userEmail: 'chef@test.com',
        userId: 'u-chef',
      );
      expect(provider.inventoryItems, isEmpty);
      expect(firestore.logs.last.eventType, 'ITEM_DELETED');
      expect(firestore.logs.last.userEmail, 'chef@test.com');
    });

    test('seedDefaultLocations crea las 5 sugeridas sin duplicar existentes',
        () async {
      await provider.addLocation('heladera', 'r1', null);
      final added = await provider.seedDefaultLocations('r1');
      expect(added, kDefaultLocationNames.length - 1);
      expect(provider.locations.length, kDefaultLocationNames.length);
    });
  });

  group('FirebaseReportingService', () {
    late FakeFirestoreService firestore;
    late FirebaseReportingService reporting;

    setUp(() {
      firestore = FakeFirestoreService();
      reporting = FirebaseReportingService(firestore);
    });

    test('valoración calcula total, cuenta sin precio y ordena descendente',
        () async {
      await firestore.createInventoryItem(
        _makeItem(id: '1', name: 'Carne', qty: 10, avgCost: 50),
        'r1',
      );
      await firestore.createInventoryItem(
        _makeItem(id: '2', name: 'Sal', qty: 5, lastPurchase: 4),
        'r1',
      );
      await firestore.createInventoryItem(
        _makeItem(id: '3', name: 'Agua', qty: 20), // sin precio
        'r1',
      );

      final report = await reporting.generateInventoryValuationReport(
        'r1',
        DateTime.now(),
        DateTime.now(),
      );

      expect(report['totalValue'], 520.0);
      expect(report['itemCount'], 2);
      expect(report['unvaluedCount'], 1);
      final items = report['items'] as List<InventoryItem>;
      expect(items.first.productName, 'Carne');
    });

    test('stock bajo filtra y ordena por mayor déficit', () async {
      await firestore.createInventoryItem(
        _makeItem(id: '1', name: 'Harina', qty: 2, minStock: 10), // déficit 8
        'r1',
      );
      await firestore.createInventoryItem(
        _makeItem(id: '2', name: 'Azúcar', qty: 1, minStock: 3), // déficit 2
        'r1',
      );
      await firestore.createInventoryItem(
        _makeItem(id: '3', name: 'Arroz', qty: 10, minStock: 5), // ok
        'r1',
      );

      final low = await reporting.generateLowStockReport('r1');
      expect(low.length, 2);
      expect(low.first.productName, 'Harina');
      expect(low.last.productName, 'Azúcar');
    });

    test('reporte de vencimientos ordena de más urgente a menos urgente',
        () async {
      final now = DateTime.now();
      await firestore.createInventoryItem(
        _makeItem(
            id: '1',
            name: 'Leche',
            qty: 4,
            expiry: now.add(const Duration(days: 5))),
        'r1',
      );
      await firestore.createInventoryItem(
        _makeItem(
            id: '2',
            name: 'Yogur',
            qty: 2,
            expiry: now.subtract(const Duration(days: 2))),
        'r1',
      );
      await firestore.createInventoryItem(
        _makeItem(
            id: '3',
            name: 'Conserva',
            qty: 6,
            expiry: now.add(const Duration(days: 90))),
        'r1',
      );
      await firestore.createInventoryItem(
        _makeItem(id: '4', name: 'Sal', qty: 5),
        'r1',
      );

      final expiring = await reporting.generateExpiryReport('r1', 15);
      expect(expiring.length, 2);
      expect(expiring.first.productName, 'Yogur');
      expect(expiring.last.productName, 'Leche');
    });
  });

  group('Operaciones Gastronómicas Avanzadas (Hotel & Restaurante)', () {
    late FakeFirestoreService firestore;
    late InventoryManagementProvider provider;

    setUp(() {
      firestore = FakeFirestoreService();
      provider = InventoryManagementProvider(firestore);
    });

    test(
        'recepción de compra aplica factor de conversión y costo promedio ponderado',
        () async {
      final item = InventoryItem(
        id: 'i-box',
        productId: 'p-box',
        productName: 'Botella Aceite',
        productUnit: 'u',
        quantity: 10,
        inventoryUnit: 'u',
        conversionFactorToProductUnit: 12, // 1 caja = 12 unidades
        minimumStockLevel: 5,
        averageCostPrice: 100, // 10 * 100 = 1000
        onShoppingList: true,
        quantityToBuy: 2, // 2 cajas = 24 unidades
        lastUpdated: Timestamp.now(),
      );
      await provider.addInventoryItem(item, 'r1', userEmail: 'dep@test.com');

      // Recibe 1 caja a $2400 ($200 c/unidad) -> 12 u nuevas -> total 22 u
      await provider.receivePurchaseItem(
        item: item,
        restaurantId: 'r1',
        receivedOrderQty: 1,
        unitPurchasePrice: 2400,
        clearFromShoppingList: false,
        userEmail: 'dep@test.com',
      );

      final updated = provider.inventoryItems.first;
      expect(updated.quantity, 22.0);
      expect(updated.lastPurchasePrice, 200.0);
      expect(updated.averageCostPrice, closeTo((1000 + 2400) / 22, 0.01));
      expect(updated.onShoppingList, isTrue);
      expect(updated.quantityToBuy, 1.0);
    });

    test('merma/rotura descuenta stock y registra pérdida estimada', () async {
      final item = _makeItem(id: 'i-w', name: 'Salmón', qty: 5, avgCost: 20000);
      await provider.addInventoryItem(item, 'r1', userEmail: 'chef@test.com');

      await provider.recordWasteOrBreakage(
        item: item,
        restaurantId: 'r1',
        lostQuantity: 1.5,
        reason: 'Vencido',
        userEmail: 'chef@test.com',
      );

      expect(provider.inventoryItems.first.quantity, 3.5);
      expect(firestore.logs.last.eventType, 'WASTE_OR_BREAKAGE');
      expect(firestore.logs.last.details['estimatedLoss'], 30000.0);
    });

    test('HACCP detecta temperatura fuera de rango y actualiza ubicación',
        () async {
      final fridge = await provider.addLocation(
        'Heladera Lácteos',
        'r1',
        null,
        isColdStorage: true,
        minTempCelsius: 0,
        maxTempCelsius: 4,
      );

      final okLog = await provider.recordTemperature(
        location: fridge,
        temperatureCelsius: 2.5,
        recordedBy: 'Juan',
      );
      expect(okLog.isInRange, isTrue);

      final alertLog = await provider.recordTemperature(
        location: fridge,
        temperatureCelsius: 8.2,
        recordedBy: 'Juan',
      );
      expect(alertLog.isInRange, isFalse);
      expect(provider.locations.first.lastTempCelsius, 8.2);
    });

    test('checklist de limpieza siembra sugeridas y marca cumplimiento diario',
        () async {
      final added = await provider.seedDefaultCleaningTasks('r1');
      expect(added, HospitalityPresets.defaultCleaningTasks.length);
      expect(provider.cleaningTasks.first.isCompletedToday, isFalse);

      await provider.completeCleaningTask(
          provider.cleaningTasks.first, 'María (Limpieza)');
      expect(provider.cleaningTasks.first.isCompletedToday, isTrue);
      expect(provider.cleaningTasks.first.lastCompletedBy, 'María (Limpieza)');
    });

    test(
        'conteo físico (stock-take) actualiza lastStockTakeDate y loguea diferencias',
        () async {
      final i1 = _makeItem(id: 's1', name: 'Harina', qty: 10);
      final i2 = _makeItem(id: 's2', name: 'Azúcar', qty: 5);
      await provider.addInventoryItem(i1, 'r1');
      await provider.addInventoryItem(i2, 'r1');

      final count = await provider.applyStockTake(
        restaurantId: 'r1',
        countedQuantities: {'s1': 8, 's2': 5},
        userEmail: 'sous@test.com',
      );

      expect(count, 2);
      expect(provider.inventoryItems.first.quantity, 8);
      expect(provider.inventoryItems.first.lastStockTakeDate, isNotNull);
      final takeLogs =
          firestore.logs.where((l) => l.eventType == 'STOCK_TAKE').toList();
      expect(takeLogs.length, 1); // Solo loguea los que tuvieron diferencia
      expect(takeLogs.first.details['diff'], -2.0);
    });

    test('CsvInventoryParser parsea plantilla de ejemplo correctamente', () {
      final parsed =
          CsvInventoryParser.parse(CsvInventoryParser.sampleTemplate);
      expect(parsed.length, 3);
      expect(parsed[0].name, 'Harina 0000');
      expect(parsed[0].itemType, ItemType.consumable);
      expect(parsed[1].itemType, ItemType.utensil);
      expect(parsed[1].subLocation, 'Bajo mesada 1');
      expect(parsed[2].itemType, ItemType.cleaning);
    });

    test('AppStrings cubre ES, EN, DE, IT y FR con integridad total', () {
      expect(AppStrings.supportedCodes,
          containsAll(['es', 'en', 'de', 'it', 'fr']));
      final esMap = AppStrings.mapFor('es');
      final baseKeys = esMap.keys.toSet();
      expect(baseKeys.length, greaterThan(300));

      final placeholderRegex = RegExp(r'\{([a-zA-Z0-9_]+)\}');
      // Términos legítimamente idénticos al español en ciertos idiomas.
      const allowedShared = {
        'app_name',
        'version_footer',
        'pdf_col_temp',
        'pdf_not_available',
        'bottle_3_4',
        'bottle_1_4',
        'or_separator',
        'no',
        'general',
        'error_with_detail',
        'mode_manual',
        'loc_freezer',
        'stock_prefix',
        'staff_fallback',
        'brand_label',
        'equip_available',
        'filter_type',
        'full_inventory_title',
        'nav_inventory',
        'pdf_col_event',
        'pdf_col_unit_cost',
        'pdf_haccp_btn',
        'reason_label',
        'status_operational',
        'system_stock_line',
        'temperature_celsius_label',
        'temperature_modal_title',
        'theme_system',
        'pdf_col_deficit',
        'status_in_stock',
        'pdf_system_user',
        'menus_dinner',
      };

      for (final code in AppStrings.supportedCodes) {
        final langMap = AppStrings.mapFor(code);
        expect(langMap.keys.toSet(), baseKeys, reason: 'Claves en $code');

        var identicalCount = 0;
        for (final key in baseKeys) {
          final val = langMap[key]!;
          expect(val.trim().isNotEmpty, isTrue, reason: '$code.$key vacío');

          final esPlaceholders = placeholderRegex
              .allMatches(esMap[key]!)
              .map((m) => m.group(1)!)
              .toSet();
          final langPlaceholders =
              placeholderRegex.allMatches(val).map((m) => m.group(1)!).toSet();
          expect(langPlaceholders, esPlaceholders,
              reason: 'Placeholders distintos en $code.$key');

          if (esMap[key]!.contains('|')) {
            expect(val.split('|').length, 2,
                reason: 'Falta variante singular|plural en $code.$key');
          }

          if (code != 'es' &&
              val == esMap[key] &&
              !allowedShared.contains(key)) {
            identicalCount++;
          }
        }
        expect(identicalCount, 0,
            reason: 'Quedaron claves copiadas del español en $code');
      }

      expect(AppStrings.translatePlural('en', 'items_singular_plural', 1),
          '1 item');
      expect(AppStrings.translatePlural('en', 'items_singular_plural', 4),
          '4 items');
      expect(AppStrings.translatePlural('fr', 'items_singular_plural', 2),
          '2 articles');
      expect(AppStrings.translate('de', 'login_title'), 'Anmelden');
      expect(AppStrings.translate('it', 'logout'), 'Disconnetti');
      expect(AppStrings.translate('fr', 'sign_in'), 'Se connecter');
    });

    test('FormValidators y HospitalityPresets responden en los 5 idiomas', () {
      for (final code in AppStrings.supportedCodes) {
        final err = FormValidators.validateEmail('', lang: code);
        expect(err, isNotNull);
        if (code != 'es') {
          expect(err, isNot(FormValidators.validateEmail('', lang: 'es')));
        }
        final typeLabel =
            HospitalityPresets.itemTypeLabel(ItemType.equipment, code);
        expect(typeLabel.isNotEmpty, isTrue);
        final station =
            HospitalityPresets.stationLabel('Cocina caliente', code);
        expect(station.isNotEmpty, isTrue);
        final tasks = HospitalityPresets.localizedCleaningTasks(code);
        expect(tasks.length, 5);
      }
    });

    test(
        'DemoSeedService puebla restaurante demo completo con todos los módulos',
        () async {
      final auth = FakeAuthService();
      final config = AppConfigProvider(auth, firestore);
      final catalog = ProductCatalogProvider(firestore);
      final user = AppUser(
        uid: 'u-demo',
        email: 'demo@makotech.ch',
        name: 'Demo Owner',
        role: UserRole.viewer,
        assignedRestaurants: [],
      );
      firestore.users['u-demo'] = user;
      await config.syncAfterAuth(user);

      final demoRes = await DemoSeedService.createDemoRestaurant(
        appConfig: config,
        firestore: firestore,
        inventory: provider,
        catalog: catalog,
      );

      expect(demoRes.name, contains('Demo'));
      expect(provider.inventoryItems.length, 9);
      expect(
        provider.inventoryItems.map((i) => i.itemType).toSet(),
        containsAll(ItemType.values),
      );
      expect(provider.suppliers.length, 3);
      expect(catalog.categories.length, 5);
      expect(provider.cleaningTasks.isNotEmpty, isTrue);
      expect(provider.temperatureLogs.isNotEmpty, isTrue);

      config.dispose();
      auth.dispose();
    });
  });
}
