import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/item_group.dart';

abstract class FirestoreService {
  // Operaciones CRUD para usuarios
  Future<void> createUser(AppUser user);
  Future<AppUser> getUser(String userId);
  Future<void> updateUser(AppUser user);
  Future<void> deleteUser(String userId);
  Future<List<AppUser>> getAllUsers();

  /// Equipo del local, a partir de sus fichas en `members`.
  Future<List<AppUser>> getRestaurantMembers(Restaurant restaurant);
  Future<void> removeUserFromRestaurant(String userId, String restaurantId);
  Future<void> updateUserRoleInRestaurant(
      String userId, String restaurantId, UserRole newRole);

  // Operaciones CRUD para restaurantes
  Future<void> createRestaurant(Restaurant restaurant);
  Future<Restaurant> getRestaurant(String restaurantId);
  Future<List<Restaurant>> getRestaurantsByUser(String userId);

  /// Actualiza solo los datos descriptivos; nunca miembros, roles ni código.
  Future<void> updateRestaurantDetails(Restaurant restaurant);
  Future<void> deleteRestaurant(Restaurant restaurant);
  Future<String?> getRestaurantIdByJoinCode(String joinCode);
  Future<void> joinRestaurant(
      AppUser user, String restaurantId, String joinCode);
  Future<void> replaceJoinCode(Restaurant restaurant, String newCode);

  /// Mantiene la ficha de [user] y, si [canManageStaff], registra el código de
  /// locales creados antes de que existiera `joinCodes`.
  Future<void> syncRestaurantAccess(
    AppUser user,
    Restaurant restaurant, {
    required bool canManageStaff,
  });

  // Operaciones CRUD para productos
  Future<void> createProduct(Product product, String restaurantId);
  Future<Product?> getProduct(String productId, String restaurantId);
  Future<List<Product>> getAllProducts(String restaurantId);
  Future<List<Product>> getProductsByCategory(
      String categoryId, String restaurantId);

  // Operaciones CRUD para items de inventario
  /// [log] se guarda en la misma operación que el cambio: o quedan los dos o
  /// ninguno, también al sincronizar después de estar sin conexión. [product]
  /// es su ficha de catálogo, si hay que crearla junto con el artículo.
  Future<void> createInventoryItem(InventoryItem item, String restaurantId,
      {ActivityLogEntry? log, Product? product});
  Future<InventoryItem> getInventoryItem(String itemId, String restaurantId);

  /// Con [fromServer] falla si no hay conexión, en vez de devolver lo que haya
  /// quedado guardado en el equipo. Los precios se piden solo con [withCosts]:
  /// el servidor los niega a quien no administra el local.
  Future<List<InventoryItem>> getInventoryItemsByRestaurant(String restaurantId,
      {bool fromServer = false, bool withCosts = true});
  Stream<List<InventoryItem>> watchInventoryItems(String restaurantId,
      {bool withCosts = true});

  /// Escribe solo [changes]. [quantityDelta] suma o resta sobre el stock que
  /// tenga el servidor, así dos ajustes simultáneos no se pisan.
  Future<void> patchInventoryItem(
    String itemId,
    String restaurantId,
    Map<String, dynamic> changes, {
    double quantityDelta = 0,
    ActivityLogEntry? log,
  });
  Future<void> deleteInventoryItem(String itemId, String restaurantId,
      {ActivityLogEntry? log});

  /// Pone los ítems en Compras con la cantidad indicada, sin tocar su stock.
  Future<void> setShoppingQuantities(
      String restaurantId, Map<String, double> quantityByItemId);

  /// Cuántos ítems tienen [id] en el dato [group], según el servidor.
  Future<int> countInventoryItems(
      String restaurantId, ItemGroup group, String id);

  /// Pasa a [to] los ítems que tienen [from] en el dato [group], sin tocar el
  /// resto de la ficha. Devuelve cuántos eran.
  Future<int> moveInventoryItems(
      String restaurantId, ItemGroup group, String from, String to);

  // Operaciones para ubicaciones
  Future<List<InventoryLocation>> getLocations(String restaurantId,
      {bool fromServer = false});
  Future<void> createLocation(InventoryLocation location);

  /// Guarda la ficha sin tocar la última temperatura medida.
  Future<void> updateLocation(InventoryLocation location);
  Future<void> deleteLocation(String locationId, String restaurantId);

  // Operaciones para categorías
  Future<List<ProductCategory>> getAllCategories(String restaurantId,
      {bool fromServer = false});
  Future<void> createCategory(ProductCategory category);
  Future<void> deleteCategory(String categoryId, String restaurantId);
  Future<void> updateCategory(ProductCategory category, String restaurantId);

  // Operaciones para proveedores
  Future<List<Supplier>> getSuppliers(String restaurantId);
  Future<void> saveSupplier(Supplier supplier);
  Future<void> deleteSupplier(String supplierId, String restaurantId);

  // Operaciones HACCP: temperaturas de frío
  Future<List<TemperatureLog>> getTemperatureLogs(String restaurantId,
      {int limit = 50});

  /// Mediciones entre [start] y [end] inclusive, de la más nueva a la más vieja.
  Future<List<TemperatureLog>> getTemperatureLogsBetween(
      String restaurantId, DateTime start, DateTime end);

  /// Guarda la medición y la deja como última temperatura de su ubicación.
  Future<void> recordTemperature(TemperatureLog log);

  // Operaciones de limpieza / stewarding
  Future<List<CleaningTask>> getCleaningTasks(String restaurantId);
  Future<void> saveCleaningTask(CleaningTask task);
  Future<void> completeCleaningTask(String taskId, String restaurantId,
      {required Timestamp completedAt, required String completedBy});
  Future<void> deleteCleaningTask(String taskId, String restaurantId);

  // Operaciones para registro de actividad
  Future<void> logActivity(ActivityLogEntry logEntry);

  /// Pérdida guardada de cada merma del período, por id de movimiento.
  Future<Map<String, double>> getRecordedLosses(
      String restaurantId, DateTime start, DateTime end);
  Future<List<ActivityLogEntry>> getActivityLogs({
    String? restaurantId,
    DateTime? startDate,
    DateTime? endDate,
  });

  // Subida de imágenes
  Future<String> uploadImage(
    Uint8List imageBytes,
    String path, {
    String contentType = 'image/jpeg',
  });
}
