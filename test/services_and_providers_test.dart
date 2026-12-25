import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/area.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/monthly_closure.dart';
import 'package:mi_despensa_app/models/stock_request.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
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
import 'package:mi_despensa_app/utils/item_group.dart';
import 'package:mi_despensa_app/utils/movement.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/utils/item_costs.dart';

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
  final Map<String, Map<String, Product>> products = {};
  final List<(String, String)> accessSyncs = [];
  final Map<String, Company> companies = {};
  final Map<String, Invite> invites = {};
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
  Future<List<AppUser>> getRestaurantMembers(Restaurant restaurant) async => [
        for (final uid in restaurant.assignedUsers)
          AppUser(
            uid: uid,
            name: users[uid]?.name,
            email: users[uid]?.email,
            role: restaurant.roleForUser(uid) ?? UserRole.viewer,
            assignedRestaurants: [restaurant.id],
          ),
      ];

  @override
  Future<void> removeUserFromRestaurant(
      String userId, String restaurantId) async {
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
  Future<List<Restaurant>> getRestaurantsByUser(String userId,
      {Iterable<String> companyIds = const []}) async {
    return restaurants.values
        .where((r) =>
            r.assignedUsers.contains(userId) ||
            companyIds.contains(r.companyId))
        .toList();
  }

  @override
  Future<void> updateRestaurantDetails(Restaurant restaurant) async {
    restaurants[restaurant.id] = restaurants[restaurant.id]!.copyWith(
      name: restaurant.name,
      address: restaurant.address,
      phoneNumber: () => restaurant.phoneNumber,
      managerNotes: () => restaurant.managerNotes,
      currency: () => restaurant.currency,
    );
  }

  @override
  Future<void> deleteRestaurant(Restaurant restaurant) async {
    restaurants.remove(restaurant.id);
    inventory.remove(restaurant.id);
    locations.remove(restaurant.id);
    categories.remove(restaurant.id);
    products.remove(restaurant.id);
  }

  @override
  Future<void> syncRestaurantAccess(AppUser user, Restaurant restaurant) async {
    accessSyncs.add((user.uid, restaurant.id));
  }

  @override
  Future<Company> createCompany(String name, AppUser admin,
      {List<Restaurant> venues = const []}) async {
    final id = 'c${companies.length + 1}';
    for (final venue in venues) {
      restaurants[venue.id] = Restaurant.fromMap({
        ...restaurants[venue.id]!.toMap(),
        'companyId': id,
        'ownerId': '',
        'assignedUsers': [...venue.assignedUsers]..remove(admin.uid),
        'userRoles': {...venue.userRoles}..remove(admin.uid),
      }, venue.id);
    }
    return companies[id] = Company(id: id, name: name, admins: [admin]);
  }

  @override
  Future<List<Company>> getCompaniesByAdmin(String userId) async =>
      companies.values.where((c) => c.hasAdmin(userId)).toList();

  void _setAdmins(String companyId, List<AppUser> admins) =>
      companies[companyId] = Company(
          id: companyId, name: companies[companyId]!.name, admins: admins);

  @override
  Future<void> removeCompanyAdmin(String userId, String companyId) async =>
      _setAdmins(companyId, [
        for (final admin in companies[companyId]!.admins)
          if (admin.uid != userId) admin,
      ]);

  @override
  Future<List<Invite>> getInvitesForEmail(String email) async =>
      invites.values.where((i) => i.email == email.toLowerCase()).toList();

  @override
  Future<List<Invite>> getVenueInvites(String restaurantId) async =>
      invites.values.where((i) => i.venueId == restaurantId).toList();

  @override
  Future<List<Invite>> getAdminInvites(String companyId) async => invites.values
      .where((i) => i.companyId == companyId && i.role == UserRole.admin)
      .toList();

  @override
  Future<void> createInvites(List<Invite> created) async =>
      invites.addAll({for (final invite in created) invite.id: invite});

  @override
  Future<void> deleteInvite(Invite invite) async => invites.remove(invite.id);

  @override
  Future<void> acceptInvite(AppUser user, Invite invite) async {
    if (invites.remove(invite.id) == null) throw Exception('sin invitación');
    final venueId = invite.venueId;
    if (venueId == null) {
      _setAdmins(
          invite.companyId, [...companies[invite.companyId]!.admins, user]);
      return;
    }
    final r = restaurants[venueId]!;
    users[user.uid] = user;
    restaurants[venueId] = r.copyWith(
      assignedUsers: [...r.assignedUsers, user.uid],
      userRoles: {...r.userRoles, user.uid: invite.role.toString()},
    );
  }

  /// El catálogo es de la empresa, si el local tiene.
  String _catalogOf(String restaurantId) =>
      restaurants[restaurantId]?.companyId ?? restaurantId;

  final Map<String, String> companyAccess = {};

  @override
  Future<void> syncCompanyAccess(String userId, Restaurant venue) async =>
      companyAccess['${venue.companyId}/$userId'] = venue.id;

  @override
  Future<void> createProduct(Product product, String restaurantId) async {
    products.putIfAbsent(_catalogOf(restaurantId), () => {})[product.id] =
        product;
  }

  @override
  Future<Product?> getProduct(String productId, String restaurantId) async =>
      products[_catalogOf(restaurantId)]?[productId];

  @override
  Future<List<Product>> getAllProducts(String restaurantId) async =>
      (products[_catalogOf(restaurantId)] ?? {})
          .values
          .where((p) => !p.isArchived)
          .toList();

  @override
  Future<List<Product>> getProductsByCategory(
      String categoryId, String restaurantId) async {
    final all = await getAllProducts(restaurantId);
    return all.where((p) => p.categoryId == categoryId).toList();
  }

  @override
  Future<void> createInventoryItem(InventoryItem item, String restaurantId,
      {ActivityLogEntry? log, Product? product}) async {
    if (createItemsLeft case final left?) {
      if (left == 0) throw Exception('sin conexión');
      createItemsLeft = left - 1;
    }
    if (product != null) await createProduct(product, restaurantId);
    inventory.putIfAbsent(restaurantId, () => {})[item.id] = item;
    if (log != null) logs.add(log);
  }

  @override
  Future<InventoryItem> getInventoryItem(
      String itemId, String restaurantId) async {
    return inventory[restaurantId]![itemId]!;
  }

  List<InventoryItem> _visible(String restaurantId, bool withCosts) => [
        for (final item in (inventory[restaurantId] ?? {}).values)
          withCosts ? item : withoutCosts(item),
      ];

  Map<String, double> recordedLosses = {};

  @override
  Future<Map<String, double>> getRecordedLosses(
          String restaurantId, DateTime start, DateTime end) async =>
      recordedLosses;

  /// Cuántos artículos se pueden crear antes de que falle; null: sin límite.
  int? createItemsLeft;

  /// Sin conexión, lo que se pide al servidor falla.
  bool offline = false;

  void _checkServer(bool fromServer) {
    if (offline && fromServer) throw Exception('sin conexión');
  }

  @override
  Future<List<InventoryItem>> getInventoryItemsByRestaurant(String restaurantId,
      {bool fromServer = false, bool withCosts = true}) async {
    _checkServer(fromServer);
    return _visible(restaurantId, withCosts);
  }

  @override
  Stream<List<InventoryItem>> watchInventoryItems(String restaurantId,
      {bool withCosts = true}) {
    return Stream.value(_visible(restaurantId, withCosts));
  }

  @override
  Future<void> patchInventoryItem(
    String itemId,
    String restaurantId,
    Map<String, dynamic> changes, {
    double quantityDelta = 0,
    ActivityLogEntry? log,
  }) async {
    final stored = inventory[restaurantId]![itemId]!;
    inventory[restaurantId]![itemId] = InventoryItem.fromMap({
      ...stored.toMap(),
      ...changes,
      if (quantityDelta != 0) 'quantity': stored.quantity + quantityDelta,
    }, itemId);
    if (log != null) logs.add(log);
  }

  @override
  Future<void> deleteInventoryItem(String itemId, String restaurantId,
      {ActivityLogEntry? log}) async {
    inventory[restaurantId]?.remove(itemId);
    if (log != null) logs.add(log);
  }

  final Map<String, List<CompanyVenue>> companyVenues = {};
  final Map<String, StockTransfer> transfers = {};
  final Map<String, Map<String, dynamic>> itemCosts = {};
  final _transfersChanged = StreamController<void>.broadcast();

  @override
  Stream<List<CompanyVenue>> watchCompanyVenues(String restaurantId) =>
      Stream.value(
          companyVenues[restaurants[restaurantId]?.companyId] ?? const []);

  @override
  Future<void> syncCompanyVenues(
          String companyId, List<CompanyVenue> venues) async =>
      companyVenues[companyId] = venues;

  /// Pedidos por local, tal como se guardan: los precios van aparte.
  final orders = <String, Map<String, Map<String, dynamic>>>{};
  final orderCosts = <String, Map<String, dynamic>>{};
  final _ordersChanged = StreamController<void>.broadcast();

  List<SupplierOrder> ordersOf(String restaurantId, {bool withCosts = true}) =>
      [
        for (final MapEntry(key: id, value: data)
            in (orders[restaurantId] ?? {}).entries)
          SupplierOrder.fromMap(data, id,
              costs: withCosts ? orderCosts[id] : null),
      ]..sort((a, b) => b.number.compareTo(a.number));

  @override
  Stream<List<SupplierOrder>> watchOrders(String restaurantId,
      {bool withCosts = true}) async* {
    yield ordersOf(restaurantId, withCosts: withCosts);
    yield* _ordersChanged.stream
        .map((_) => ordersOf(restaurantId, withCosts: withCosts));
  }

  @override
  Future<void> createOrder(String restaurantId, SupplierOrder order) async {
    orders.putIfAbsent(restaurantId, () => {})[order.id] = order.toMap();
    orderCosts[order.id] = order.costs;
    for (final line in order.lines) {
      await patchInventoryItem(line.itemId, restaurantId,
          {'onShoppingList': false, 'quantityToBuy': 0});
    }
    _ordersChanged.add(null);
  }

  @override
  Future<void> receiveOrder(
    String restaurantId,
    String orderId,
    List<OrderReceipt> receipts, {
    Map<String, dynamic> orderChanges = const {},
  }) async {
    final order = orders[restaurantId]![orderId]!;
    final lines = {...order['lines'] as Map<String, dynamic>};
    final costs = {...?orderCosts[orderId]?['lines'] as Map?};
    for (final (:receipt, :stock) in receipts) {
      final id = receipt.line.itemId;
      final line = lines[id] as Map<String, dynamic>;
      lines[id] = {
        ...line,
        'received': (line['received'] as num) + receipt.quantity,
        if (receipt.closeRest) 'closed': true,
      };
      if (receipt.price case final price? when receipt.quantity > 0) {
        final cost = {...?costs[id] as Map?};
        costs[id] = <String, dynamic>{
          ...cost,
          'price': price,
          'paid': (cost['paid'] ?? 0) + price * receipt.quantity,
          'pricedQuantity': (cost['pricedQuantity'] ?? 0) + receipt.quantity,
        };
      }
      if (stock != null) {
        await patchInventoryItem(id, restaurantId, stock.changes,
            quantityDelta: stock.added, log: stock.log);
      }
    }
    orders[restaurantId]![orderId] = {
      ...order,
      ...orderChanges,
      'lines': lines,
    };
    orderCosts[orderId] = {'lines': costs};
    _ordersChanged.add(null);
  }

  @override
  Future<void> cancelOrder(
    String restaurantId,
    SupplierOrder order,
    Map<String, dynamic> closing, {
    Map<String, double> toList = const {},
  }) async {
    orders[restaurantId]![order.id] = {
      ...orders[restaurantId]![order.id]!,
      ...closing,
    };
    await setShoppingQuantities(restaurantId, toList);
    _ordersChanged.add(null);
  }

  final areas = <String, List<Area>>{};
  final _areasChanged = StreamController<void>.broadcast();

  @override
  Stream<List<Area>> watchAreas(String restaurantId) async* {
    yield areas[restaurantId] ?? const [];
    yield* _areasChanged.stream.map((_) => areas[restaurantId] ?? const []);
  }

  @override
  Future<void> saveAreas(String restaurantId, List<Area> saved) async {
    final ids = {for (final area in saved) area.id};
    areas[restaurantId] = [
      for (final area in areas[restaurantId] ?? const <Area>[])
        if (!ids.contains(area.id)) area,
      ...saved,
    ];
    _areasChanged.add(null);
  }

  @override
  Future<void> deleteArea(String restaurantId, String areaId) async {
    areas[restaurantId] = [
      for (final area in areas[restaurantId] ?? const <Area>[])
        if (area.id != areaId) area,
    ];
    _areasChanged.add(null);
  }

  @override
  Stream<List<StockTransfer>> watchTransfers(String restaurantId) async* {
    List<StockTransfer> own() => [
          for (final transfer in transfers.values)
            if ([transfer.fromVenueId, transfer.toVenueId]
                .contains(restaurantId))
              transfer,
        ];
    yield own();
    yield* _transfersChanged.stream.map((_) => own());
  }

  final Map<String, StockRequest> requests = {};

  void saveRequest(StockRequest request) {
    requests[request.id] = request;
    _transfersChanged.add(null);
  }

  @override
  Stream<List<StockRequest>> watchRequests(String restaurantId) async* {
    List<StockRequest> own() => [
          for (final request in requests.values)
            if ([request.fromVenueId, request.toVenueId].contains(restaurantId))
              request,
        ];
    yield own();
    yield* _transfersChanged.stream.map((_) => own());
  }

  @override
  Future<void> createRequest(StockRequest request) async =>
      saveRequest(request);

  @override
  Future<void> closeRequest(StockRequest request) async => saveRequest(request);

  Object? companyStockError;

  @override
  Future<Map<String, List<InventoryItem>>> getCompanyStock(
      String restaurantId, List<String> venueIds) async {
    if (companyStockError case final error?) throw error;
    return {
      for (final id in venueIds) id: [...?inventory[id]?.values],
    };
  }

  void _saveTransfer(StockTransfer transfer, ActivityLogEntry? log) {
    transfers[transfer.id] = transfer;
    if (log != null) logs.add(log);
    _transfersChanged.add(null);
  }

  @override
  Future<void> sendTransfer(StockTransfer transfer,
      {StockRequest? request,
      required Map<String, dynamic> itemChanges,
      Map<String, dynamic> costs = const {},
      ActivityLogEntry? log}) async {
    await patchInventoryItem(transfer.itemId, transfer.fromVenueId, itemChanges,
        quantityDelta: -transfer.quantity);
    if (costs.isNotEmpty) itemCosts[transfer.id] = costs;
    if (request != null) requests[request.id] = request;
    _saveTransfer(transfer, log);
  }

  @override
  Future<Map<String, dynamic>?> getTransferCosts(
          StockTransfer transfer) async =>
      itemCosts[transfer.id];

  @override
  Future<void> receiveTransfer(StockTransfer transfer,
      {StockTransfer? returning,
      InventoryItem? created,
      String? itemId,
      Map<String, dynamic> itemChanges = const {},
      ActivityLogEntry? log}) async {
    if (created != null) {
      await createInventoryItem(created, transfer.toVenueId);
    } else if (itemId != null) {
      await patchInventoryItem(itemId, transfer.toVenueId, itemChanges,
          quantityDelta: transfer.kept);
    }
    if (returning != null) transfers[returning.id] = returning;
    _saveTransfer(transfer, log);
  }

  @override
  Future<void> cancelTransfer(StockTransfer transfer,
      {InventoryItem? restored,
      Map<String, dynamic> itemChanges = const {},
      ActivityLogEntry? log}) async {
    if (restored != null) {
      await createInventoryItem(restored, transfer.fromVenueId);
    } else {
      await patchInventoryItem(
          transfer.itemId, transfer.fromVenueId, itemChanges,
          quantityDelta: transfer.quantity);
    }
    _saveTransfer(transfer, log);
  }

  Object? countError;

  @override
  Future<int> countInventoryItems(
      String restaurantId, ItemGroup group, String id) async {
    if (countError case final error?) throw error;
    return (inventory[restaurantId] ?? {})
        .values
        .where((item) => group.idOf(item) == id)
        .length;
  }

  Object? moveError;

  @override
  Future<int> moveInventoryItems(
      String restaurantId, ItemGroup group, String from, String to) async {
    if (moveError case final error?) throw error;
    final items = inventory[restaurantId] ?? {};
    final moved = [
      for (final item in items.values)
        if (group.idOf(item) == from) group.assign(item, to),
    ];
    for (final item in moved) {
      items[item.id] = item;
    }
    return moved.length;
  }

  @override
  Future<void> setShoppingQuantities(
      String restaurantId, Map<String, double> quantityByItemId) async {
    for (final entry in quantityByItemId.entries) {
      final items = inventory[restaurantId]!;
      items[entry.key] = items[entry.key]!
          .copyWith(onShoppingList: true, quantityToBuy: entry.value);
    }
  }

  @override
  Future<List<InventoryLocation>> getLocations(String restaurantId,
      {bool fromServer = false}) async {
    _checkServer(fromServer);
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
        location.copyWith(
      lastTempCelsius:
          locations[location.restaurantId]?[location.id]?.lastTempCelsius,
      lastTempAt: locations[location.restaurantId]?[location.id]?.lastTempAt,
    );
  }

  @override
  Future<void> deleteLocation(String locationId, String restaurantId) async {
    locations[restaurantId]?.remove(locationId);
  }

  @override
  Future<List<ProductCategory>> getAllCategories(String restaurantId,
      {bool fromServer = false}) async {
    _checkServer(fromServer);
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
  Future<List<TemperatureLog>> getTemperatureLogsBetween(
      String restaurantId, DateTime start, DateTime end) async {
    return [
      for (final log in temperatureLogs[restaurantId] ?? <TemperatureLog>[])
        if (!log.timestamp.toDate().isBefore(start) &&
            !log.timestamp.toDate().isAfter(end))
          log,
    ];
  }

  @override
  Future<void> recordTemperature(TemperatureLog log) async {
    temperatureLogs.putIfAbsent(log.restaurantId, () => []).insert(0, log);
    locations[log.restaurantId]?.update(
      log.locationId,
      (location) => location.copyWith(
          lastTempCelsius: log.temperatureCelsius, lastTempAt: log.timestamp),
    );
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
  Future<void> completeCleaningTask(String taskId, String restaurantId,
      {required Timestamp completedAt,
      required String completedBy,
      ActivityLogEntry? log}) async {
    if (log != null) logs.add(log);
    cleaningTasks[restaurantId]?.update(
      taskId,
      (task) => task.copyWith(
          lastCompletedAt: completedAt, lastCompletedBy: completedBy),
    );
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

  final Map<String, MonthlyClosure> closures = {};

  @override
  Future<void> saveMonthlyClosure(
      String restaurantId, MonthlyClosure closure) async {
    closures['$restaurantId/${closure.id}'] = closure;
  }

  @override
  Future<MonthlyClosure?> getMonthlyClosure(String restaurantId, DateTime month,
          {required bool withCosts}) async =>
      closures['$restaurantId/${MonthlyClosure.idOf(month)}'];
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
      expect(config.canCreateRestaurant, isFalse);
      expect(config.canCreateCompany, isTrue);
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
      );

      auth.emitUser(owner);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      await config.removeUserFromRestaurant('u-worker', 'r1');

      // La cuenta del trabajador sigue existiendo
      expect(firestore.users.containsKey('u-worker'), isTrue);
      // Ya no figura en el restaurante r1
      expect(firestore.restaurants['r1']!.assignedUsers.contains('u-worker'),
          isFalse);
      expect(firestore.restaurants['r1']!.userRoles.containsKey('u-worker'),
          isFalse);
    });

    group('sesión y locales', () {
      Restaurant venue(String id, List<String> members) => Restaurant(
            id: id,
            name: id,
            address: 'Dir',
            ownerId: 'u-owner',
            assignedUsers: members,
            userRoles: {'u-owner': UserRole.owner.toString()},
          );
      AppUser user(String uid, List<String> ids) =>
          AppUser(uid: uid, role: UserRole.viewer, assignedRestaurants: ids);

      test('ignora locales del perfil de los que fue revocado', () async {
        firestore.restaurants['r1'] = venue('r1', ['u-owner']);
        firestore.restaurants['r2'] = venue('r2', ['u-owner', 'u2']);

        await config.syncAfterAuth(user('u2', ['r1', 'r2']));

        expect(config.currentUser?.assignedRestaurants, ['r2']);
        expect(config.selectedRestaurant?.id, 'r2');
      });

      test('carga los locales recién cuando se verifica el correo', () async {
        auth.emailVerified = false;
        firestore.restaurants['r1'] = venue('r1', ['u-owner', 'u2']);
        await config.syncAfterAuth(user('u2', ['r1']));
        expect(config.selectedRestaurant, isNull);

        auth.emailVerified = true;
        await config.checkEmailVerified();
        expect(config.selectedRestaurant?.id, 'r1');
      });
    });

    group('empresa e invitaciones', () {
      AppUser person(String uid) => AppUser(
          uid: uid,
          email: '$uid@test.com',
          role: UserRole.viewer,
          assignedRestaurants: const []);

      InventoryItem stockOf(String name, String productId) => InventoryItem(
            id: name,
            productId: productId,
            productName: name,
            productUnit: 'u',
            quantity: 4,
            inventoryUnit: 'u',
            minimumStockLevel: 0,
            onShoppingList: false,
            lastUpdated: Timestamp.now(),
          );

      /// `jefe` es ADMIN de c1, con los locales de [ids].
      Future<void> startCompany(List<String> ids) async {
        await config.syncAfterAuth(person('jefe'));
        await config.createCompany(' Grupo ');
        for (final id in ids) {
          await config.createVenue('c1', name: id, address: 'Dir');
        }
      }

      String idOf(String name) => firestore.restaurants.values
          .firstWhere((venue) => venue.name == name)
          .id;

      test('quien empieza de cero crea su empresa y sus locales', () async {
        await startCompany(['Hotel', 'Bar']);

        expect(config.companies.single.name, 'Grupo');
        expect(config.canCreateCompany, isFalse);
        expect(config.selectedRestaurant?.name, 'Bar');
        expect(config.venues.map((v) => v.name), ['Bar', 'Hotel']);
        final venue = firestore.restaurants[idOf('Hotel')]!;
        expect(venue.companyId, 'c1');
        expect(venue.assignedUsers, isEmpty);
        // Manda en todos, no solo en el que tiene abierto.
        for (final id in config.venues.map((v) => v.id)) {
          expect(config.roleForRestaurant(id), UserRole.admin);
          expect(config.canManageStaff(id), isTrue);
          expect(config.canAdjustStock(id), isTrue);
        }
      });

      test('el dueño de locales sin empresa la crea con ellos adentro',
          () async {
        for (final (id, owner) in [
          ('r1', 'jefe'),
          ('r2', 'jefe'),
          ('r3', 'z')
        ]) {
          firestore.restaurants[id] = Restaurant(
            id: id,
            name: id,
            address: 'Dir',
            ownerId: owner,
            assignedUsers: {owner, 'jefe', 'ana'}.toList(),
            userRoles: {'ana': UserRole.employee.toString()},
          );
        }
        // Quien solo trabaja ahí no puede.
        await config.syncAfterAuth(person('ana'));
        expect(config.canCreateCompany, isFalse);

        await config.syncAfterAuth(person('jefe'));
        await config.createCompany('EngelGroup');

        expect(config.canCreateCompany, isFalse);
        expect(config.selectedRestaurant?.id, 'r1');
        expect(config.invitableVenues.map((v) => v.id), ['r1', 'r2']);
        expect(config.roleForRestaurant('r2'), UserRole.admin);
        expect(firestore.restaurants['r1']!.assignedUsers, ['ana']);
        // El de otra persona no se toca.
        expect(firestore.restaurants['r3']!.companyId, isNull);
      });

      test('una persona entra con un rol distinto en cada local', () async {
        await startCompany(['Hotel', 'Bar']);
        await config.invite(' Ana@Test.com ', roles: {
          idOf('Hotel'): UserRole.restaurantManager,
          idOf('Bar'): UserRole.employee,
        });

        await config.syncAfterAuth(person('ana'));
        expect(config.venues, isEmpty);
        expect(config.pendingInvites, hasLength(2));
        for (final invite in config.pendingInvites) {
          await config.acceptInvite(invite);
        }

        expect(config.pendingInvites, isEmpty);
        expect(firestore.invites, isEmpty);
        expect(config.canManageRestaurant(idOf('Hotel')), isTrue);
        expect(config.canManageStaff(idOf('Hotel')), isFalse);
        expect(config.canManageRestaurant(idOf('Bar')), isFalse);
        expect(config.canAdjustStock(idOf('Bar')), isTrue);
        expect(config.canCreateRestaurant, isFalse);
        expect(config.canCreateCompany, isFalse);
        // Un gerente invita solo a donde es gerente.
        expect(config.invitableVenues.map((v) => v.name), ['Hotel']);
        await expectLater(
            config.invite('x@test.com', roles: {idOf('Bar'): UserRole.viewer}),
            throwsException);
      });

      test('los locales comparten el catálogo; cada uno tiene su stock',
          () async {
        await startCompany(['Hotel', 'Bar']);
        final hotel = idOf('Hotel');
        final bar = idOf('Bar');
        final inventory = InventoryManagementProvider(firestore);
        await inventory.addInventoryItem(stockOf('Plato', 'p1'), hotel,
            product:
                Product(id: 'p1', name: 'Plato', unit: 'u', isArchived: false));

        final catalog = ProductCatalogProvider(firestore);
        await catalog.loadProducts(bar);
        expect(catalog.productNamed(' PLATO ')?.id, 'p1');
        expect(await firestore.getInventoryItemsByRestaurant(bar), isEmpty);
      });

      test('anota en la empresa el local donde tiene más permisos', () async {
        await startCompany(['Bar', 'Hotel']);
        expect(firestore.companyAccess, isEmpty);
        await config.invite('ana@test.com', roles: {
          idOf('Bar'): UserRole.employee,
          idOf('Hotel'): UserRole.restaurantManager,
        });
        await config.syncAfterAuth(person('ana'));
        for (final invite in config.pendingInvites) {
          await config.acceptInvite(invite);
        }
        expect(firestore.companyAccess, {'c1/ana': idOf('Hotel')});
      });

      test('un ADMIN invitado ve toda la empresa y se lo puede quitar',
          () async {
        await startCompany(['Hotel']);
        await config.invite('ana@test.com', adminOf: 'c1');

        await config.syncAfterAuth(person('ana'));
        await config.acceptInvite(config.pendingInvites.single);
        expect(config.selectedRestaurant?.name, 'Hotel');
        expect(config.canCreateRestaurant, isTrue);
        await expectLater(
            config.removeCompanyAdmin('ana', 'c1'), throwsException);

        await config.syncAfterAuth(person('jefe'));
        await config.removeCompanyAdmin('ana', 'c1');
        expect(config.companies.single.admins.map((a) => a.uid), ['jefe']);
        await config.syncAfterAuth(person('ana'));
        expect(config.venues, isEmpty);
        expect(config.selectedRestaurant, isNull);
      });

      test('no invita a quien ya entró ni a correos inválidos', () async {
        await startCompany(['Hotel']);
        final roles = {idOf('Hotel'): UserRole.viewer};
        for (final email in ['', 'ana', 'a/b@test.com', 'a b@test.com']) {
          await expectLater(
              config.invite(email, roles: roles), throwsException);
        }
        await expectLater(config.invite('ana@test.com'), throwsException);
        await expectLater(config.invite('JEFE@test.com', roles: roles),
            throwsA(isA<AlreadyMemberException>()));
        await expectLater(config.invite('jefe@test.com', adminOf: 'c1'),
            throwsA(isA<AlreadyMemberException>()));
        expect(firestore.invites, isEmpty);
      });

      test('rechazar una invitación la borra sin dar acceso', () async {
        await startCompany(['Hotel']);
        await config
            .invite('ana@test.com', roles: {idOf('Hotel'): UserRole.viewer});
        await config.syncAfterAuth(person('ana'));

        await config.declineInvite(config.pendingInvites.single);

        expect(config.pendingInvites, isEmpty);
        expect(firestore.invites, isEmpty);
        expect(firestore.restaurants[idOf('Hotel')]!.assignedUsers, isEmpty);
      });
    });

    test('el catálogo de un local no muestra productos de otro', () async {
      final catalog = ProductCatalogProvider(firestore);
      await catalog.addProduct(
          Product(id: 'p1', name: 'Lomo', unit: 'kg', isArchived: false), 'r1');

      await catalog.loadProducts('r2');
      expect(catalog.products, isEmpty);
      await catalog.loadProducts('r1');
      expect(catalog.products.single.name, 'Lomo');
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
      );
      firestore.restaurants['r2'] = Restaurant(
        id: 'r2',
        name: 'R2',
        address: 'D2',
        ownerId: 'u-owner',
        assignedUsers: ['u-owner'],
        userRoles: {'u-owner': UserRole.owner.toString()},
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

    group('cambios simultáneos', () {
      late InventoryItem seen;

      /// Otra persona modifica el ítem sin que este dispositivo se entere.
      Future<void> elsewhere(Map<String, dynamic> changes) =>
          firestore.patchInventoryItem('i1', 'r1', changes);
      InventoryItem stored() => firestore.inventory['r1']!['i1']!;

      setUp(() async {
        seen = _makeItem(id: 'i1', name: 'Tomate', qty: 10, avgCost: 2);
        await provider.addInventoryItem(seen, 'r1');
      });

      test('dos descuentos a la vez se acumulan', () async {
        await elsewhere({'quantity': 8.0});
        await provider.adjustInventoryQuantity(seen, 'r1', -3, 'a@test.com');
        expect(stored().quantity, 5);
      });

      test('editar otros datos no revierte el stock', () async {
        await elsewhere({'quantity': 4.0});
        await provider.updateInventoryItem(
            seen.copyWith(productName: 'Tomate perita'), 'r1',
            original: seen);
        expect(stored().quantity, 4);
        expect(stored().productName, 'Tomate perita');
      });

      test('marcar 86, mermar y recibir respetan el stock del servidor',
          () async {
        await elsewhere({'quantity': 6.0});
        await provider.toggleOutOfService86(
            item: seen, restaurantId: 'r1', is86: true);
        expect(stored().quantity, 6);
        await provider.recordWasteOrBreakage(
            item: seen,
            restaurantId: 'r1',
            lostQuantity: 1,
            reason: 'x',
            userEmail: 'a');
        expect(stored().quantity, 5);
        await provider.receivePurchaseItem(
            item: seen,
            restaurantId: 'r1',
            receivedOrderQty: 2,
            clearFromShoppingList: true,
            userEmail: 'a');
        expect(stored().quantity, 7);
      });

      test('no baja de cero ni cobra más merma que el stock', () async {
        final lost = await provider.recordWasteOrBreakage(
            item: seen,
            restaurantId: 'r1',
            lostQuantity: 50,
            reason: 'x',
            userEmail: 'a');
        expect(lost, 10);
        expect(stored().quantity, 0);
        expect(stored().isOutOfService86, isTrue);
        expect(firestore.logs.last.details['estimatedLoss'], 20);

        final logs = firestore.logs.length;
        await provider.adjustInventoryQuantity(seen, 'r1', -1, 'a');
        expect(stored().quantity, 0);
        expect(firestore.logs, hasLength(logs));
      });

      test('con sincronización activa no cuenta dos veces', () async {
        provider.startWatchingInventory('r1');
        await pumpEventQueue();
        await provider.adjustInventoryQuantity(seen, 'r1', -3, 'a');
        // El stream es quien trae el valor nuevo.
        expect(provider.inventoryItems.single.quantity, 10);
        expect(stored().quantity, 7);
      });

      test('al recibir, manda el vencimiento de lo que todavía queda',
          () async {
        final soon = DateTime(2030, 1, 2);
        final later = DateTime(2030, 1, 20);
        InventoryItem item(double quantity, DateTime? expiry) =>
            InventoryItem.fromMap({
              ...seen.toMap(),
              'quantity': quantity,
              'expiryDate': expiry == null ? null : Timestamp.fromDate(expiry),
            }, 'i1');
        DateTime? after(
                double quantity, DateTime? expiry, DateTime? arriving) =>
            expiryAfterReceipt(item(quantity, expiry), arriving)?.toDate();

        expect(after(2, soon, later), soon);
        expect(after(2, later, soon), soon);
        expect(after(0, soon, later), later);
        expect(after(2, null, later), later);
        expect(after(2, soon, null), soon);

        await elsewhere({'expiryDate': Timestamp.fromDate(soon)});
        await provider.receivePurchaseItem(
            item: item(10, soon),
            restaurantId: 'r1',
            receivedOrderQty: 2,
            newExpiryDate: later,
            clearFromShoppingList: true,
            userEmail: 'a');
        expect(stored().expiryDate?.toDate(), soon);
      });

      test('la falla no pisa la ficha y se va al reparar', () async {
        await elsewhere({'technicalNotes': 'Service en marzo'});
        Future<void> change(EquipmentStatus status, String notes) =>
            provider.updateEquipmentStatus(
                item: stored(),
                restaurantId: 'r1',
                status: status,
                userEmail: 'a',
                issueNotes: notes);

        await change(EquipmentStatus.maintenance, 'No enciende');
        expect(stored().technicalNotes, 'Service en marzo');
        expect(HospitalityPresets.equipmentNotes(stored(), 'es'),
            'Falla: No enciende\nService en marzo');
        await change(EquipmentStatus.maintenance, '');
        expect(stored().issueNotes, 'No enciende');

        await change(EquipmentStatus.available, 'Cambio de cable');
        expect(stored().issueNotes, isNull);
        expect(stored().technicalNotes, 'Service en marzo');
        expect(firestore.logs.last.details['notes'], 'Cambio de cable');
      });

      test('la botella abierta se cuenta sobre las cerradas', () {
        const at = InventoryItemActions.withOpenBottleAt;
        expect(at(12, 1), 12);
        expect(at(12, 0.5), 11.5);
        expect(at(3.5, 0.5), 3.5);
        expect(at(3.5, 0.25), 3.25);
        expect(at(3.5, 1), 4);
        expect(at(0, 0.75), 0.75);
      });

      test('al cambiar de local no quedan los artículos del anterior',
          () async {
        provider.startWatchingInventory('r1');
        await pumpEventQueue();
        expect(provider.inventoryItems, isNotEmpty);
        provider.startWatchingInventory('r2');
        expect(provider.inventoryItems, isEmpty);
      });

      test('selección a Compras pide lo que falta para el máximo', () async {
        await provider.addInventoryItem(
            _makeItem(id: 'i2', name: 'Lleno', qty: 50), 'r1');
        final items = [
          provider.inventoryItems.first.copyWith(maximumStockLevel: 25),
          provider.inventoryItems.last,
        ];
        expect(await provider.addItemsToShoppingList('r1', items), 2);
        expect(stored().quantityToBuy, 15);
        expect(firestore.inventory['r1']!['i2']!.quantityToBuy, 1);
      });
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
      expect(provider.cleaningTasks.first.isDoneAt(DateTime.now()), isFalse);

      await provider.completeCleaningTask(
          provider.cleaningTasks.first, 'María (Limpieza)',
          userEmail: 'maria@test.com', userId: 'm');
      expect(provider.cleaningTasks.first.isDoneAt(DateTime.now()), isTrue);
      expect(provider.cleaningTasks.first.lastCompletedBy, 'María (Limpieza)');

      // Repetirla no borra la vez anterior.
      await provider.completeCleaningTask(provider.cleaningTasks.first, 'Leo',
          userEmail: 'leo@test.com', userId: 'l');
      final done =
          firestore.logs.where((l) => l.eventType == 'CLEANING_DONE').toList();
      expect([for (final log in done) log.details['completedBy']],
          ['María (Limpieza)', 'Leo']);
      expect(done.first.userId, 'm');
      final movement = Movement(
          date: null,
          type: done.first.eventType,
          product: '',
          user: '',
          details: done.first.details);
      expect(movement.describe('es'), startsWith('Hecha por María (Limpieza)'));
      expect(Movement.typeLabel(movement.type, 'es'), 'Limpieza');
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
        'area_bar',
        'order_complete',
        'order_note_line',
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
        'web_inv_col_stock',
        'web_inv_tile_total',
        'web_inv_status_ok',
        'staff_fallback',
        'brand_label',
        'equip_available',
        'filter_type',
        'full_inventory_title',
        'nav_inventory',
        'pdf_col_event',
        'pdf_col_unit_cost',
        'pdf_haccp_btn',
        'print_signature',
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

      await config.createCompany('Demo');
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
