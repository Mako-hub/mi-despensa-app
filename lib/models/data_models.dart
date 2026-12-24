import 'package:cloud_firestore/cloud_firestore.dart';

enum UserRole {
  admin,
  owner,
  globalManager,
  restaurantManager,
  employee,
  viewer
}

enum ItemType {
  consumable,
  utensil,
  equipment,
  cleaning,
}

enum EquipmentStatus {
  available,
  inUse,
  maintenance,
  retired,
}

class AppUser {
  final String uid;
  final String? email;
  final String? name;
  final UserRole role;
  final List<String> assignedRestaurants;

  AppUser({
    required this.uid,
    this.email,
    this.name,
    required this.role,
    required this.assignedRestaurants,
  });

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'email': email,
      'name': name,
      'role': role.toString(),
      'assignedRestaurants': assignedRestaurants,
    };
  }

  static AppUser fromMap(Map<String, dynamic> map, String uid) {
    return AppUser(
      uid: uid,
      email: map['email'],
      name: map['name'],
      role: parseUserRole(map['role']?.toString()),
      assignedRestaurants: List<String>.from(map['assignedRestaurants'] ?? []),
    );
  }

  static UserRole parseUserRole(String? roleString) {
    switch (roleString) {
      case 'UserRole.admin':
        return UserRole.admin;
      case 'UserRole.owner':
        return UserRole.owner;
      case 'UserRole.globalManager':
        return UserRole.globalManager;
      case 'UserRole.restaurantManager':
        return UserRole.restaurantManager;
      case 'UserRole.employee':
        return UserRole.employee;
      case 'UserRole.viewer':
        return UserRole.viewer;
      default:
        return UserRole.viewer;
    }
  }
}

class Restaurant {
  final String id;
  final String name;
  final String address;
  final String? phoneNumber;
  final String? managerNotes;

  /// Empresa dueña del local; null en los anteriores a que existieran.
  final String? companyId;

  /// Dueño de un local sin empresa. En los demás está vacío: mandan sus ADMIN.
  final String ownerId;
  final List<String> assignedUsers;
  final Map<String, String> userRoles; // {uid: role_string}
  final bool locationsInitialized;

  /// Código de moneda (ej. CHF); null si todavía no se eligió.
  final String? currency;

  Restaurant({
    required this.id,
    required this.name,
    required this.address,
    this.phoneNumber,
    this.managerNotes,
    this.companyId,
    required this.ownerId,
    required this.assignedUsers,
    required this.userRoles,
    this.locationsInitialized = false,
    this.currency,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'address': address,
      'phoneNumber': phoneNumber,
      'managerNotes': managerNotes,
      'companyId': companyId,
      'ownerId': ownerId,
      'assignedUsers': assignedUsers,
      'userRoles': userRoles,
      'locationsInitialized': locationsInitialized,
      'currency': currency,
    };
  }

  static Restaurant fromMap(Map<String, dynamic> map, String id) {
    return Restaurant(
      id: id,
      name: map['name'] ?? '',
      address: map['address'] ?? '',
      phoneNumber: map['phoneNumber'],
      managerNotes: map['managerNotes'],
      companyId: map['companyId'] as String?,
      ownerId: map['ownerId'] ?? '',
      assignedUsers: List<String>.from(map['assignedUsers'] ?? []),
      userRoles: Map<String, String>.from(map['userRoles'] ?? {}),
      locationsInitialized: map['locationsInitialized'] ?? false,
      currency: map['currency'] as String?,
    );
  }

  UserRole? roleForUser(String uid) {
    if (ownerId == uid) return UserRole.owner;
    final raw = userRoles[uid];
    if (raw == null) return null;
    return AppUser.parseUserRole(raw);
  }

  /// El teléfono, las notas y la moneda usan funciones para poder vaciarlos.
  Restaurant copyWith({
    String? name,
    String? address,
    String? Function()? phoneNumber,
    String? Function()? managerNotes,
    String? ownerId,
    List<String>? assignedUsers,
    Map<String, String>? userRoles,
    bool? locationsInitialized,
    String? Function()? currency,
  }) {
    return Restaurant(
      id: id,
      name: name ?? this.name,
      address: address ?? this.address,
      phoneNumber: phoneNumber == null ? this.phoneNumber : phoneNumber(),
      managerNotes: managerNotes == null ? this.managerNotes : managerNotes(),
      companyId: companyId,
      ownerId: ownerId ?? this.ownerId,
      assignedUsers: assignedUsers ?? this.assignedUsers,
      userRoles: userRoles ?? this.userRoles,
      locationsInitialized: locationsInitialized ?? this.locationsInitialized,
      currency: currency == null ? this.currency : currency(),
    );
  }
}

/// Empresa: agrupa locales. Sus ADMIN mandan en todos ellos.
class Company {
  final String id;
  final String name;
  final List<AppUser> admins;

  const Company({required this.id, required this.name, required this.admins});

  static Company fromMap(Map<String, dynamic> map, String id) {
    final cards = Map<String, dynamic>.from(map['adminCards'] ?? {});
    return Company(
      id: id,
      name: map['name'] ?? '',
      admins: [
        for (final uid in List<String>.from(map['admins'] ?? []))
          AppUser(
            uid: uid,
            name: cards[uid]?['name'] as String?,
            email: cards[uid]?['email'] as String?,
            role: UserRole.admin,
            assignedRestaurants: const [],
          ),
      ],
    );
  }

  bool hasAdmin(String uid) => admins.any((admin) => admin.uid == uid);
}

/// Invitación para un correo: a un local con un rol o, sin local, a ser ADMIN
/// de la empresa. Se borra al aceptarla.
class Invite {
  static final _emailPattern = RegExp(r'^[^\s@/]+@[^\s@/]+\.[^\s@/]+$');

  final String companyId;
  final String companyName;
  final String? venueId;
  final String? venueName;
  final UserRole role;
  final String email;
  final String invitedBy;

  const Invite({
    required this.companyId,
    required this.companyName,
    this.venueId,
    this.venueName,
    required this.role,
    required this.email,
    required this.invitedBy,
  });

  /// Las reglas la buscan por este id, así que hay una por correo y destino.
  String get id => '${venueId ?? companyId}_$email';

  /// Local o empresa a la que da acceso.
  String get place => venueName ?? companyName;

  /// Correo en minúsculas, como lo guarda la cuenta; null si no es válido. Sin
  /// barras: forma parte del id del documento.
  static String? normalizeEmail(String text) {
    final email = text.trim().toLowerCase();
    return _emailPattern.hasMatch(email) ? email : null;
  }

  Map<String, dynamic> toMap() => {
        'companyId': companyId,
        'companyName': companyName,
        'venueId': venueId,
        'venueName': venueName,
        'role': role.toString(),
        'email': email,
        'invitedBy': invitedBy,
      };

  static Invite fromMap(Map<String, dynamic> map) => Invite(
        companyId: map['companyId'] ?? '',
        companyName: map['companyName'] ?? '',
        venueId: map['venueId'] as String?,
        venueName: map['venueName'] as String?,
        role: AppUser.parseUserRole(map['role']?.toString()),
        email: map['email'] ?? '',
        invitedBy: map['invitedBy'] ?? '',
      );
}

class Product {
  final String id;
  final String name;
  final String? description;
  final String? sku;
  final String? barcode;
  final String? imageUrl;
  final String? brand;
  final String? supplierId;
  final List<String>? tags;
  final List<String>? allergens;
  final String? categoryId;

  /// Cada local tiene sus categorías: en otro se la busca por nombre.
  final String? categoryName;
  final String unit;
  final bool isArchived;

  Product({
    required this.id,
    required this.name,
    this.description,
    this.sku,
    this.barcode,
    this.imageUrl,
    this.brand,
    this.supplierId,
    this.tags,
    this.allergens,
    this.categoryId,
    this.categoryName,
    required this.unit,
    required this.isArchived,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'sku': sku,
      'barcode': barcode,
      'imageUrl': imageUrl,
      'brand': brand,
      'supplierId': supplierId,
      'tags': tags,
      'allergens': allergens,
      'categoryId': categoryId,
      'categoryName': categoryName,
      'unit': unit,
      'isArchived': isArchived,
    };
  }

  static Product fromMap(Map<String, dynamic> map, String id) {
    return Product(
      id: id,
      name: map['name'] ?? '',
      description: map['description'],
      sku: map['sku'],
      barcode: map['barcode'],
      imageUrl: map['imageUrl'],
      brand: map['brand'],
      supplierId: map['supplierId'],
      tags: List<String>.from(map['tags'] ?? []),
      allergens:
          map['allergens'] != null ? List<String>.from(map['allergens']) : null,
      categoryId: map['categoryId'],
      categoryName: map['categoryName'],
      unit: map['unit'] ?? 'Unidades',
      isArchived: map['isArchived'] ?? false,
    );
  }

  Product copyWith({
    String? id,
    String? name,
    String? description,
    String? sku,
    String? barcode,
    String? imageUrl,
    String? brand,
    String? supplierId,
    List<String>? tags,
    List<String>? allergens,
    String? categoryId,
    String? categoryName,
    String? unit,
    bool? isArchived,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      imageUrl: imageUrl ?? this.imageUrl,
      brand: brand ?? this.brand,
      supplierId: supplierId ?? this.supplierId,
      tags: tags ?? this.tags,
      allergens: allergens ?? this.allergens,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      unit: unit ?? this.unit,
      isArchived: isArchived ?? this.isArchived,
    );
  }
}

class ProductCategory {
  final String id;
  final String name;
  final String? description;
  final String? parentCategoryId;
  final String? restaurantId;

  ProductCategory({
    required this.id,
    required this.name,
    this.description,
    this.parentCategoryId,
    this.restaurantId,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'parentCategoryId': parentCategoryId,
      'restaurantId': restaurantId,
    };
  }

  static ProductCategory fromMap(Map<String, dynamic> map, String id) {
    return ProductCategory(
      id: id,
      name: map['name'] ?? '',
      description: map['description'],
      parentCategoryId: map['parentCategoryId'],
      restaurantId: map['restaurantId'],
    );
  }
}

class InventoryItem {
  final String id;
  final String productId;
  final String productName;
  final String? productImageUrl;
  final String? productBarcode;
  final String productUnit;
  final double quantity;
  final String inventoryUnit;
  final double? conversionFactorToProductUnit;
  final double minimumStockLevel;
  final double? maximumStockLevel;
  final double? averageCostPrice;
  final double? lastPurchasePrice;
  final Timestamp? expiryDate;
  final String? locationId;
  final String? subLocation;
  final String? station;
  final String? categoryId;
  final String? supplierId;
  final ItemType itemType;
  final EquipmentStatus? equipmentStatus;
  final String? technicalNotes;

  /// Falla que lo tiene en el taller. Aparte de la ficha, para no pisarla.
  final String? issueNotes;
  final bool isOutOfService86;
  final String? inventoryNotes;
  final bool onShoppingList;
  final double? quantityToBuy;
  final Timestamp? lastStockTakeDate;
  final Timestamp lastUpdated;

  InventoryItem({
    required this.id,
    required this.productId,
    required this.productName,
    this.productImageUrl,
    this.productBarcode,
    required this.productUnit,
    required this.quantity,
    required this.inventoryUnit,
    this.conversionFactorToProductUnit,
    required this.minimumStockLevel,
    this.maximumStockLevel,
    this.averageCostPrice,
    this.lastPurchasePrice,
    this.expiryDate,
    this.locationId,
    this.subLocation,
    this.station,
    this.categoryId,
    this.supplierId,
    this.itemType = ItemType.consumable,
    this.equipmentStatus,
    this.technicalNotes,
    this.issueNotes,
    this.isOutOfService86 = false,
    this.inventoryNotes,
    required this.onShoppingList,
    this.quantityToBuy,
    this.lastStockTakeDate,
    required this.lastUpdated,
  });

  static ItemType parseItemType(String? raw) {
    switch (raw) {
      case 'ItemType.utensil':
      case 'utensil':
        return ItemType.utensil;
      case 'ItemType.equipment':
      case 'equipment':
        return ItemType.equipment;
      case 'ItemType.cleaning':
      case 'cleaning':
        return ItemType.cleaning;
      case 'ItemType.consumable':
      case 'consumable':
      default:
        return ItemType.consumable;
    }
  }

  static EquipmentStatus? parseEquipmentStatus(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    switch (raw) {
      case 'EquipmentStatus.available':
      case 'available':
        return EquipmentStatus.available;
      case 'EquipmentStatus.inUse':
      case 'inUse':
        return EquipmentStatus.inUse;
      case 'EquipmentStatus.maintenance':
      case 'maintenance':
        return EquipmentStatus.maintenance;
      case 'EquipmentStatus.retired':
      case 'retired':
        return EquipmentStatus.retired;
      default:
        return null;
    }
  }

  bool get isAsset =>
      itemType == ItemType.utensil || itemType == ItemType.equipment;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'productId': productId,
      'productName': productName,
      'productImageUrl': productImageUrl,
      'productBarcode': productBarcode,
      'productUnit': productUnit,
      'quantity': quantity,
      'inventoryUnit': inventoryUnit,
      'conversionFactorToProductUnit': conversionFactorToProductUnit,
      'minimumStockLevel': minimumStockLevel,
      'maximumStockLevel': maximumStockLevel,
      'averageCostPrice': averageCostPrice,
      'lastPurchasePrice': lastPurchasePrice,
      'expiryDate': expiryDate,
      'locationId': locationId,
      'subLocation': subLocation,
      'station': station,
      'categoryId': categoryId,
      'supplierId': supplierId,
      'itemType': itemType.name,
      'equipmentStatus': equipmentStatus?.name,
      'technicalNotes': technicalNotes,
      'issueNotes': issueNotes,
      'isOutOfService86': isOutOfService86,
      'inventoryNotes': inventoryNotes,
      'onShoppingList': onShoppingList,
      'quantityToBuy': quantityToBuy,
      'lastStockTakeDate': lastStockTakeDate,
      'lastUpdated': lastUpdated,
    };
  }

  static InventoryItem fromMap(Map<String, dynamic> map, String id) {
    return InventoryItem(
      id: id,
      productId: map['productId'] ?? '',
      productName: map['productName'] ?? '',
      productImageUrl: map['productImageUrl'],
      productBarcode: map['productBarcode'],
      productUnit: map['productUnit'] ?? 'Unidades',
      quantity: (map['quantity'] as num?)?.toDouble() ?? 0.0,
      inventoryUnit: map['inventoryUnit'] ?? 'Unidades',
      conversionFactorToProductUnit:
          (map['conversionFactorToProductUnit'] as num?)?.toDouble(),
      minimumStockLevel: (map['minimumStockLevel'] as num?)?.toDouble() ?? 0.0,
      maximumStockLevel: (map['maximumStockLevel'] as num?)?.toDouble(),
      averageCostPrice: (map['averageCostPrice'] as num?)?.toDouble(),
      lastPurchasePrice: (map['lastPurchasePrice'] as num?)?.toDouble(),
      expiryDate: map['expiryDate'],
      locationId: map['locationId'],
      subLocation: map['subLocation'],
      station: map['station'],
      categoryId: map['categoryId'],
      supplierId: map['supplierId'],
      itemType: parseItemType(map['itemType']?.toString()),
      equipmentStatus: parseEquipmentStatus(map['equipmentStatus']?.toString()),
      technicalNotes: map['technicalNotes'],
      issueNotes: map['issueNotes'],
      isOutOfService86: map['isOutOfService86'] ?? false,
      inventoryNotes: map['inventoryNotes'],
      onShoppingList: map['onShoppingList'] ?? false,
      quantityToBuy: (map['quantityToBuy'] as num?)?.toDouble(),
      lastStockTakeDate: map['lastStockTakeDate'],
      lastUpdated: map['lastUpdated'] ?? Timestamp.now(),
    );
  }

  InventoryItem copyWith({
    String? id,
    String? productId,
    String? productName,
    String? productImageUrl,
    String? productBarcode,
    String? productUnit,
    double? quantity,
    String? inventoryUnit,
    double? conversionFactorToProductUnit,
    double? minimumStockLevel,
    double? maximumStockLevel,
    double? averageCostPrice,
    double? lastPurchasePrice,
    Timestamp? expiryDate,
    String? locationId,
    String? subLocation,
    String? station,
    String? categoryId,
    String? supplierId,
    ItemType? itemType,
    EquipmentStatus? equipmentStatus,
    String? technicalNotes,
    bool? isOutOfService86,
    String? inventoryNotes,
    bool? onShoppingList,
    double? quantityToBuy,
    Timestamp? lastStockTakeDate,
    Timestamp? lastUpdated,
  }) {
    return InventoryItem(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      productImageUrl: productImageUrl ?? this.productImageUrl,
      productBarcode: productBarcode ?? this.productBarcode,
      productUnit: productUnit ?? this.productUnit,
      quantity: quantity ?? this.quantity,
      inventoryUnit: inventoryUnit ?? this.inventoryUnit,
      conversionFactorToProductUnit:
          conversionFactorToProductUnit ?? this.conversionFactorToProductUnit,
      minimumStockLevel: minimumStockLevel ?? this.minimumStockLevel,
      maximumStockLevel: maximumStockLevel ?? this.maximumStockLevel,
      averageCostPrice: averageCostPrice ?? this.averageCostPrice,
      lastPurchasePrice: lastPurchasePrice ?? this.lastPurchasePrice,
      expiryDate: expiryDate ?? this.expiryDate,
      locationId: locationId ?? this.locationId,
      subLocation: subLocation ?? this.subLocation,
      station: station ?? this.station,
      categoryId: categoryId ?? this.categoryId,
      supplierId: supplierId ?? this.supplierId,
      itemType: itemType ?? this.itemType,
      equipmentStatus: equipmentStatus ?? this.equipmentStatus,
      technicalNotes: technicalNotes ?? this.technicalNotes,
      issueNotes: issueNotes,
      isOutOfService86: isOutOfService86 ?? this.isOutOfService86,
      inventoryNotes: inventoryNotes ?? this.inventoryNotes,
      onShoppingList: onShoppingList ?? this.onShoppingList,
      quantityToBuy: quantityToBuy ?? this.quantityToBuy,
      lastStockTakeDate: lastStockTakeDate ?? this.lastStockTakeDate,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }
}

class InventoryLocation {
  final String id;
  final String name;
  final String? description;
  final String restaurantId;
  final bool isColdStorage;
  final double? minTempCelsius;
  final double? maxTempCelsius;
  final double? lastTempCelsius;
  final Timestamp? lastTempAt;

  InventoryLocation({
    required this.id,
    required this.name,
    this.description,
    required this.restaurantId,
    this.isColdStorage = false,
    this.minTempCelsius,
    this.maxTempCelsius,
    this.lastTempCelsius,
    this.lastTempAt,
  });

  bool isTemperatureInRange(double temp) {
    if (minTempCelsius != null && temp < minTempCelsius!) return false;
    if (maxTempCelsius != null && temp > maxTempCelsius!) return false;
    return true;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'restaurantId': restaurantId,
      'isColdStorage': isColdStorage,
      'minTempCelsius': minTempCelsius,
      'maxTempCelsius': maxTempCelsius,
      'lastTempCelsius': lastTempCelsius,
      'lastTempAt': lastTempAt,
    };
  }

  static InventoryLocation fromMap(Map<String, dynamic> map, String id) {
    final name = (map['name'] ?? '').toString();
    final lower = name.toLowerCase();
    final inferredCold = lower.contains('heladera') ||
        lower.contains('freezer') ||
        lower.contains('cámara') ||
        lower.contains('camara') ||
        lower.contains('congel') ||
        lower.contains('refriger');
    final isCold = map['isColdStorage'] ?? inferredCold;
    final defaultMin = (lower.contains('freezer') || lower.contains('congel'))
        ? -22.0
        : (isCold ? 0.0 : null);
    final defaultMax = (lower.contains('freezer') || lower.contains('congel'))
        ? -18.0
        : (isCold ? 4.0 : null);

    return InventoryLocation(
      id: id,
      name: name,
      description: map['description'],
      restaurantId: map['restaurantId'] ?? '',
      isColdStorage: isCold,
      minTempCelsius: (map['minTempCelsius'] as num?)?.toDouble() ?? defaultMin,
      maxTempCelsius: (map['maxTempCelsius'] as num?)?.toDouble() ?? defaultMax,
      lastTempCelsius: (map['lastTempCelsius'] as num?)?.toDouble(),
      lastTempAt: map['lastTempAt'],
    );
  }

  InventoryLocation copyWith({
    String? name,
    String? description,
    bool? isColdStorage,
    double? minTempCelsius,
    double? maxTempCelsius,
    double? lastTempCelsius,
    Timestamp? lastTempAt,
  }) {
    return InventoryLocation(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      restaurantId: restaurantId,
      isColdStorage: isColdStorage ?? this.isColdStorage,
      minTempCelsius: minTempCelsius ?? this.minTempCelsius,
      maxTempCelsius: maxTempCelsius ?? this.maxTempCelsius,
      lastTempCelsius: lastTempCelsius ?? this.lastTempCelsius,
      lastTempAt: lastTempAt ?? this.lastTempAt,
    );
  }
}

class Supplier {
  final String id;
  final String name;
  final String? phone;
  final String? email;
  final String? category;
  final String? notes;
  final String restaurantId;

  Supplier({
    required this.id,
    required this.name,
    this.phone,
    this.email,
    this.category,
    this.notes,
    required this.restaurantId,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'email': email,
      'category': category,
      'notes': notes,
      'restaurantId': restaurantId,
    };
  }

  static Supplier fromMap(Map<String, dynamic> map, String id) {
    return Supplier(
      id: id,
      name: map['name'] ?? '',
      phone: map['phone'],
      email: map['email'],
      category: map['category'],
      notes: map['notes'],
      restaurantId: map['restaurantId'] ?? '',
    );
  }
}

class TemperatureLog {
  final String id;
  final String locationId;
  final String locationName;
  final double temperatureCelsius;
  final bool isInRange;
  final String? notes;
  final String recordedBy;
  final Timestamp timestamp;
  final String restaurantId;

  TemperatureLog({
    required this.id,
    required this.locationId,
    required this.locationName,
    required this.temperatureCelsius,
    required this.isInRange,
    this.notes,
    required this.recordedBy,
    required this.timestamp,
    required this.restaurantId,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'locationId': locationId,
      'locationName': locationName,
      'temperatureCelsius': temperatureCelsius,
      'isInRange': isInRange,
      'notes': notes,
      'recordedBy': recordedBy,
      'timestamp': timestamp,
      'restaurantId': restaurantId,
    };
  }

  static TemperatureLog fromMap(Map<String, dynamic> map, String id) {
    return TemperatureLog(
      id: id,
      locationId: map['locationId'] ?? '',
      locationName: map['locationName'] ?? '',
      temperatureCelsius:
          (map['temperatureCelsius'] as num?)?.toDouble() ?? 0.0,
      isInRange: map['isInRange'] ?? true,
      notes: map['notes'],
      recordedBy: map['recordedBy'] ?? 'Sistema',
      timestamp: map['timestamp'] ?? Timestamp.now(),
      restaurantId: map['restaurantId'] ?? '',
    );
  }
}

class CleaningTask {
  final String id;
  final String title;
  final String zone;
  final String frequency; // shift, daily, weekly, monthly
  final String? chemicalNotes;
  final Timestamp? lastCompletedAt;
  final String? lastCompletedBy;
  final String restaurantId;

  CleaningTask({
    required this.id,
    required this.title,
    required this.zone,
    required this.frequency,
    this.chemicalNotes,
    this.lastCompletedAt,
    this.lastCompletedBy,
    required this.restaurantId,
  });

  /// Días que dura hecha la tarea según su frecuencia.
  static const _validDays = {'weekly': 7, 'monthly': 30};

  /// Si está cumplida en [now]: una semanal vale siete días, no solo hoy.
  bool isDoneAt(DateTime now) {
    final done = lastCompletedAt?.toDate();
    if (done == null) return false;
    // En UTC para que el cambio de hora no recorte un día.
    final days = DateTime.utc(now.year, now.month, now.day)
        .difference(DateTime.utc(done.year, done.month, done.day))
        .inDays;
    return days < (_validDays[frequency] ?? 1);
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'zone': zone,
      'frequency': frequency,
      'chemicalNotes': chemicalNotes,
      'lastCompletedAt': lastCompletedAt,
      'lastCompletedBy': lastCompletedBy,
      'restaurantId': restaurantId,
    };
  }

  static CleaningTask fromMap(Map<String, dynamic> map, String id) {
    return CleaningTask(
      id: id,
      title: map['title'] ?? '',
      zone: map['zone'] ?? 'Cocina',
      frequency: map['frequency'] ?? 'daily',
      chemicalNotes: map['chemicalNotes'],
      lastCompletedAt: map['lastCompletedAt'],
      lastCompletedBy: map['lastCompletedBy'],
      restaurantId: map['restaurantId'] ?? '',
    );
  }

  CleaningTask copyWith({
    String? title,
    String? zone,
    String? frequency,
    String? chemicalNotes,
    Timestamp? lastCompletedAt,
    String? lastCompletedBy,
  }) {
    return CleaningTask(
      id: id,
      title: title ?? this.title,
      zone: zone ?? this.zone,
      frequency: frequency ?? this.frequency,
      chemicalNotes: chemicalNotes ?? this.chemicalNotes,
      lastCompletedAt: lastCompletedAt ?? this.lastCompletedAt,
      lastCompletedBy: lastCompletedBy ?? this.lastCompletedBy,
      restaurantId: restaurantId,
    );
  }
}

class ActivityLogEntry {
  final String id;
  final Timestamp timestamp;
  final String eventType;
  final Map<String, dynamic> details;
  final String? userId;
  final String? userEmail;
  final String? restaurantId;

  ActivityLogEntry({
    required this.id,
    required this.timestamp,
    required this.eventType,
    required this.details,
    this.userId,
    this.userEmail,
    this.restaurantId,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'timestamp': timestamp,
      'eventType': eventType,
      'details': details,
      'userId': userId,
      'userEmail': userEmail,
      'restaurantId': restaurantId,
    };
  }

  static ActivityLogEntry fromMap(Map<String, dynamic> map, String id) {
    return ActivityLogEntry(
      id: id,
      timestamp: map['timestamp'] ?? Timestamp.now(),
      eventType: map['eventType'] ?? '',
      details: Map<String, dynamic>.from(map['details'] ?? {}),
      userId: map['userId'],
      userEmail: map['userEmail'],
      restaurantId: map['restaurantId'],
    );
  }
}
