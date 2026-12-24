import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';

/// Siembra un restaurante de ejemplo realista (hotel/bistró) para que
/// cualquier persona pueda evaluar todas las pantallas en menos de 10 segundos.
class DemoSeedService {
  static Future<Restaurant> createDemoRestaurant({
    required AppConfigProvider appConfig,
    required FirestoreService firestore,
    required InventoryManagementProvider inventory,
    required ProductCatalogProvider catalog,
  }) async {
    final user = appConfig.currentUser;
    if (user == null) {
      throw Exception('Debes iniciar sesión primero.');
    }

    final joinCode = await appConfig.generateGlobalUniqueToken();
    final resId = const Uuid().v4();
    final demoRes = Restaurant(
      id: resId,
      name: 'Bistró Alpino (Demo)',
      address: 'Bahnhofstrasse 42 · Demo',
      phoneNumber: '+41 44 555 01 23',
      managerNotes: 'Establecimiento de demostración con datos realistas.',
      ownerId: user.uid,
      assignedUsers: [user.uid],
      userRoles: {user.uid: UserRole.owner.toString()},
      joinCode: joinCode,
      locationsInitialized: true,
    );

    await firestore.createRestaurant(demoRes);

    final updatedUser = AppUser(
      uid: user.uid,
      email: user.email,
      name: user.name,
      role: user.role,
      assignedRestaurants: [...user.assignedRestaurants, demoRes.id],
    );
    await appConfig.updateUserProfile(updatedUser);
    await appConfig.setSelectedRestaurant(demoRes);

    await populateDemoData(
      restaurantId: demoRes.id,
      user: updatedUser,
      firestore: firestore,
      inventory: inventory,
      catalog: catalog,
    );

    return demoRes;
  }

  static Future<int> populateDemoData({
    required String restaurantId,
    required AppUser? user,
    required FirestoreService firestore,
    required InventoryManagementProvider inventory,
    required ProductCatalogProvider catalog,
  }) async {
    await Future.wait([
      inventory.loadLocationsForRestaurant(restaurantId),
      catalog.loadCategories(restaurantId),
      inventory.loadSuppliers(restaurantId),
    ]);

    if (inventory.locations.isEmpty) {
      await inventory.seedDefaultLocations(restaurantId);
    }

    String? findLoc(String keyword) {
      for (final l in inventory.locations) {
        if (l.name.toLowerCase().contains(keyword)) return l.id;
      }
      return inventory.locations.isNotEmpty
          ? inventory.locations.first.id
          : null;
    }

    final heladeraId = findLoc('heladera');
    final depositoId = findLoc('dep');
    final barraId = findLoc('barra');
    final cocinaId = findLoc('cocina');

    // 1. Categorías
    Future<String> ensureCat(String name) async {
      for (final c in catalog.categories) {
        if (c.name.toLowerCase() == name.toLowerCase()) return c.id;
      }
      final created = await catalog.addCategory(
        name,
        restaurantId,
        null,
        userEmail: user?.email,
        userId: user?.uid,
      );
      return created.id;
    }

    final catFrescos = await ensureCat('Frescos y Lácteos');
    final catSecos = await ensureCat('Secos y Despensa');
    final catBarra = await ensureCat('Barra y Bebidas');
    final catBateria = await ensureCat('Ollas y Equipos');
    final catLimpieza = await ensureCat('Químicos y Limpieza');

    // 2. Proveedores
    Future<String> ensureSup(String name, String rubro, String phone) async {
      for (final s in inventory.suppliers) {
        if (s.name.toLowerCase() == name.toLowerCase()) return s.id;
      }
      final s = await inventory.saveSupplier(Supplier(
        id: const Uuid().v4(),
        name: name,
        category: rubro,
        phone: phone,
        restaurantId: restaurantId,
      ));
      return s.id;
    }

    final supAlpina = await ensureSup(
        'Distribuidora Alpina', 'Alimentos y Frescos', '+41 44 500 10 20');
    final supBazar = await ensureSup(
        'Bazar Gastronómico Pro', 'Equipamiento', '+41 44 500 30 40');
    final supQuim = await ensureSup(
        'Química Higiénica', 'Limpieza HACCP', '+41 44 500 50 60');

    // 3. Artículos realistas para cada puesto del restaurante/hotel
    final now = DateTime.now();
    final samples = <InventoryItem>[
      InventoryItem(
        id: const Uuid().v4(),
        productId: const Uuid().v4(),
        productName: 'Manteca sin sal',
        productUnit: 'kg',
        quantity: 2,
        inventoryUnit: 'kg',
        minimumStockLevel: 5,
        averageCostPrice: 12.5,
        lastPurchasePrice: 12.5,
        expiryDate: Timestamp.fromDate(now.add(const Duration(days: 12))),
        locationId: heladeraId,
        subLocation: 'Estante 2 · Izquierda',
        station: 'Pastelería',
        categoryId: catFrescos,
        supplierId: supAlpina,
        itemType: ItemType.consumable,
        technicalNotes: 'Alérgenos: leche',
        onShoppingList: true,
        quantityToBuy: 4,
        lastUpdated: Timestamp.now(),
      ),
      InventoryItem(
        id: const Uuid().v4(),
        productId: const Uuid().v4(),
        productName: 'Salmón fresco entero',
        productUnit: 'kg',
        quantity: 3.5,
        inventoryUnit: 'kg',
        minimumStockLevel: 3,
        averageCostPrice: 28,
        lastPurchasePrice: 28,
        expiryDate: Timestamp.fromDate(now.add(const Duration(days: 2))),
        locationId: heladeraId,
        subLocation: 'Cajón pescados · Abajo',
        station: 'Cocina caliente',
        categoryId: catFrescos,
        supplierId: supAlpina,
        itemType: ItemType.consumable,
        technicalNotes: 'Alérgenos: pescado · Mantener entre 0 °C y 2 °C',
        onShoppingList: false,
        lastUpdated: Timestamp.now(),
      ),
      InventoryItem(
        id: const Uuid().v4(),
        productId: const Uuid().v4(),
        productName: 'Burrata artesanal',
        productUnit: 'u',
        quantity: 0,
        inventoryUnit: 'u',
        minimumStockLevel: 8,
        averageCostPrice: 4.2,
        locationId: heladeraId,
        subLocation: 'Estante 1 · Frío rápido',
        station: 'Cuarto frío',
        categoryId: catFrescos,
        supplierId: supAlpina,
        itemType: ItemType.consumable,
        isOutOfService86: true,
        onShoppingList: true,
        quantityToBuy: 12,
        lastUpdated: Timestamp.now(),
      ),
      InventoryItem(
        id: const Uuid().v4(),
        productId: const Uuid().v4(),
        productName: 'Aceite de oliva virgen extra',
        productUnit: 'Botellas',
        quantity: 6,
        inventoryUnit: 'Botellas',
        conversionFactorToProductUnit: 6,
        minimumStockLevel: 8,
        averageCostPrice: 14,
        lastPurchasePrice: 14,
        locationId: depositoId,
        subLocation: 'Rack A · Nivel 2',
        station: 'Cocina caliente',
        categoryId: catSecos,
        supplierId: supAlpina,
        itemType: ItemType.consumable,
        onShoppingList: true,
        quantityToBuy: 2,
        lastUpdated: Timestamp.now(),
      ),
      InventoryItem(
        id: const Uuid().v4(),
        productId: const Uuid().v4(),
        productName: 'Gin London Dry 700ml',
        productUnit: 'Botellas',
        quantity: 2.5,
        inventoryUnit: 'Botellas',
        minimumStockLevel: 3,
        averageCostPrice: 24,
        locationId: barraId,
        subLocation: 'Estante superior · Destilados',
        station: 'Barra / Café',
        categoryId: catBarra,
        supplierId: supAlpina,
        itemType: ItemType.consumable,
        onShoppingList: false,
        lastUpdated: Timestamp.now(),
      ),
      InventoryItem(
        id: const Uuid().v4(),
        productId: const Uuid().v4(),
        productName: 'Olla Acero Inox 20L',
        productUnit: 'u',
        quantity: 4,
        inventoryUnit: 'u',
        minimumStockLevel: 2,
        averageCostPrice: 95,
        locationId: cocinaId,
        subLocation: 'Bajo mesada 1 · Fuegos',
        station: 'Cocina caliente',
        categoryId: catBateria,
        supplierId: supBazar,
        itemType: ItemType.utensil,
        equipmentStatus: EquipmentStatus.available,
        technicalNotes:
            'Apta inducción · Guardar boca abajo tras lavar en bacha',
        onShoppingList: false,
        lastUpdated: Timestamp.now(),
      ),
      InventoryItem(
        id: const Uuid().v4(),
        productId: const Uuid().v4(),
        productName: 'Placas GN 1/1 Profundas',
        productUnit: 'u',
        quantity: 12,
        inventoryUnit: 'u',
        minimumStockLevel: 6,
        averageCostPrice: 22,
        locationId: cocinaId,
        subLocation: 'Rack lateral B · Nivel 2',
        station: 'Banquetes / Eventos',
        categoryId: catBateria,
        supplierId: supBazar,
        itemType: ItemType.utensil,
        equipmentStatus: EquipmentStatus.inUse,
        technicalNotes: 'Prestadas parcialmente a sector Banquetes',
        onShoppingList: false,
        lastUpdated: Timestamp.now(),
      ),
      InventoryItem(
        id: const Uuid().v4(),
        productId: const Uuid().v4(),
        productName: 'Termocirculador Roner Pro',
        productUnit: 'u',
        quantity: 1,
        inventoryUnit: 'u',
        minimumStockLevel: 1,
        averageCostPrice: 680,
        locationId: cocinaId,
        subLocation: 'Armario técnico · Estante 1',
        station: 'Cocina caliente',
        categoryId: catBateria,
        supplierId: supBazar,
        itemType: ItemType.equipment,
        equipmentStatus: EquipmentStatus.maintenance,
        technicalNotes: 'Falla reportada: revisar calibración de sonda térmica',
        onShoppingList: false,
        lastUpdated: Timestamp.now(),
      ),
      InventoryItem(
        id: const Uuid().v4(),
        productId: const Uuid().v4(),
        productName: 'Desengrasante Alcalino 5L',
        productUnit: 'Bidones',
        quantity: 1,
        inventoryUnit: 'Bidones',
        minimumStockLevel: 3,
        averageCostPrice: 18,
        locationId: depositoId,
        subLocation: 'Estante químicos · Nivel inferior',
        station: 'Limpieza / Bacha',
        categoryId: catLimpieza,
        supplierId: supQuim,
        itemType: ItemType.cleaning,
        technicalNotes:
            'Diluir 50 ml en 10 L de agua · Usar guantes · NO mezclar con cloro',
        onShoppingList: true,
        quantityToBuy: 3,
        lastUpdated: Timestamp.now(),
      ),
    ];

    for (final item in samples) {
      await firestore.createProduct(
          Product(
            id: item.productId,
            name: item.productName,
            categoryId: item.categoryId,
            supplierId: item.supplierId,
            unit: item.inventoryUnit,
            isArchived: false,
          ),
          restaurantId);
      await inventory.addInventoryItem(
        item,
        restaurantId,
        userEmail: user?.email,
        userId: user?.uid,
      );
    }

    // 4. Checklist de limpieza + mediciones HACCP iniciales
    await inventory.seedDefaultCleaningTasks(restaurantId);
    if (inventory.cleaningTasks.isNotEmpty) {
      await inventory.completeCleaningTask(
        inventory.cleaningTasks.first,
        user?.name ?? 'Equipo Limpieza',
      );
    }

    final coldLocs = inventory.locations.where((l) => l.isColdStorage).toList();
    for (final cold in coldLocs) {
      final sampleTemp =
          cold.name.toLowerCase().contains('freezer') ? -19.4 : 2.8;
      await inventory.recordTemperature(
        location: cold,
        temperatureCelsius: sampleTemp,
        recordedBy: user?.name ?? 'Chef Demo',
      );
    }

    return samples.length;
  }
}
