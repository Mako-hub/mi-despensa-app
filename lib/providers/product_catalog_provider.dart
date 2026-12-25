import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

class ProductCatalogProvider with ChangeNotifier {
  final FirestoreService _firestoreService;

  List<Product> _products = [];
  final List<ProductCategory> _categories = [];

  /// Solo vale la respuesta del último pedido de categorías.
  int _categoriesRequest = 0;
  String? _categoriesOwner;
  bool _isLoading = false;
  String? _error;

  List<Product> get products => _products;
  List<ProductCategory> get categories => _categories;
  bool get isLoading => _isLoading;
  String? get error => _error;

  ProductCatalogProvider(this._firestoreService);

  Future<void> loadProducts(String restaurantId) async {
    _setLoading(true);
    try {
      _products = await _firestoreService.getAllProducts(restaurantId);
      _error = null;
    } catch (e) {
      _error = AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_load_products', {'error': '$e'});
    } finally {
      _setLoading(false);
    }
  }

  /// Producto de la empresa que ya se llama [name], sin mirar mayúsculas ni
  /// acentos.
  Product? productNamed(String name) {
    final key = InventoryQuery.fold(name.trim());
    return _products
        .where((product) => InventoryQuery.fold(product.name.trim()) == key)
        .firstOrNull;
  }

  /// Categoría de este local para [product]; si se creó en otro local, la que
  /// se llame igual.
  String? categoryIdFor(Product product) {
    final name = product.categoryName;
    final key = name == null ? null : InventoryQuery.fold(name.trim());
    return (_categories.where((c) => c.id == product.categoryId).firstOrNull ??
            _categories
                .where((c) => InventoryQuery.fold(c.name.trim()) == key)
                .firstOrNull)
        ?.id;
  }

  Future<void> loadCategories(String restaurantId) async {
    final request = ++_categoriesRequest;
    // No mostrar las de un local como si fueran de otro.
    if (_categoriesOwner != restaurantId) _categories.clear();
    _categoriesOwner = restaurantId;
    _setLoading(true);
    try {
      final loaded = await _firestoreService.getAllCategories(restaurantId);
      if (request != _categoriesRequest) return;
      _categories
        ..clear()
        ..addAll(loaded);
      _error = null;
    } catch (e) {
      if (request != _categoriesRequest) return;
      _error = AppStrings.translate(AppStrings.currentLocaleCode,
          'error_load_categories', {'error': '$e'});
    } finally {
      if (request == _categoriesRequest) _setLoading(false);
    }
  }

  Future<ProductCategory> addCategory(
    String name,
    String? restaurantId,
    String? description, {
    String? userEmail,
    String? userId,
  }) async {
    try {
      final trimmedName = name.trim();
      final newCategory = ProductCategory(
        id: const Uuid().v4(),
        name: trimmedName,
        description: description,
        restaurantId: restaurantId,
      );
      await _firestoreService.createCategory(newCategory);

      // LOG DE AUDITORÍA
      if (restaurantId != null) {
        try {
          await _firestoreService.logActivity(ActivityLogEntry(
            id: const Uuid().v4(),
            timestamp: Timestamp.now(),
            eventType: 'CATEGORY_CREATED',
            details: {'categoryName': trimmedName},
            userId: userId,
            userEmail: userEmail,
            restaurantId: restaurantId,
          ));
        } catch (logError) {
          debugPrint('Non-critical: Failed to log activity: $logError');
        }
      }

      _categories.add(newCategory);
      _categories.sort((a, b) => a.name.compareTo(b.name));
      notifyListeners();
      return newCategory;
    } catch (e) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_add_category', {'error': '$e'}));
    }
  }

  Future<void> updateCategory(
    ProductCategory category,
    String restaurantId, {
    String? userEmail,
    String? userId,
  }) async {
    try {
      await _firestoreService.updateCategory(category, restaurantId);
      final idx = _categories.indexWhere((c) => c.id == category.id);
      if (idx != -1) {
        _categories[idx] = category;
        _categories.sort((a, b) => a.name.compareTo(b.name));
        notifyListeners();
      }
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'error_update_category', {'error': '$e'}));
    }
  }

  Future<void> deleteCategory(
    String categoryId,
    String restaurantId, {
    String? userEmail,
    String? userId,
  }) async {
    try {
      final cat = _categories.firstWhere((c) => c.id == categoryId);
      await _firestoreService.deleteCategory(categoryId, restaurantId);

      // LOG DE AUDITORÍA
      try {
        await _firestoreService.logActivity(ActivityLogEntry(
          id: const Uuid().v4(),
          timestamp: Timestamp.now(),
          eventType: 'CATEGORY_DELETED',
          details: {'categoryName': cat.name},
          userId: userId,
          userEmail: userEmail,
          restaurantId: restaurantId,
        ));
      } catch (logError) {
        debugPrint('Non-critical: Failed to log activity: $logError');
      }

      _categories.removeWhere((c) => c.id == categoryId);
      notifyListeners();
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'error_delete_category', {'error': '$e'}));
    }
  }

  Future<void> addProduct(Product product, String restaurantId) async {
    try {
      await _firestoreService.createProduct(product, restaurantId);
      _products.add(product);
      notifyListeners();
    } catch (e) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_add_product', {'error': '$e'}));
    }
  }

  Future<void> archiveProduct(String productId, String restaurantId) async {
    try {
      final productIndex = _products.indexWhere((p) => p.id == productId);
      if (productIndex != -1) {
        final updatedProduct =
            _products[productIndex].copyWith(isArchived: true);
        await _firestoreService.createProduct(updatedProduct, restaurantId);
        _products[productIndex] = updatedProduct;
        notifyListeners();
      }
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'error_archive_product', {'error': '$e'}));
    }
  }

  Future<List<Product>> getProductsByCategory(
      String categoryId, String restaurantId) async {
    return await _firestoreService.getProductsByCategory(
        categoryId, restaurantId);
  }

  void clear() {
    _categoriesRequest++;
    _categoriesOwner = null;
    _products = [];
    _categories.clear();
    _error = null;
    _isLoading = false;
    notifyListeners();
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }
}
