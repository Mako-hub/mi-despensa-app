import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/services/product_lookup_service.dart';
import 'package:mi_despensa_app/utils/validators.dart';

/// Un formulario para agregar un producto o editar [existingItem].
abstract class ProductFormWidget extends StatefulWidget {
  final InventoryItem? existingItem;
  final String restaurantId;

  const ProductFormWidget({
    super.key,
    this.existingItem,
    required this.restaurantId,
  });
}

/// Datos, búsqueda por código y guardado del formulario de producto,
/// compartidos por la pantalla de Android y la ventana de la consola web.
mixin ProductFormLogic<W extends ProductFormWidget> on State<W> {
  final productNameController = TextEditingController();
  final descriptionController = TextEditingController();
  final skuController = TextEditingController();
  final barcodeController = TextEditingController();
  final brandController = TextEditingController();
  final quantityController = TextEditingController();
  final unitController = TextEditingController(text: 'Unidades');
  final minStockController = TextEditingController();
  final maxStockController = TextEditingController();
  final costPriceController = TextEditingController();
  final purchasePriceController = TextEditingController();
  final conversionFactorController = TextEditingController();
  final subLocationController = TextEditingController();
  final technicalNotesController = TextEditingController();
  final quantityToBuyController = TextEditingController();
  final inventoryNotesController = TextEditingController();

  final ProductLookupService _lookupService = ProductLookupService();

  String? selectedCategoryId;
  String? selectedLocationId;
  String? selectedSupplierId;
  String? selectedStation;
  ItemType itemType = ItemType.consumable;
  EquipmentStatus equipmentStatus = EquipmentStatus.available;
  DateTime? expiryDate;
  XFile? productImage;
  Uint8List? productImageBytes;
  String? existingImageUrl;
  bool onShoppingList = false;

  bool isLoading = false;
  bool isAnalyzing = false;
  bool isExistingProduct = false;
  Product? selectedExistingProduct;
  bool _catalogDetailsLoaded = false;
  String? persistentProductId;
  String? persistentInventoryItemId;

  String? lookupMessage;

  @override
  void initState() {
    super.initState();
    unitController.text =
        AppStrings.translate(AppStrings.currentLocaleCode, 'unit_default');
    if (widget.existingItem != null) _populateFormWithExistingData();
    isLoading = true;
    // Cargar avisa a quienes escuchan: no se puede mientras se dibuja.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _loadInitialData();
      if (mounted) onInitialDataLoaded();
    });
  }

  /// Ya están las listas y los datos del catálogo.
  void onInitialDataLoaded() {}

  @override
  void dispose() {
    productNameController.dispose();
    descriptionController.dispose();
    skuController.dispose();
    barcodeController.dispose();
    brandController.dispose();
    quantityController.dispose();
    unitController.dispose();
    minStockController.dispose();
    maxStockController.dispose();
    costPriceController.dispose();
    purchasePriceController.dispose();
    conversionFactorController.dispose();
    subLocationController.dispose();
    technicalNotesController.dispose();
    quantityToBuyController.dispose();
    inventoryNotesController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    try {
      final catalog =
          Provider.of<ProductCatalogProvider>(context, listen: false);
      final inventory =
          Provider.of<InventoryManagementProvider>(context, listen: false);

      await Future.wait([
        catalog.loadCategories(widget.restaurantId),
        catalog.loadProducts(widget.restaurantId),
        inventory.loadLocationsForRestaurant(widget.restaurantId),
        inventory.loadSuppliers(widget.restaurantId),
        _loadCatalogDetails(),
      ]);
    } catch (e) {
      debugPrint('Error al cargar datos: $e');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void _populateFormWithExistingData() {
    final item = widget.existingItem!;
    productNameController.text = item.productName;
    quantityController.text = _formatNum(item.quantity);
    minStockController.text = _formatNum(item.minimumStockLevel);
    maxStockController.text = item.maximumStockLevel != null
        ? _formatNum(item.maximumStockLevel!)
        : '';
    costPriceController.text =
        item.averageCostPrice != null ? _formatNum(item.averageCostPrice!) : '';
    purchasePriceController.text = item.lastPurchasePrice != null
        ? _formatNum(item.lastPurchasePrice!)
        : '';
    inventoryNotesController.text = item.inventoryNotes ?? '';
    unitController.text = item.inventoryUnit;
    barcodeController.text = item.productBarcode ?? '';
    expiryDate = item.expiryDate?.toDate();
    onShoppingList = item.onShoppingList;
    quantityToBuyController.text =
        item.quantityToBuy != null ? _formatNum(item.quantityToBuy!) : '';
    selectedLocationId = item.locationId;
    selectedCategoryId = item.categoryId;
    selectedSupplierId = item.supplierId;
    selectedStation = item.station;
    subLocationController.text = item.subLocation ?? '';
    technicalNotesController.text = item.technicalNotes ?? '';
    conversionFactorController.text = item.conversionFactorToProductUnit != null
        ? _formatNum(item.conversionFactorToProductUnit!)
        : '';
    itemType = item.itemType;
    equipmentStatus = item.equipmentStatus ?? EquipmentStatus.available;
    existingImageUrl = item.productImageUrl;
    persistentProductId = item.productId;
    persistentInventoryItemId = item.id;
  }

  /// Completa los datos que solo viven en el catálogo. Guardar sin haberlos
  /// leído los borraría, por eso [_saveProduct] reintenta si esto falló.
  Future<void> _loadCatalogDetails() async {
    final item = widget.existingItem;
    if (item == null || _catalogDetailsLoaded) return;
    final product = await Provider.of<FirestoreService>(context, listen: false)
        .getProduct(item.productId, widget.restaurantId);
    if (!mounted) return;
    void fillIfEmpty(TextEditingController controller, String? value) {
      if (controller.text.isEmpty) controller.text = value ?? '';
    }

    setState(() {
      _catalogDetailsLoaded = true;
      fillIfEmpty(brandController, product?.brand);
      fillIfEmpty(descriptionController, product?.description);
      fillIfEmpty(skuController, product?.sku);
      fillIfEmpty(barcodeController, product?.barcode);
      existingImageUrl ??= product?.imageUrl;
    });
  }

  String _formatNum(double value) {
    if (value.truncateToDouble() == value) {
      return value.toInt().toString();
    }
    return value.toString();
  }

  Future<XFile?> pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (pickedFile == null) return null;

    final imageBytes = await pickedFile.readAsBytes();
    if (!mounted) return null;
    setState(() {
      productImage = pickedFile;
      productImageBytes = imageBytes;
    });
    return pickedFile;
  }

  /// Suelta el producto elegido del catálogo y sus datos. Al editar, vuelve al
  /// producto que se estaba editando. No toca el código ni la foto recién
  /// sacada, que ya son del nuevo.
  void _releaseExistingProduct(List<Product> products) {
    final item = widget.existingItem;
    final original =
        products.where((product) => product.id == item?.productId).firstOrNull;
    isExistingProduct = false;
    selectedExistingProduct = null;
    persistentProductId = item?.productId;
    productNameController.text = item?.productName ?? '';
    brandController.text = original?.brand ?? '';
    descriptionController.text = original?.description ?? '';
    skuController.text = original?.sku ?? '';
    unitController.text = item?.inventoryUnit ?? context.trRead('unit_default');
    existingImageUrl = item?.productImageUrl ?? original?.imageUrl;
    selectedCategoryId = item?.categoryId;
  }

  Future<void> handleScannedBarcode(String barcode) async {
    setState(() {
      barcodeController.text = barcode;
      isAnalyzing = true;
      lookupMessage =
          context.trRead('searching_product_msg', {'code': barcode});
    });

    try {
      final catalog =
          Provider.of<ProductCatalogProvider>(context, listen: false);

      // 1. Buscar primero en el catálogo global propio
      Product? catalogMatch;
      for (final p in catalog.products) {
        if (p.barcode != null && p.barcode!.trim() == barcode) {
          catalogMatch = p;
          break;
        }
      }

      if (catalogMatch != null) {
        if (!mounted) return;
        setState(() {
          isExistingProduct = true;
          selectedExistingProduct = catalogMatch;
          persistentProductId = catalogMatch!.id;
          productNameController.text = catalogMatch.name;
          brandController.text = catalogMatch.brand ?? '';
          descriptionController.text = catalogMatch.description ?? '';
          skuController.text = catalogMatch.sku ?? '';
          unitController.text = catalogMatch.unit;
          existingImageUrl = catalogMatch.imageUrl;
          selectedCategoryId =
              catalog.categoryIdFor(catalogMatch) ?? selectedCategoryId;
          lookupMessage = context
              .trRead('found_in_catalog_msg', {'name': catalogMatch.name});
        });
        return;
      }

      // El código nuevo es de otro producto: guardar no puede pisar el elegido.
      if (selectedExistingProduct != null) {
        setState(() => _releaseExistingProduct(catalog.products));
      }

      // 2. Consultar en Open Food Facts
      final external = await _lookupService.lookupByBarcode(barcode);
      if (!mounted) return;

      if (external != null) {
        final fallbackUnknown = context.trRead('unknown_product_fallback');
        setState(() {
          isExistingProduct = false;
          selectedExistingProduct = null;
          if (productNameController.text.trim().isEmpty ||
              productNameController.text == 'Producto Desconocido' ||
              productNameController.text == fallbackUnknown) {
            productNameController.text = external.name;
          }
          if (external.brand != null && brandController.text.trim().isEmpty) {
            brandController.text = external.brand!;
          }
          if (external.quantity != null &&
              descriptionController.text.trim().isEmpty) {
            descriptionController.text =
                context.trRead('presentation_note', {'qty': external.quantity});
          }
          if (external.allergens.isNotEmpty &&
              technicalNotesController.text.trim().isEmpty) {
            technicalNotesController.text = context.trRead(
                'allergens_note', {'list': external.allergens.join(', ')});
          }
          if (external.imageUrl != null && productImage == null) {
            existingImageUrl = external.imageUrl;
          }
          // Intentar empatar categoría existente por coincidencia de nombre
          if (external.category != null && selectedCategoryId == null) {
            final lowerCat = external.category!.toLowerCase();
            for (final cat in catalog.categories) {
              if (lowerCat.contains(cat.name.toLowerCase()) ||
                  cat.name.toLowerCase().contains(lowerCat)) {
                selectedCategoryId = cat.id;
                break;
              }
            }
          }
          lookupMessage =
              context.trRead('loaded_from_off_msg', {'name': external.name});
        });
      } else {
        setState(() {
          lookupMessage =
              context.trRead('barcode_not_found_msg', {'code': barcode});
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        lookupMessage = context.trRead('barcode_lookup_error', {'error': e});
      });
    } finally {
      if (mounted) setState(() => isAnalyzing = false);
    }
  }

  /// Guarda el producto y su ficha de inventario, con el formulario ya
  /// validado. Si algo falla, lanza el error. [onSending] avisa que empezó el
  /// envío: desde ahí termina aunque se cierre el formulario, y sin conexión
  /// los datos quedan en cola.
  Future<void> persistProduct({VoidCallback? onSending}) async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final defaultUnit = context.trRead('unit_default');

    final quantity =
        FormValidators.parseLocalizedDouble(quantityController.text);
    final minStock =
        FormValidators.parseLocalizedDouble(minStockController.text);
    if (quantity == null || minStock == null) {
      throw FormatException(context.trRead('check_stock_numbers_msg'));
    }

    await _loadCatalogDetails();
    if (!mounted) return;
    final catalog = Provider.of<ProductCatalogProvider>(context, listen: false);
    // Otro local ya lo pudo crear: repetirlo partiría su stock en dos.
    final sameName = catalog.productNamed(productNameController.text);
    if (sameName != null &&
        sameName.id !=
            (persistentProductId ?? widget.existingItem?.productId)) {
      throw FormatException(
          context.trRead('product_name_taken', {'name': sameName.name}));
    }
    onSending?.call();
    final firestore = Provider.of<FirestoreService>(context, listen: false);
    final inventory =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final user = appConfig.currentUser;
    final original = widget.existingItem;
    final restaurantId = widget.restaurantId;

    // Producto de otro local con una categoría que acá todavía no existe: se
    // crea, para no tener que cargarla de nuevo.
    final sharedCategory = selectedExistingProduct?.categoryName?.trim() ?? '';
    if (selectedCategoryId == null && sharedCategory.isNotEmpty) {
      selectedCategoryId = (await catalog.addCategory(
        sharedCategory,
        restaurantId,
        null,
        userEmail: user?.email,
        userId: user?.uid,
      ))
          .id;
    }

    persistentProductId ??= original?.productId ?? const Uuid().v4();
    persistentInventoryItemId ??= original?.id ?? const Uuid().v4();

    String? imageUrl = existingImageUrl ?? selectedExistingProduct?.imageUrl;
    if (productImage != null) {
      final imageBytes = productImageBytes ?? await productImage!.readAsBytes();
      imageUrl = await firestore.uploadImage(
        imageBytes,
        'restaurants/$restaurantId/products/$persistentProductId',
        contentType: productImage!.mimeType ?? 'image/jpeg',
      );
    }

    final unitText = unitController.text.trim().isEmpty
        ? defaultUnit
        : unitController.text.trim();

    final product = Product(
      id: persistentProductId!,
      name: productNameController.text.trim(),
      brand: brandController.text.trim().isNotEmpty
          ? brandController.text.trim()
          : null,
      description: descriptionController.text.trim().isNotEmpty
          ? descriptionController.text.trim()
          : null,
      barcode: barcodeController.text.trim().isNotEmpty
          ? barcodeController.text.trim()
          : null,
      sku: skuController.text.trim().isNotEmpty
          ? skuController.text.trim()
          : null,
      categoryId: selectedCategoryId,
      categoryName: catalog.categories
          .where((category) => category.id == selectedCategoryId)
          .firstOrNull
          ?.name,
      unit: unitText,
      imageUrl: imageUrl,
      isArchived: false,
    );

    final inventoryItem = InventoryItem(
      id: persistentInventoryItemId!,
      productId: product.id,
      productName: product.name,
      productImageUrl: product.imageUrl,
      productBarcode: product.barcode,
      productUnit: product.unit,
      quantity: quantity,
      inventoryUnit: unitText,
      conversionFactorToProductUnit:
          FormValidators.parseLocalizedDouble(conversionFactorController.text),
      minimumStockLevel: minStock,
      maximumStockLevel:
          FormValidators.parseLocalizedDouble(maxStockController.text),
      averageCostPrice:
          FormValidators.parseLocalizedDouble(costPriceController.text),
      lastPurchasePrice:
          FormValidators.parseLocalizedDouble(purchasePriceController.text),
      locationId: selectedLocationId,
      subLocation: subLocationController.text.trim().isNotEmpty
          ? subLocationController.text.trim()
          : null,
      station: selectedStation,
      categoryId: selectedCategoryId,
      supplierId: selectedSupplierId,
      itemType: itemType,
      equipmentStatus:
          (itemType == ItemType.equipment || itemType == ItemType.utensil)
              ? equipmentStatus
              : null,
      technicalNotes: technicalNotesController.text.trim().isNotEmpty
          ? technicalNotesController.text.trim()
          : null,
      issueNotes: equipmentStatus == EquipmentStatus.maintenance
          ? original?.issueNotes
          : null,
      isOutOfService86: original?.isOutOfService86 ?? false,
      expiryDate: expiryDate != null ? Timestamp.fromDate(expiryDate!) : null,
      inventoryNotes: inventoryNotesController.text.trim(),
      onShoppingList: onShoppingList,
      quantityToBuy: onShoppingList
          ? FormValidators.parseLocalizedDouble(quantityToBuyController.text)
          : 0,
      lastStockTakeDate: original?.lastStockTakeDate,
      lastUpdated: Timestamp.now(),
    );

    // Todo se envía de una vez: si se corta la conexión, no queda a medias.
    if (original != null) {
      await Future.wait([
        firestore.createProduct(product, restaurantId),
        inventory.updateInventoryItem(
          inventoryItem,
          restaurantId,
          original: original,
          userEmail: user?.email,
          userId: user?.uid,
        ),
      ]);
    } else {
      await inventory.addInventoryItem(
        inventoryItem,
        restaurantId,
        product: product,
        userEmail: user?.email,
        userId: user?.uid,
      );
    }
  }
}
