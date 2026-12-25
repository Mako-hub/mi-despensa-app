import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:mi_despensa_app/models/area.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/monthly_closure.dart';
import 'package:mi_despensa_app/models/stock_request.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/combine_streams.dart';
import 'package:mi_despensa_app/utils/default_locations.dart';
import 'package:mi_despensa_app/utils/item_group.dart';
import 'package:mi_despensa_app/utils/item_costs.dart';
import 'package:mi_despensa_app/utils/shared_products.dart';

class FirebaseFirestoreService implements FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _restaurantRef(String id) =>
      _firestore.collection('restaurants').doc(id);

  DocumentReference<Map<String, dynamic>> _companyRef(String id) =>
      _firestore.collection('companies').doc(id);

  CollectionReference<Map<String, dynamic>> get _invitesRef =>
      _firestore.collection('invites');

  /// Empresa de cada local ya leído. Un local siempre se lee antes que sus
  /// productos.
  final Map<String, String?> _companyIds = {};

  Restaurant _venueFrom(DocumentSnapshot<Map<String, dynamic>> doc) {
    final venue = Restaurant.fromMap(doc.data()!, doc.id);
    _companyIds[venue.id] = venue.companyId;
    return venue;
  }

  CollectionReference<Map<String, dynamic>> _productsRef(String restaurantId) =>
      switch (_companyIds[restaurantId]) {
        final companyId? => _companyRef(companyId).collection('products'),
        null => _restaurantRef(restaurantId).collection('products'),
      };

  DocumentReference<Map<String, dynamic>> _staffRef(
          String companyId, String userId) =>
      _companyRef(companyId).collection('staff').doc(userId);

  DocumentReference<Map<String, dynamic>> _itemRef(
          String restaurantId, String itemId) =>
      _restaurantRef(restaurantId).collection('inventoryItems').doc(itemId);

  Future<void> _commitWithLog(WriteBatch batch, ActivityLogEntry? log) {
    if (log != null) _addLog(batch, log);
    return batch.commit();
  }

  void _addLog(WriteBatch batch, ActivityLogEntry log) {
    final (:open, :costs) = splitCosts(log.details, logCostFields);
    batch.set(_firestore.collection('activityLog').doc(log.id),
        {...log.toMap(), 'details': open});
    if (costs.isEmpty) return;
    batch.set(
        _restaurantRef(log.restaurantId!).collection('logCosts').doc(log.id),
        {...costs, 'timestamp': log.timestamp});
  }

  GetOptions _source(bool fromServer) =>
      GetOptions(source: fromServer ? Source.server : Source.serverAndCache);

  Map<String, dynamic> _memberCard(AppUser user) =>
      {'uid': user.uid, 'name': user.name, 'email': user.email};

  @override
  Future<void> createUser(AppUser user) async {
    await _firestore.collection('users').doc(user.uid).set(user.toMap());
  }

  @override
  Future<AppUser> getUser(String userId) async {
    final DocumentSnapshot doc =
        await _firestore.collection('users').doc(userId).get();
    if (!doc.exists) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'err_usuario_no_encontrado'));
    }
    return AppUser.fromMap(doc.data() as Map<String, dynamic>, doc.id);
  }

  @override
  Future<List<AppUser>> getAllUsers() async {
    final QuerySnapshot query = await _firestore.collection('users').get();
    return query.docs
        .map((doc) =>
            AppUser.fromMap(doc.data() as Map<String, dynamic>, doc.id))
        .toList();
  }

  @override
  Future<List<AppUser>> getRestaurantMembers(Restaurant restaurant) async {
    final snapshot =
        await _restaurantRef(restaurant.id).collection('members').get();
    final cards = {for (final doc in snapshot.docs) doc.id: doc.data()};

    // Quien todavía no abrió la app desde que existen las fichas aparece sin
    // nombre, pero el dueño igual puede cambiarle el rol o revocarlo.
    return [
      for (final uid in restaurant.assignedUsers)
        AppUser(
          uid: uid,
          name: cards[uid]?['name'] as String?,
          email: cards[uid]?['email'] as String?,
          role: restaurant.roleForUser(uid) ?? UserRole.viewer,
          assignedRestaurants: [restaurant.id],
        ),
    ];
  }

  @override
  Future<void> removeUserFromRestaurant(
      String userId, String restaurantId) async {
    final restaurantRef = _restaurantRef(restaurantId);
    final batch = _firestore.batch()
      ..update(restaurantRef, {
        'assignedUsers': FieldValue.arrayRemove([userId]),
        'userRoles.$userId': FieldValue.delete(),
      })
      ..delete(restaurantRef.collection('members').doc(userId));
    await batch.commit();
  }

  @override
  Future<void> updateUserRoleInRestaurant(
      String userId, String restaurantId, UserRole newRole) async {
    await _restaurantRef(restaurantId)
        .update({'userRoles.$userId': newRole.toString()});
  }

  @override
  Future<void> updateUser(AppUser user) async {
    await _firestore.collection('users').doc(user.uid).update(user.toMap());
  }

  @override
  Future<void> deleteUser(String userId) async {
    await _firestore.collection('users').doc(userId).delete();
  }

  @override
  Future<void> createRestaurant(Restaurant restaurant) async {
    final restaurantRef =
        _firestore.collection('restaurants').doc(restaurant.id);

    // 1. Primero creamos el documento del establecimiento para que exista
    //    antes de poblar sus subcolecciones.
    await restaurantRef
        .set({...restaurant.toMap(), 'locationsInitialized': true});
    _companyIds[restaurant.id] = restaurant.companyId;

    // 2. Luego sembramos las ubicaciones iniciales en un batch.
    final batch = _firestore.batch();
    final locationsRef = restaurantRef.collection('locations');
    for (final spec in kDefaultLocationSpecs) {
      final locationRef = locationsRef.doc();
      batch.set(
        locationRef,
        InventoryLocation(
          id: locationRef.id,
          name: spec.name,
          restaurantId: restaurant.id,
          isColdStorage: spec.isColdStorage,
          minTempCelsius: spec.minTempCelsius,
          maxTempCelsius: spec.maxTempCelsius,
        ).toMap(),
      );
    }

    await batch.commit();
  }

  @override
  Future<Restaurant> getRestaurant(String restaurantId) async {
    final doc = await _restaurantRef(restaurantId).get();
    if (!doc.exists) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'err_local_no_encontrado'));
    }
    return _venueFrom(doc);
  }

  @override
  Future<List<Restaurant>> getRestaurantsByUser(String userId,
      {Iterable<String> companyIds = const []}) async {
    final venues = _firestore.collection('restaurants');
    final results = await Future.wait([
      venues.where('assignedUsers', arrayContains: userId).get(),
      for (final id in companyIds)
        venues.where('companyId', isEqualTo: id).get(),
    ]);
    // Un ADMIN también puede figurar en el equipo de un local.
    final byId = {
      for (final result in results)
        for (final doc in result.docs) doc.id: _venueFrom(doc),
    };
    return byId.values.toList();
  }

  @override
  Future<void> syncRestaurantAccess(AppUser user, Restaurant restaurant) async {
    if (!restaurant.assignedUsers.contains(user.uid)) return;
    await _restaurantRef(restaurant.id)
        .collection('members')
        .doc(user.uid)
        .set(_memberCard(user));
  }

  @override
  Future<void> syncCompanyAccess(String userId, Restaurant venue) =>
      _staffRef(venue.companyId!, userId).set({'venueId': venue.id});

  @override
  Future<Company> createCompany(String name, AppUser admin,
      {List<Restaurant> venues = const []}) async {
    final ref = _firestore.collection('companies').doc();
    final data = {
      'id': ref.id,
      'name': name,
      'admins': [admin.uid],
      'adminCards': {admin.uid: _adminCard(admin)},
    };
    final batch = _firestore.batch()..set(ref, data);
    for (final venue in venues) {
      // Como ADMIN ya manda en el local: deja de figurar como dueño y equipo.
      batch.update(_restaurantRef(venue.id), {
        'companyId': ref.id,
        'ownerId': '',
        'assignedUsers': FieldValue.arrayRemove([admin.uid]),
        'userRoles.${admin.uid}': FieldValue.delete(),
        'joinCode': FieldValue.delete(),
      });
    }
    await batch.commit();
    return Company.fromMap(data, ref.id);
  }

  Map<String, dynamic> _adminCard(AppUser user) =>
      {'name': user.name, 'email': user.email};

  @override
  Future<List<Company>> getCompaniesByAdmin(String userId) async {
    final query = await _firestore
        .collection('companies')
        .where('admins', arrayContains: userId)
        .get();
    return [for (final doc in query.docs) Company.fromMap(doc.data(), doc.id)];
  }

  @override
  Future<void> removeCompanyAdmin(String userId, String companyId) =>
      _companyRef(companyId).update({
        'admins': FieldValue.arrayRemove([userId]),
        'adminCards.$userId': FieldValue.delete(),
      });

  Future<List<Invite>> _getInvites(Query<Map<String, dynamic>> query) async {
    final result = await query.get();
    return [for (final doc in result.docs) Invite.fromMap(doc.data())];
  }

  @override
  Future<List<Invite>> getInvitesForEmail(String email) =>
      _getInvites(_invitesRef.where('email', isEqualTo: email.toLowerCase()));

  @override
  Future<List<Invite>> getVenueInvites(String restaurantId) =>
      _getInvites(_invitesRef.where('venueId', isEqualTo: restaurantId));

  @override
  Future<List<Invite>> getAdminInvites(String companyId) =>
      _getInvites(_invitesRef
          .where('companyId', isEqualTo: companyId)
          .where('role', isEqualTo: UserRole.admin.toString()));

  @override
  Future<void> createInvites(List<Invite> invites) async {
    final batch = _firestore.batch();
    for (final invite in invites) {
      batch.set(_invitesRef.doc(invite.id),
          {...invite.toMap(), 'createdAt': FieldValue.serverTimestamp()});
    }
    await batch.commit();
  }

  @override
  Future<void> deleteInvite(Invite invite) =>
      _invitesRef.doc(invite.id).delete();

  @override
  Future<void> acceptInvite(AppUser user, Invite invite) async {
    final batch = _firestore.batch();
    if (invite.venueId case final venueId?) {
      final venue = _restaurantRef(venueId);
      batch
        ..update(venue, {
          'assignedUsers': FieldValue.arrayUnion([user.uid]),
          'userRoles.${user.uid}': invite.role.toString(),
        })
        ..set(venue.collection('members').doc(user.uid), _memberCard(user))
        ..set(_staffRef(invite.companyId, user.uid), {'venueId': venueId});
    } else {
      batch.update(_companyRef(invite.companyId), {
        'admins': FieldValue.arrayUnion([user.uid]),
        'adminCards.${user.uid}': _adminCard(user),
      });
    }
    batch.delete(_invitesRef.doc(invite.id));
    await batch.commit();
  }

  @override
  Future<void> updateRestaurantDetails(Restaurant restaurant) async {
    await _restaurantRef(restaurant.id).update({
      'name': restaurant.name,
      'address': restaurant.address,
      'phoneNumber': restaurant.phoneNumber,
      'managerNotes': restaurant.managerNotes,
      'currency': restaurant.currency,
    });
  }

  @override
  Future<void> deleteRestaurant(Restaurant restaurant) async {
    final restaurantRef = _restaurantRef(restaurant.id);

    for (final sub in const [
      'inventoryItems',
      'itemCosts',
      'logCosts',
      'locations',
      'categories',
      'suppliers',
      'areas',
      'purchaseOrders',
      'orderCosts',
      'monthlyClosures',
      'closureCosts',
      'temperatureLogs',
      'cleaningTasks',
      'products',
      'members',
      'recipes',
      'weeklyMenus',
    ]) {
      final snapshot = await restaurantRef.collection(sub).get();
      await _deleteDocsInBatches(
          snapshot.docs.map((d) => d.reference).toList());
    }

    // Antes que el local: sin él ya nadie podría borrarlas.
    final invites =
        await _invitesRef.where('venueId', isEqualTo: restaurant.id).get();
    await _deleteDocsInBatches(invites.docs.map((d) => d.reference).toList());

    if (restaurant.companyId case final companyId?) {
      await _companyRef(companyId)
          .collection('venues')
          .doc(restaurant.id)
          .delete();
    }

    await restaurantRef.delete();
  }

  Future<void> _deleteDocsInBatches(List<DocumentReference> refs) async {
    for (var i = 0; i < refs.length; i += 400) {
      final chunk = refs.skip(i).take(400);
      final batch = _firestore.batch();
      for (final ref in chunk) {
        batch.delete(ref);
      }
      await batch.commit();
    }
  }

  @override
  Future<void> createProduct(Product product, String restaurantId) async {
    await _productsRef(restaurantId).doc(product.id).set(product.toMap());
  }

  @override
  Future<Product?> getProduct(String productId, String restaurantId) async {
    var doc = await _productsRef(restaurantId).doc(productId).get();
    if (!doc.exists) {
      // Catálogo global anterior: se migra al guardar el producto.
      doc = await _firestore.collection('products').doc(productId).get();
    }
    final data = doc.data();
    return data == null ? null : Product.fromMap(data, doc.id);
  }

  @override
  Future<List<Product>> getAllProducts(String restaurantId) async {
    final query = await _productsRef(restaurantId)
        .where('isArchived', isEqualTo: false)
        .get();
    return query.docs.map((d) => Product.fromMap(d.data(), d.id)).toList();
  }

  @override
  Future<List<Product>> getProductsByCategory(
      String categoryId, String restaurantId) async {
    final query = await _productsRef(restaurantId)
        .where('categoryId', isEqualTo: categoryId)
        .where('isArchived', isEqualTo: false)
        .get();
    return query.docs.map((d) => Product.fromMap(d.data(), d.id)).toList();
  }

  @override
  Future<void> createInventoryItem(InventoryItem item, String restaurantId,
      {ActivityLogEntry? log, Product? product}) {
    final (:open, :costs) = splitCosts(item.toMap(), itemCostFields);
    final batch = _firestore.batch()
      ..set(_itemRef(restaurantId, item.id), open);
    if (costs.values.any((cost) => cost != null)) {
      batch.set(_costsRef(restaurantId).doc(item.id), costs);
    }
    if (product != null) {
      batch.set(_productsRef(restaurantId).doc(product.id), product.toMap());
    }
    return _commitWithLog(batch, log);
  }

  @override
  Future<InventoryItem> getInventoryItem(
      String itemId, String restaurantId) async {
    final DocumentSnapshot doc = await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('inventoryItems')
        .doc(itemId)
        .get();

    if (!doc.exists) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'err_articulo_no_encontrado'));
    }
    return InventoryItem.fromMap(doc.data() as Map<String, dynamic>, doc.id);
  }

  CollectionReference<Map<String, dynamic>> _costsRef(String restaurantId) =>
      _restaurantRef(restaurantId).collection('itemCosts');

  static List<InventoryItem> _itemsOf(
    QuerySnapshot<Map<String, dynamic>> snapshot, {
    required bool withCosts,
  }) =>
      [
        for (final doc in snapshot.docs)
          if (InventoryItem.fromMap(doc.data(), doc.id) case final item)
            withCosts ? item : withoutCosts(item),
      ];

  static Map<String, Map<String, dynamic>> _costsOf(
          QuerySnapshot<Map<String, dynamic>> snapshot) =>
      {for (final doc in snapshot.docs) doc.id: doc.data()};

  @override
  Future<List<InventoryItem>> getInventoryItemsByRestaurant(String restaurantId,
      {bool fromServer = false, bool withCosts = true}) async {
    final source = _source(fromServer);
    final itemsQuery =
        _restaurantRef(restaurantId).collection('inventoryItems').get(source);
    final products = await _watchSharedProducts(restaurantId).first;
    if (!withCosts) {
      return mergeProducts(
          _itemsOf(await itemsQuery, withCosts: false), products);
    }
    final (items, costs) =
        await (itemsQuery, _costsRef(restaurantId).get(source)).wait;
    return mergeProducts(
        mergeCosts(_itemsOf(items, withCosts: true), _costsOf(costs)),
        products);
  }

  @override
  Stream<List<InventoryItem>> watchInventoryItems(String restaurantId,
      {bool withCosts = true}) {
    final items = _restaurantRef(restaurantId)
        .collection('inventoryItems')
        .snapshots()
        .map((snapshot) => _itemsOf(snapshot, withCosts: withCosts));
    return watchWithProducts(
      withCosts
          ? watchWithCosts(
              items, _costsRef(restaurantId).snapshots().map(_costsOf))
          : items,
      _watchSharedProducts(restaurantId),
    );
  }

  static const int _companyRetries = 3;
  static const Duration _companyRetryAfter = Duration(seconds: 3);

  /// Escucha [open], datos de la empresa del local. Vacío ([empty]) si no tiene
  /// empresa.
  ///
  /// Reintenta porque, al entrar por primera vez, el permiso puede llegar un
  /// momento después (ver [syncCompanyAccess]). Mientras tanto da [empty] o,
  /// con [failAtEnd], nada, y si no hay caso termina con el error.
  Stream<T> _watchCompany<T>(
    String restaurantId,
    Stream<T> Function(DocumentReference<Map<String, dynamic>> company) open, {
    required T empty,
    bool failAtEnd = false,
  }) async* {
    final companyId = _companyIds[restaurantId];
    if (companyId == null) {
      yield empty;
      return;
    }
    for (var attempt = 0; attempt <= _companyRetries; attempt++) {
      if (attempt > 0) await Future<void>.delayed(_companyRetryAfter);
      try {
        await for (final value in open(_companyRef(companyId))) {
          yield value;
        }
        return;
      } on FirebaseException catch (e) {
        debugPrint('Non-critical: company data failed: ${e.code}');
        if (!failAtEnd) {
          yield empty;
        } else if (attempt == _companyRetries) {
          rethrow;
        }
      }
    }
  }

  /// Productos de la empresa por id. Sin ellos, cada artículo conserva el
  /// nombre que ya tenía guardado.
  Stream<Map<String, Product>> _watchSharedProducts(String restaurantId) =>
      _watchCompany(
        restaurantId,
        (company) => company.collection('products').snapshots().map(
              (snapshot) => {
                for (final doc in snapshot.docs)
                  doc.id: Product.fromMap(doc.data(), doc.id),
              },
            ),
        empty: const {},
      );

  @override
  Stream<List<CompanyVenue>> watchCompanyVenues(String restaurantId) =>
      _watchCompany(
        restaurantId,
        (company) => company.collection('venues').snapshots().map(
              (snapshot) => [
                for (final doc in snapshot.docs)
                  CompanyVenue.fromMap(doc.data(), doc.id),
              ],
            ),
        empty: const [],
      );

  @override
  Future<void> syncCompanyVenues(
      String companyId, List<CompanyVenue> venues) async {
    final ref = _companyRef(companyId).collection('venues');
    final stored = {
      for (final doc in (await ref.get()).docs) doc.id: doc.data(),
    };
    final batch = _firestore.batch();
    var changed = false;
    for (final venue in venues) {
      if (mapEquals(stored[venue.id], venue.toMap())) continue;
      batch.set(ref.doc(venue.id), venue.toMap());
      changed = true;
    }
    if (changed) await batch.commit();
  }

  static const int _recentTransfers = 50;

  CollectionReference<Map<String, dynamic>> _transfersRef(
          String restaurantId) =>
      _companyRef(_companyIds[restaurantId]!).collection('transfers');

  @override
  Stream<List<StockTransfer>> watchTransfers(String restaurantId) =>
      _watchCompany(
        restaurantId,
        (company) {
          final own = company
              .collection('transfers')
              .where('venueIds', arrayContains: restaurantId);
          Stream<Map<String, StockTransfer>> watch(
                  Query<Map<String, dynamic>> query) =>
              query.snapshots().map((snapshot) => {
                    for (final doc in snapshot.docs)
                      doc.id: StockTransfer.fromMap(doc.data(), doc.id),
                  });
          // Lo pendiente va aparte: no puede perderse por ser viejo.
          return combineLatest(
            watch(own.where('status', isEqualTo: TransferStatus.sent.name)),
            watch(own
                .orderBy('sentAt', descending: true)
                .limit(_recentTransfers)),
            (pending, recent) => [
              ...{...pending, ...recent}.values,
            ]..sort((a, b) => b.sentAt.compareTo(a.sentAt)),
          );
        },
        empty: const [],
        failAtEnd: true,
      );

  CollectionReference<Map<String, dynamic>> _requestsRef(String restaurantId) =>
      _companyRef(_companyIds[restaurantId]!).collection('requests');

  @override
  Stream<List<StockRequest>> watchRequests(String restaurantId) =>
      _watchCompany(
        restaurantId,
        (company) {
          final own = company
              .collection('requests')
              .where('venueIds', arrayContains: restaurantId);
          Stream<Map<String, StockRequest>> watch(
                  Query<Map<String, dynamic>> query) =>
              query.snapshots().map((snapshot) => {
                    for (final doc in snapshot.docs)
                      doc.id: StockRequest.fromMap(doc.data(), doc.id),
                  });
          return combineLatest(
            watch(own.where('status', isEqualTo: RequestStatus.open.name)),
            watch(own
                .orderBy('requestedAt', descending: true)
                .limit(_recentTransfers)),
            (open, recent) => [
              ...{...open, ...recent}.values,
            ]..sort((a, b) => b.requestedAt.compareTo(a.requestedAt)),
          );
        },
        empty: const [],
      );

  @override
  Future<void> createRequest(StockRequest request) =>
      _requestsRef(request.toVenueId).doc(request.id).set(request.toMap());

  /// Los dos locales son de la misma empresa, pero esta sesión pudo leer solo
  /// uno.
  DocumentReference<Map<String, dynamic>> _requestRef(StockRequest request) =>
      _requestsRef(_companyIds[request.fromVenueId] != null
              ? request.fromVenueId
              : request.toVenueId)
          .doc(request.id);

  @override
  Future<void> closeRequest(StockRequest request) =>
      _requestRef(request).update(request.closing);

  @override
  Future<Map<String, List<InventoryItem>>> getCompanyStock(
      String restaurantId, List<String> venueIds) async {
    final products = _watchSharedProducts(restaurantId).first;
    final stock = await Future.wait([
      for (final id in venueIds)
        _restaurantRef(id).collection('inventoryItems').get(),
    ]);
    final shared = await products;
    return {
      for (final (index, id) in venueIds.indexed)
        id: mergeProducts(_itemsOf(stock[index], withCosts: false), shared),
    };
  }

  @override
  Future<void> sendTransfer(
    StockTransfer transfer, {
    StockRequest? request,
    required Map<String, dynamic> itemChanges,
    Map<String, dynamic> costs = const {},
    ActivityLogEntry? log,
  }) {
    final from = transfer.fromVenueId;
    final batch = _firestore.batch()
      ..set(_transfersRef(from).doc(transfer.id), transfer.toMap())
      ..update(_itemRef(from, transfer.itemId), {
        ...itemChanges,
        'quantity': FieldValue.increment(-transfer.quantity),
      });
    if (request != null) batch.update(_requestRef(request), request.closing);
    if (costs.isNotEmpty) {
      batch.set(_costsRef(transfer.toVenueId).doc(transfer.id), costs);
    }
    return _commitWithLog(batch, log);
  }

  @override
  Future<Map<String, dynamic>?> getTransferCosts(
          StockTransfer transfer) async =>
      (await _costsRef(transfer.toVenueId).doc(transfer.id).get()).data();

  @override
  Future<void> receiveTransfer(
    StockTransfer transfer, {
    StockTransfer? returning,
    InventoryItem? created,
    String? itemId,
    Map<String, dynamic> itemChanges = const {},
    ActivityLogEntry? log,
  }) {
    final to = transfer.toVenueId;
    final batch = _firestore.batch()
      ..update(_transfersRef(to).doc(transfer.id), transfer.closing);
    if (returning != null) {
      batch.set(_transfersRef(to).doc(returning.id), returning.toMap());
    }
    if (created != null) {
      // Su precio ya está guardado: lo dejó el origen con este mismo id.
      batch.set(_itemRef(to, created.id),
          splitCosts(created.toMap(), itemCostFields).open);
    } else if (itemId != null) {
      final (:open, :costs) = splitCosts(itemChanges, itemCostFields);
      batch.update(_itemRef(to, itemId), {
        ...open,
        'quantity': FieldValue.increment(transfer.kept),
      });
      if (costs.isNotEmpty) {
        batch
          ..set(_costsRef(to).doc(itemId), costs)
          ..delete(_costsRef(to).doc(transfer.id));
      }
    }
    return _commitWithLog(batch, log);
  }

  @override
  Future<void> cancelTransfer(
    StockTransfer transfer, {
    InventoryItem? restored,
    Map<String, dynamic> itemChanges = const {},
    ActivityLogEntry? log,
  }) {
    final from = transfer.fromVenueId;
    final item = _itemRef(from, transfer.itemId);
    final batch = _firestore.batch()
      ..update(_transfersRef(from).doc(transfer.id), transfer.closing)
      ..delete(_costsRef(transfer.toVenueId).doc(transfer.id));
    if (restored != null) {
      batch.set(item, splitCosts(restored.toMap(), itemCostFields).open);
    } else {
      batch.update(item, {
        ...itemChanges,
        'quantity': FieldValue.increment(transfer.quantity),
      });
    }
    return _commitWithLog(batch, log);
  }

  @override
  Future<void> patchInventoryItem(
    String itemId,
    String restaurantId,
    Map<String, dynamic> changes, {
    double quantityDelta = 0,
    ActivityLogEntry? log,
  }) {
    final batch = _firestore.batch();
    _addItemPatch(batch, restaurantId, itemId, changes, quantityDelta);
    return _commitWithLog(batch, log);
  }

  void _addItemPatch(
    WriteBatch batch,
    String restaurantId,
    String itemId,
    Map<String, dynamic> changes,
    double quantityDelta,
  ) {
    final (:open, :costs) = splitCosts(changes, itemCostFields);
    batch.update(_itemRef(restaurantId, itemId), {
      ...open,
      if (quantityDelta != 0) 'quantity': FieldValue.increment(quantityDelta),
    });
    if (costs.isNotEmpty) {
      batch.set(_costsRef(restaurantId).doc(itemId), costs);
    }
  }

  /// Cuántos pedidos viejos se muestran, además de los que están en camino.
  static const int _recentOrders = 100;

  /// Cada línea recibida son hasta cuatro escrituras y Firestore admite 500
  /// juntas.
  static const int _linesPerBatch = 100;

  CollectionReference<Map<String, dynamic>> _ordersRef(String restaurantId) =>
      _restaurantRef(restaurantId).collection('purchaseOrders');

  CollectionReference<Map<String, dynamic>> _orderCostsRef(
          String restaurantId) =>
      _restaurantRef(restaurantId).collection('orderCosts');

  @override
  Stream<List<SupplierOrder>> watchOrders(String restaurantId,
      {bool withCosts = true}) {
    Stream<Map<String, Map<String, dynamic>>> watch(
            Query<Map<String, dynamic>> query) =>
        query.snapshots().map((snapshot) => {
              for (final doc in snapshot.docs) doc.id: doc.data(),
            });
    Query<Map<String, dynamic>> newest(
            CollectionReference<Map<String, dynamic>> ref, int limit) =>
        ref.orderBy('createdAt', descending: true).limit(limit);

    final orders = _ordersRef(restaurantId);
    final all = combineLatest(
      watch(orders.where('status', isEqualTo: OrderStatus.sent.name)),
      watch(newest(orders, _recentOrders)),
      (open, recent) => {...open, ...recent},
    );
    List<SupplierOrder> build(Map<String, Map<String, dynamic>> found,
            Map<String, Map<String, dynamic>> costs) =>
        [
          for (final MapEntry(key: id, value: data) in found.entries)
            SupplierOrder.fromMap(data, id, costs: costs[id]),
        ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return withCosts
        ? combineLatest(
            all,
            watch(newest(_orderCostsRef(restaurantId), _recentOrders * 2)),
            build)
        : all.map((found) => build(found, const {}));
  }

  @override
  Future<void> createOrder(String restaurantId, SupplierOrder order) {
    final batch = _firestore.batch()
      ..set(_ordersRef(restaurantId).doc(order.id), order.toMap())
      ..set(_orderCostsRef(restaurantId).doc(order.id), order.costs);
    for (final line in order.lines) {
      batch.update(_itemRef(restaurantId, line.itemId), {
        'onShoppingList': false,
        'quantityToBuy': 0,
        'lastUpdated': order.createdAt,
      });
    }
    return batch.commit();
  }

  @override
  Future<void> receiveOrder(
    String restaurantId,
    String orderId,
    List<OrderReceipt> receipts, {
    Map<String, dynamic> orderChanges = const {},
  }) {
    final order = _ordersRef(restaurantId).doc(orderId);
    final orderCosts = _orderCostsRef(restaurantId).doc(orderId);
    final merge = SetOptions(merge: true);
    final commits = <Future<void>>[];
    for (var i = 0; i < receipts.length; i += _linesPerBatch) {
      final chunk = receipts.skip(i).take(_linesPerBatch).toList();
      final isLast = i + _linesPerBatch >= receipts.length;
      final paid = {
        for (final (:receipt, stock: _) in chunk)
          if (receipt.price case final price? when receipt.quantity > 0)
            receipt.line.itemId: {
              'price': price,
              'paid': FieldValue.increment(price * receipt.quantity),
              'pricedQuantity': FieldValue.increment(receipt.quantity),
            },
      };
      final batch = _firestore.batch()
        ..set(
            order,
            {
              // Cerrado, el pedido ya no admite cambios.
              if (isLast) ...orderChanges,
              'lines': {
                for (final (:receipt, stock: _) in chunk)
                  receipt.line.itemId: {
                    if (receipt.quantity > 0)
                      'received': FieldValue.increment(receipt.quantity),
                    if (receipt.closeRest) 'closed': true,
                  },
              },
            },
            merge);
      if (paid.isNotEmpty) batch.set(orderCosts, {'lines': paid}, merge);
      for (final (:receipt, :stock) in chunk) {
        if (stock == null) continue;
        _addItemPatch(batch, restaurantId, receipt.line.itemId, stock.changes,
            stock.added);
        _addLog(batch, stock.log);
      }
      // Sin esperar entre uno y otro: sin conexión quedan todos en cola.
      commits.add(batch.commit());
    }
    return Future.wait(commits);
  }

  @override
  Future<void> cancelOrder(
    String restaurantId,
    SupplierOrder order,
    Map<String, dynamic> closing, {
    Map<String, double> toList = const {},
  }) {
    final batch = _firestore.batch()
      ..update(_ordersRef(restaurantId).doc(order.id), closing);
    for (final MapEntry(key: itemId, value: quantity) in toList.entries) {
      batch.update(_itemRef(restaurantId, itemId), {
        'onShoppingList': true,
        'quantityToBuy': quantity,
        'lastUpdated': Timestamp.now(),
      });
    }
    return batch.commit();
  }

  @override
  Future<void> deleteInventoryItem(String itemId, String restaurantId,
      {ActivityLogEntry? log}) {
    final batch = _firestore.batch()
      ..delete(_itemRef(restaurantId, itemId))
      ..delete(_costsRef(restaurantId).doc(itemId));
    return _commitWithLog(batch, log);
  }

  @override
  Future<void> setShoppingQuantities(
      String restaurantId, Map<String, double> quantityByItemId) async {
    final itemsRef = _restaurantRef(restaurantId).collection('inventoryItems');
    final entries = quantityByItemId.entries.toList();
    for (var i = 0; i < entries.length; i += 400) {
      final batch = _firestore.batch();
      for (final entry in entries.skip(i).take(400)) {
        batch.update(itemsRef.doc(entry.key), {
          'onShoppingList': true,
          'quantityToBuy': entry.value,
          'lastUpdated': Timestamp.now(),
        });
      }
      await batch.commit();
    }
  }

  @override
  Future<int> countInventoryItems(
      String restaurantId, ItemGroup group, String id) async {
    final found = await _restaurantRef(restaurantId)
        .collection('inventoryItems')
        .where(group.field, isEqualTo: id)
        .get(const GetOptions(source: Source.server));
    return found.docs.length;
  }

  @override
  Future<int> moveInventoryItems(
      String restaurantId, ItemGroup group, String from, String to) async {
    // Se buscan en el servidor: la lista en pantalla puede estar atrasada.
    final found = await _restaurantRef(restaurantId)
        .collection('inventoryItems')
        .where(group.field, isEqualTo: from)
        .get(const GetOptions(source: Source.server));
    for (var i = 0; i < found.docs.length; i += 400) {
      final batch = _firestore.batch();
      for (final doc in found.docs.skip(i).take(400)) {
        batch.update(doc.reference, {
          group.field: to,
          'lastUpdated': Timestamp.now(),
        });
      }
      await batch.commit();
    }
    return found.docs.length;
  }

  @override
  Future<List<InventoryLocation>> getLocations(String restaurantId,
      {bool fromServer = false}) async {
    final QuerySnapshot query = await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('locations')
        .get(_source(fromServer));

    return query.docs
        .map((doc) => InventoryLocation.fromMap(
            doc.data() as Map<String, dynamic>, doc.id))
        .toList();
  }

  @override
  Future<void> createLocation(InventoryLocation location) async {
    await _firestore
        .collection('restaurants')
        .doc(location.restaurantId)
        .collection('locations')
        .doc(location.id)
        .set(location.toMap());
  }

  @override
  Future<void> updateLocation(InventoryLocation location) async {
    await _firestore
        .collection('restaurants')
        .doc(location.restaurantId)
        .collection('locations')
        .doc(location.id)
        .set(
          location.toMap()
            ..remove('lastTempCelsius')
            ..remove('lastTempAt'),
          SetOptions(merge: true),
        );
  }

  @override
  Future<void> deleteLocation(String locationId, String restaurantId) async {
    await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('locations')
        .doc(locationId)
        .delete();
  }

  @override
  Future<List<ProductCategory>> getAllCategories(String restaurantId,
      {bool fromServer = false}) async {
    final QuerySnapshot query = await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('categories')
        .orderBy('name')
        .get(_source(fromServer));

    return query.docs
        .map((doc) =>
            ProductCategory.fromMap(doc.data() as Map<String, dynamic>, doc.id))
        .toList();
  }

  @override
  Future<void> createCategory(ProductCategory category) async {
    if (category.restaurantId == null) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_se_necesita_el_local_para_la_categoria'));
    }
    await _firestore
        .collection('restaurants')
        .doc(category.restaurantId!)
        .collection('categories')
        .doc(category.id)
        .set(category.toMap());
  }

  @override
  Future<void> deleteCategory(String categoryId, String restaurantId) async {
    await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('categories')
        .doc(categoryId)
        .delete();
  }

  @override
  Future<void> updateCategory(
      ProductCategory category, String restaurantId) async {
    await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('categories')
        .doc(category.id)
        .update({'name': category.name});
  }

  @override
  Future<List<Supplier>> getSuppliers(String restaurantId) async {
    final query = await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('suppliers')
        .orderBy('name')
        .get();
    return query.docs.map((d) => Supplier.fromMap(d.data(), d.id)).toList();
  }

  @override
  Future<void> saveSupplier(Supplier supplier) async {
    await _firestore
        .collection('restaurants')
        .doc(supplier.restaurantId)
        .collection('suppliers')
        .doc(supplier.id)
        .set(supplier.toMap(), SetOptions(merge: true));
  }

  @override
  Future<void> deleteSupplier(String supplierId, String restaurantId) async {
    await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('suppliers')
        .doc(supplierId)
        .delete();
  }

  CollectionReference<Map<String, dynamic>> _areasRef(String restaurantId) =>
      _restaurantRef(restaurantId).collection('areas');

  @override
  Stream<List<Area>> watchAreas(String restaurantId) =>
      _areasRef(restaurantId).snapshots().map((snapshot) => [
            for (final doc in snapshot.docs) Area.fromMap(doc.data(), doc.id),
          ]);

  @override
  Future<void> saveAreas(String restaurantId, List<Area> areas) {
    final batch = _firestore.batch();
    for (final area in areas) {
      batch.set(_areasRef(restaurantId).doc(area.id), area.toMap());
    }
    return batch.commit();
  }

  @override
  Future<void> deleteArea(String restaurantId, String areaId) =>
      _areasRef(restaurantId).doc(areaId).delete();

  @override
  Future<List<TemperatureLog>> getTemperatureLogs(String restaurantId,
      {int limit = 50}) async {
    final query = await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('temperatureLogs')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .get();
    return query.docs
        .map((d) => TemperatureLog.fromMap(d.data(), d.id))
        .toList();
  }

  @override
  Future<List<TemperatureLog>> getTemperatureLogsBetween(
      String restaurantId, DateTime start, DateTime end) async {
    final query = await _restaurantRef(restaurantId)
        .collection('temperatureLogs')
        .where('timestamp', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('timestamp', isLessThanOrEqualTo: Timestamp.fromDate(end))
        .orderBy('timestamp', descending: true)
        .get();
    return query.docs
        .map((d) => TemperatureLog.fromMap(d.data(), d.id))
        .toList();
  }

  @override
  Future<void> recordTemperature(TemperatureLog log) {
    final restaurant = _restaurantRef(log.restaurantId);
    final batch = _firestore.batch()
      ..set(restaurant.collection('temperatureLogs').doc(log.id), log.toMap())
      ..update(restaurant.collection('locations').doc(log.locationId), {
        'lastTempCelsius': log.temperatureCelsius,
        'lastTempAt': log.timestamp,
      });
    return batch.commit();
  }

  @override
  Future<List<CleaningTask>> getCleaningTasks(String restaurantId) async {
    final query = await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('cleaningTasks')
        .get();
    return query.docs.map((d) => CleaningTask.fromMap(d.data(), d.id)).toList();
  }

  @override
  Future<void> saveCleaningTask(CleaningTask task) async {
    await _firestore
        .collection('restaurants')
        .doc(task.restaurantId)
        .collection('cleaningTasks')
        .doc(task.id)
        .set(task.toMap(), SetOptions(merge: true));
  }

  @override
  Future<void> completeCleaningTask(String taskId, String restaurantId,
      {required Timestamp completedAt,
      required String completedBy,
      ActivityLogEntry? log}) {
    final batch = _firestore.batch()
      ..update(
          _restaurantRef(restaurantId).collection('cleaningTasks').doc(taskId),
          {
            'lastCompletedAt': completedAt,
            'lastCompletedBy': completedBy,
          });
    return _commitWithLog(batch, log);
  }

  @override
  Future<void> deleteCleaningTask(String taskId, String restaurantId) async {
    await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('cleaningTasks')
        .doc(taskId)
        .delete();
  }

  @override
  Future<void> logActivity(ActivityLogEntry logEntry) async {
    await _firestore
        .collection('activityLog')
        .doc(logEntry.id)
        .set(logEntry.toMap());
  }

  @override
  Future<Map<String, double>> getRecordedLosses(
      String restaurantId, DateTime start, DateTime end) async {
    final query = await _restaurantRef(restaurantId)
        .collection('logCosts')
        .where('timestamp', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('timestamp', isLessThanOrEqualTo: Timestamp.fromDate(end))
        .get();
    return {
      for (final doc in query.docs)
        if (doc.data()['estimatedLoss'] case final num loss)
          doc.id: loss.toDouble(),
    };
  }

  @override
  Future<List<ActivityLogEntry>> getActivityLogs({
    String? restaurantId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    Query query = _firestore.collection('activityLog');

    if (restaurantId != null) {
      query = query.where('restaurantId', isEqualTo: restaurantId);
    }

    if (startDate != null) {
      query = query.where('timestamp',
          isGreaterThanOrEqualTo: Timestamp.fromDate(startDate));
    }

    if (endDate != null) {
      query = query.where('timestamp',
          isLessThanOrEqualTo: Timestamp.fromDate(endDate));
    }

    query = query.orderBy('timestamp', descending: true);

    final QuerySnapshot querySnapshot = await query.get();

    return querySnapshot.docs
        .map((doc) => ActivityLogEntry.fromMap(
            doc.data() as Map<String, dynamic>, doc.id))
        .toList();
  }

  @override
  Future<String> uploadImage(
    Uint8List imageBytes,
    String path, {
    String contentType = 'image/jpeg',
  }) async {
    try {
      final Reference storageReference =
          FirebaseStorage.instance.ref().child(path);
      final UploadTask uploadTask = storageReference.putData(
        imageBytes,
        SettableMetadata(contentType: contentType),
      );
      final TaskSnapshot taskSnapshot = await uploadTask;
      return await taskSnapshot.ref.getDownloadURL();
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_subir_la_imagen', {'error': '$e'}));
    }
  }

  @override
  Future<void> saveMonthlyClosure(String restaurantId, MonthlyClosure closure) {
    final venue = _restaurantRef(restaurantId);
    final costs = closure.costs;
    return (_firestore.batch()
          ..set(venue.collection('monthlyClosures').doc(closure.id),
              closure.toMap())
          ..set(venue.collection('closureCosts').doc(closure.id),
              (costs ?? const ClosureCosts()).toMap()))
        .commit();
  }

  @override
  Future<MonthlyClosure?> getMonthlyClosure(String restaurantId, DateTime month,
      {required bool withCosts}) async {
    const fromServer = GetOptions(source: Source.server);
    final venue = _restaurantRef(restaurantId);
    final id = MonthlyClosure.idOf(month);
    final saved =
        await venue.collection('monthlyClosures').doc(id).get(fromServer);
    final data = saved.data();
    if (data == null) return null;
    final costs = withCosts
        ? await venue.collection('closureCosts').doc(id).get(fromServer)
        : null;
    return MonthlyClosure.fromMap(data, month, costs: costs?.data());
  }
}
