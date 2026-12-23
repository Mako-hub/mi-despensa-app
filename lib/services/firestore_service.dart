import 'dart:typed_data';
import 'package:mi_despensa_app/models/data_models.dart';

abstract class FirestoreService {
  // Operaciones CRUD para usuarios
  Future<void> createUser(AppUser user);
  Future<AppUser> getUser(String userId);
  Future<void> updateUser(AppUser user);
  Future<void> deleteUser(String userId);
  Future<List<AppUser>> getAllUsers();
  Future<List<AppUser>> getUsersByRestaurant(String restaurantId);
  Future<void> removeUserFromRestaurant(String userId, String restaurantId);
  Future<void> updateUserRoleInRestaurant(
      String userId, String restaurantId, UserRole newRole);

  // Operaciones CRUD para restaurantes
  Future<void> createRestaurant(Restaurant restaurant);
  Future<Restaurant> getRestaurant(String restaurantId);
  Future<List<Restaurant>> getRestaurantsByUser(String userId);
  Future<void> updateRestaurant(Restaurant restaurant);
  Future<void> deleteRestaurant(String restaurantId);
  Future<Restaurant?> getRestaurantByJoinCode(String joinCode);

  // Operaciones CRUD para productos
  Future<void> createProduct(Product product);
  Future<Product> getProduct(String productId);
  Future<List<Product>> getAllProducts();
  Future<List<Product>> getProductsByCategory(
      String categoryId, String restaurantId);

  // Operaciones CRUD para items de inventario
  Future<void> createInventoryItem(InventoryItem item, String restaurantId);
  Future<InventoryItem> getInventoryItem(String itemId, String restaurantId);
  Future<List<InventoryItem>> getInventoryItemsByRestaurant(
      String restaurantId);
  Stream<List<InventoryItem>> watchInventoryItems(String restaurantId);
  Future<void> updateInventoryItem(InventoryItem item, String restaurantId);
  Future<void> deleteInventoryItem(String itemId, String restaurantId);

  // Operaciones para ubicaciones
  Future<List<InventoryLocation>> getLocations(String restaurantId);
  Future<void> createLocation(InventoryLocation location);
  Future<void> updateLocation(InventoryLocation location);
  Future<void> deleteLocation(String locationId, String restaurantId);

  // Operaciones para categorías
  Future<List<ProductCategory>> getAllCategories(String restaurantId);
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
  Future<void> addTemperatureLog(TemperatureLog log);

  // Operaciones de limpieza / stewarding
  Future<List<CleaningTask>> getCleaningTasks(String restaurantId);
  Future<void> saveCleaningTask(CleaningTask task);
  Future<void> deleteCleaningTask(String taskId, String restaurantId);

  // Operaciones para registro de actividad
  Future<void> logActivity(ActivityLogEntry logEntry);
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
