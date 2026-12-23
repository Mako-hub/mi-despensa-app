import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'dart:typed_data';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/default_locations.dart';

class FirebaseFirestoreService implements FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  @override
  Future<void> createUser(AppUser user) async {
    await _firestore.collection('users').doc(user.uid).set(user.toMap());
  }

  @override
  Future<AppUser> getUser(String userId) async {
    final DocumentSnapshot doc =
        await _firestore.collection('users').doc(userId).get();
    if (!doc.exists) {
      throw Exception('User not found');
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
  Future<List<AppUser>> getUsersByRestaurant(String restaurantId) async {
    final QuerySnapshot query = await _firestore
        .collection('users')
        .where('assignedRestaurants', arrayContains: restaurantId)
        .get();
    return query.docs
        .map((doc) =>
            AppUser.fromMap(doc.data() as Map<String, dynamic>, doc.id))
        .toList();
  }

  @override
  Future<void> removeUserFromRestaurant(
      String userId, String restaurantId) async {
    final batch = _firestore.batch();
    final userRef = _firestore.collection('users').doc(userId);
    final restaurantRef =
        _firestore.collection('restaurants').doc(restaurantId);

    batch.update(userRef, {
      'assignedRestaurants': FieldValue.arrayRemove([restaurantId]),
    });
    batch.update(restaurantRef, {
      'assignedUsers': FieldValue.arrayRemove([userId]),
      'userRoles.$userId': FieldValue.delete(),
    });

    await batch.commit();
  }

  @override
  Future<void> updateUserRoleInRestaurant(
      String userId, String restaurantId, UserRole newRole) async {
    final batch = _firestore.batch();
    final restaurantRef =
        _firestore.collection('restaurants').doc(restaurantId);
    final userRef = _firestore.collection('users').doc(userId);

    batch.update(restaurantRef, {
      'userRoles.$userId': newRole.toString(),
    });

    final userDoc = await userRef.get();
    if (userDoc.exists) {
      final data = userDoc.data() as Map<String, dynamic>;
      final currentRole = AppUser.parseUserRole(data['role']?.toString());
      final assigned = List<String>.from(data['assignedRestaurants'] ?? []);
      if (assigned.length <= 1 &&
          currentRole != UserRole.admin &&
          currentRole != UserRole.owner) {
        batch.update(userRef, {'role': newRole.toString()});
      }
    }

    await batch.commit();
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
    await restaurantRef.set({
      ...restaurant.toMap(),
      'locationsInitialized': true,
    });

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
    final DocumentSnapshot doc =
        await _firestore.collection('restaurants').doc(restaurantId).get();
    if (!doc.exists) {
      throw Exception('Restaurant not found');
    }
    return Restaurant.fromMap(doc.data() as Map<String, dynamic>, doc.id);
  }

  @override
  Future<List<Restaurant>> getRestaurantsByUser(String userId) async {
    final QuerySnapshot query = await _firestore
        .collection('restaurants')
        .where('assignedUsers', arrayContains: userId)
        .get();

    return query.docs
        .map((doc) =>
            Restaurant.fromMap(doc.data() as Map<String, dynamic>, doc.id))
        .toList();
  }

  @override
  Future<Restaurant?> getRestaurantByJoinCode(String joinCode) async {
    final QuerySnapshot query = await _firestore
        .collection('restaurants')
        .where('joinCode', isEqualTo: joinCode.toUpperCase())
        .limit(1)
        .get();

    if (query.docs.isEmpty) return null;
    return Restaurant.fromMap(
        query.docs.first.data() as Map<String, dynamic>, query.docs.first.id);
  }

  @override
  Future<void> updateRestaurant(Restaurant restaurant) async {
    await _firestore
        .collection('restaurants')
        .doc(restaurant.id)
        .set(restaurant.toMap(), SetOptions(merge: true));
  }

  @override
  Future<void> deleteRestaurant(String restaurantId) async {
    final restaurantRef =
        _firestore.collection('restaurants').doc(restaurantId);

    for (final sub in const [
      'inventoryItems',
      'locations',
      'categories',
      'suppliers',
      'temperatureLogs',
      'cleaningTasks',
    ]) {
      final snapshot = await restaurantRef.collection(sub).get();
      await _deleteDocsInBatches(
          snapshot.docs.map((d) => d.reference).toList());
    }

    final usersSnapshot = await _firestore
        .collection('users')
        .where('assignedRestaurants', arrayContains: restaurantId)
        .get();

    if (usersSnapshot.docs.isNotEmpty) {
      for (var i = 0; i < usersSnapshot.docs.length; i += 400) {
        final chunk = usersSnapshot.docs.skip(i).take(400);
        final batch = _firestore.batch();
        for (final doc in chunk) {
          batch.update(doc.reference, {
            'assignedRestaurants': FieldValue.arrayRemove([restaurantId]),
          });
        }
        await batch.commit();
      }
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
  Future<void> createProduct(Product product) async {
    await _firestore
        .collection('products')
        .doc(product.id)
        .set(product.toMap());
  }

  @override
  Future<Product> getProduct(String productId) async {
    final DocumentSnapshot doc =
        await _firestore.collection('products').doc(productId).get();
    if (!doc.exists) {
      throw Exception('Product not found');
    }
    return Product.fromMap(doc.data() as Map<String, dynamic>, doc.id);
  }

  @override
  Future<List<Product>> getAllProducts() async {
    final QuerySnapshot query = await _firestore
        .collection('products')
        .where('isArchived', isEqualTo: false)
        .get();

    return query.docs
        .map((doc) =>
            Product.fromMap(doc.data() as Map<String, dynamic>, doc.id))
        .toList();
  }

  @override
  Future<List<Product>> getProductsByCategory(
      String categoryId, String restaurantId) async {
    final QuerySnapshot query = await _firestore
        .collection('products')
        .where('categoryId', isEqualTo: categoryId)
        .where('isArchived', isEqualTo: false)
        .get();

    return query.docs
        .map((doc) =>
            Product.fromMap(doc.data() as Map<String, dynamic>, doc.id))
        .toList();
  }

  @override
  Future<void> createInventoryItem(
      InventoryItem item, String restaurantId) async {
    await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('inventoryItems')
        .doc(item.id)
        .set(item.toMap());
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
      throw Exception('Inventory item not found');
    }
    return InventoryItem.fromMap(doc.data() as Map<String, dynamic>, doc.id);
  }

  @override
  Future<List<InventoryItem>> getInventoryItemsByRestaurant(
      String restaurantId) async {
    final QuerySnapshot query = await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('inventoryItems')
        .get();

    return query.docs
        .map((doc) =>
            InventoryItem.fromMap(doc.data() as Map<String, dynamic>, doc.id))
        .toList();
  }

  @override
  Stream<List<InventoryItem>> watchInventoryItems(String restaurantId) {
    return _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('inventoryItems')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => InventoryItem.fromMap(doc.data(), doc.id))
            .toList());
  }

  @override
  Future<void> updateInventoryItem(
      InventoryItem item, String restaurantId) async {
    await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('inventoryItems')
        .doc(item.id)
        .set(item.toMap(), SetOptions(merge: true));
  }

  @override
  Future<void> deleteInventoryItem(String itemId, String restaurantId) async {
    await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('inventoryItems')
        .doc(itemId)
        .delete();
  }

  @override
  Future<List<InventoryLocation>> getLocations(String restaurantId) async {
    final QuerySnapshot query = await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('locations')
        .get();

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
        .set(location.toMap(), SetOptions(merge: true));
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
  Future<List<ProductCategory>> getAllCategories(String restaurantId) async {
    final QuerySnapshot query = await _firestore
        .collection('restaurants')
        .doc(restaurantId)
        .collection('categories')
        .orderBy('name')
        .get();

    return query.docs
        .map((doc) =>
            ProductCategory.fromMap(doc.data() as Map<String, dynamic>, doc.id))
        .toList();
  }

  @override
  Future<void> createCategory(ProductCategory category) async {
    if (category.restaurantId == null) {
      throw Exception('Restaurant ID is required for category');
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
  Future<void> updateCategory(ProductCategory category, String restaurantId) async {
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
  Future<void> addTemperatureLog(TemperatureLog log) async {
    await _firestore
        .collection('restaurants')
        .doc(log.restaurantId)
        .collection('temperatureLogs')
        .doc(log.id)
        .set(log.toMap());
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
      throw Exception('Image upload failed: $e');
    }
  }
}
