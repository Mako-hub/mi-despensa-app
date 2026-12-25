import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:mi_despensa_app/models/area.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/monthly_closure.dart';
import 'package:mi_despensa_app/models/stock_request.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
import 'package:mi_despensa_app/utils/item_group.dart';

/// Una línea recibida de un pedido. [stock] es null si el artículo ya no
/// existe: se anota en el pedido, sin tocar el inventario.
typedef OrderReceipt = ({
  LineReceipt receipt,
  ({
    Map<String, dynamic> changes,
    double added,
    ActivityLogEntry log,
  })? stock,
});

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

  /// Locales donde [userId] es parte del equipo y todos los de [companyIds].
  Future<List<Restaurant>> getRestaurantsByUser(String userId,
      {Iterable<String> companyIds = const []});

  /// Actualiza solo los datos descriptivos; nunca miembros ni roles.
  Future<void> updateRestaurantDetails(Restaurant restaurant);
  Future<void> deleteRestaurant(Restaurant restaurant);

  /// Mantiene al día la ficha de [user] que ve el equipo del local.
  Future<void> syncRestaurantAccess(AppUser user, Restaurant restaurant);

  /// Anota en la empresa de [venue] que [userId] trabaja ahí: con eso las
  /// reglas le abren el catálogo compartido.
  Future<void> syncCompanyAccess(String userId, Restaurant venue);

  // Empresas e invitaciones
  /// Crea la empresa con [admin] como primer ADMIN y pone adentro sus [venues],
  /// todo en la misma operación.
  Future<Company> createCompany(String name, AppUser admin,
      {List<Restaurant> venues = const []});
  Future<List<Company>> getCompaniesByAdmin(String userId);
  Future<void> removeCompanyAdmin(String userId, String companyId);

  /// Invitaciones recibidas en [email].
  Future<List<Invite>> getInvitesForEmail(String email);

  /// Invitaciones sin aceptar para entrar a un local.
  Future<List<Invite>> getVenueInvites(String restaurantId);

  /// Invitaciones sin aceptar para ser ADMIN de la empresa.
  Future<List<Invite>> getAdminInvites(String companyId);

  /// Guarda todas o ninguna.
  Future<void> createInvites(List<Invite> invites);
  Future<void> deleteInvite(Invite invite);

  /// Da el acceso a [user] y gasta la invitación en la misma operación.
  Future<void> acceptInvite(AppUser user, Invite invite);

  // Operaciones CRUD para productos. El catálogo es de la empresa del local,
  // así que lo comparten todos sus locales.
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

  // Envíos de stock entre locales de la misma empresa
  /// Locales de la empresa de [restaurantId], también él. Vacío sin empresa.
  Stream<List<CompanyVenue>> watchCompanyVenues(String restaurantId);

  /// Pone al día los nombres que ve el personal. Solo un ADMIN puede.
  Future<void> syncCompanyVenues(String companyId, List<CompanyVenue> venues);

  /// Lo que falta recibir y lo último cerrado, del más nuevo al más viejo.
  Stream<List<StockTransfer>> watchTransfers(String restaurantId);

  /// Descuenta del origen y deja el envío en camino, todo o nada. [costs] son
  /// los precios que viajan; el destino los guarda sin que el origen los vea.
  /// Con [request], ya aceptado, lo cierra en la misma operación.
  Future<void> sendTransfer(
    StockTransfer transfer, {
    StockRequest? request,
    required Map<String, dynamic> itemChanges,
    Map<String, dynamic> costs = const {},
    ActivityLogEntry? log,
  });

  /// Pedidos abiertos y últimos cerrados del local, hechos o recibidos, del más
  /// nuevo al más viejo.
  Stream<List<StockRequest>> watchRequests(String restaurantId);

  Future<void> createRequest(StockRequest request);

  /// Guarda que se rechazó o se canceló.
  Future<void> closeRequest(StockRequest request);

  /// Artículos de [venueIds], locales de la misma empresa que [restaurantId],
  /// sin precios.
  Future<Map<String, List<InventoryItem>>> getCompanyStock(
      String restaurantId, List<String> venueIds);

  /// Precios que viajaron con el envío; null si no hay.
  Future<Map<String, dynamic>?> getTransferCosts(StockTransfer transfer);

  /// Con [returning], lo que no hacía falta sale de vuelta en ese envío.
  /// Cierra el envío y suma lo que se quedan: a [created], si es un artículo nuevo
  /// del destino, o a [itemId]. Sin ninguno, no llegó nada.
  Future<void> receiveTransfer(
    StockTransfer transfer, {
    StockTransfer? returning,
    InventoryItem? created,
    String? itemId,
    Map<String, dynamic> itemChanges = const {},
    ActivityLogEntry? log,
  });

  /// Cierra el envío y devuelve el stock al origen. [restored] es el artículo,
  /// si mientras tanto lo borraron.
  Future<void> cancelTransfer(
    StockTransfer transfer, {
    InventoryItem? restored,
    Map<String, dynamic> itemChanges = const {},
    ActivityLogEntry? log,
  });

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

  // Operaciones para áreas
  Stream<List<Area>> watchAreas(String restaurantId);
  Future<void> saveAreas(String restaurantId, List<Area> areas);
  Future<void> deleteArea(String restaurantId, String areaId);

  // Pedidos a proveedores
  /// Los que están en camino y los últimos cerrados, del más nuevo al más
  /// viejo.
  Stream<List<SupplierOrder>> watchOrders(String restaurantId,
      {bool withCosts = true});

  /// Guarda el pedido y saca sus productos de la lista de compras.
  Future<void> createOrder(String restaurantId, SupplierOrder order);

  /// Cierra o cambia el pedido con [orderChanges] e ingresa lo recibido.
  Future<void> receiveOrder(
    String restaurantId,
    String orderId,
    List<OrderReceipt> receipts, {
    Map<String, dynamic> orderChanges = const {},
  });

  /// Cancela el pedido y, con [toList], devuelve sus productos a la lista.
  Future<void> cancelOrder(
    String restaurantId,
    SupplierOrder order,
    Map<String, dynamic> closing, {
    Map<String, double> toList = const {},
  });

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
      {required Timestamp completedAt,
      required String completedBy,
      ActivityLogEntry? log});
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

  // Cierre de mes
  /// Guarda el cierre y, aparte, su plata. Reemplaza al que hubiera.
  Future<void> saveMonthlyClosure(String restaurantId, MonthlyClosure closure);

  /// El cierre guardado de [month]; null si no se cerró. Falla sin conexión:
  /// con datos a medias se guardarían cuentas equivocadas.
  Future<MonthlyClosure?> getMonthlyClosure(String restaurantId, DateTime month,
      {required bool withCosts});
}
