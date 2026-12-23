import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/services/image_labeling_service.dart';
import 'package:mi_despensa_app/services/product_lookup_service.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/simple_scanner_screen.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';
import 'package:printing/printing.dart';

enum ProductEntryMode { manual, barcode, aiImage }

class AddEditProductScreen extends StatefulWidget {
  final InventoryItem? existingItem;
  final String restaurantId;
  final String? initialBarcode;

  const AddEditProductScreen({
    super.key,
    this.existingItem,
    required this.restaurantId,
    this.initialBarcode,
  });

  @override
  State<AddEditProductScreen> createState() => _AddEditProductScreenState();
}

class _AddEditProductScreenState extends State<AddEditProductScreen> {
  final _formKey = GlobalKey<FormState>();

  final _productNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _skuController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _brandController = TextEditingController();
  final _quantityController = TextEditingController();
  final _unitController = TextEditingController(text: 'Unidades');
  final _minStockController = TextEditingController();
  final _maxStockController = TextEditingController();
  final _costPriceController = TextEditingController();
  final _purchasePriceController = TextEditingController();
  final _conversionFactorController = TextEditingController();
  final _subLocationController = TextEditingController();
  final _technicalNotesController = TextEditingController();
  final _quantityToBuyController = TextEditingController();
  final _inventoryNotesController = TextEditingController();

  final ProductLookupService _lookupService = ProductLookupService();
  ImageLabelingService? _imageLabelingService;

  String? _selectedCategoryId;
  String? _selectedLocationId;
  String? _selectedSupplierId;
  String? _selectedStation;
  ItemType _itemType = ItemType.consumable;
  EquipmentStatus _equipmentStatus = EquipmentStatus.available;
  DateTime? _expiryDate;
  XFile? _productImage;
  Uint8List? _productImageBytes;
  String? _existingImageUrl;
  bool _onShoppingList = false;

  bool _isLoading = false;
  bool _isAnalyzing = false;
  bool _isExistingProduct = false;
  Product? _selectedExistingProduct;
  bool _catalogDetailsLoaded = false;
  String? _persistentProductId;
  String? _persistentInventoryItemId;

  ProductEntryMode _entryMode = ProductEntryMode.manual;
  List<String> _aiDetectedTexts = [];
  List<String> _aiDetectedLabels = [];
  String? _lookupMessage;

  bool get _supportsMlKit => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  void initState() {
    super.initState();
    _unitController.text =
        AppStrings.translate(AppStrings.currentLocaleCode, 'unit_default');
    _loadInitialData().then((_) {
      if (!mounted) return;
      if (widget.existingItem == null &&
          widget.initialBarcode != null &&
          widget.initialBarcode!.trim().isNotEmpty) {
        _entryMode = ProductEntryMode.barcode;
        _handleScannedBarcode(widget.initialBarcode!.trim());
      }
    });
    if (widget.existingItem != null) {
      _populateFormWithExistingData();
    }
  }

  @override
  void dispose() {
    _productNameController.dispose();
    _descriptionController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _brandController.dispose();
    _quantityController.dispose();
    _unitController.dispose();
    _minStockController.dispose();
    _maxStockController.dispose();
    _costPriceController.dispose();
    _purchasePriceController.dispose();
    _conversionFactorController.dispose();
    _subLocationController.dispose();
    _technicalNotesController.dispose();
    _quantityToBuyController.dispose();
    _inventoryNotesController.dispose();
    _imageLabelingService?.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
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
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _populateFormWithExistingData() {
    final item = widget.existingItem!;
    _productNameController.text = item.productName;
    _quantityController.text = _formatNum(item.quantity);
    _minStockController.text = _formatNum(item.minimumStockLevel);
    _maxStockController.text = item.maximumStockLevel != null
        ? _formatNum(item.maximumStockLevel!)
        : '';
    _costPriceController.text =
        item.averageCostPrice != null ? _formatNum(item.averageCostPrice!) : '';
    _purchasePriceController.text = item.lastPurchasePrice != null
        ? _formatNum(item.lastPurchasePrice!)
        : '';
    _inventoryNotesController.text = item.inventoryNotes ?? '';
    _unitController.text = item.inventoryUnit;
    _barcodeController.text = item.productBarcode ?? '';
    _expiryDate = item.expiryDate?.toDate();
    _onShoppingList = item.onShoppingList;
    _quantityToBuyController.text =
        item.quantityToBuy != null ? _formatNum(item.quantityToBuy!) : '';
    _selectedLocationId = item.locationId;
    _selectedCategoryId = item.categoryId;
    _selectedSupplierId = item.supplierId;
    _selectedStation = item.station;
    _subLocationController.text = item.subLocation ?? '';
    _technicalNotesController.text = item.technicalNotes ?? '';
    _conversionFactorController.text =
        item.conversionFactorToProductUnit != null
            ? _formatNum(item.conversionFactorToProductUnit!)
            : '';
    _itemType = item.itemType;
    _equipmentStatus = item.equipmentStatus ?? EquipmentStatus.available;
    _existingImageUrl = item.productImageUrl;
    _persistentProductId = item.productId;
    _persistentInventoryItemId = item.id;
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
      fillIfEmpty(_brandController, product?.brand);
      fillIfEmpty(_descriptionController, product?.description);
      fillIfEmpty(_skuController, product?.sku);
      fillIfEmpty(_barcodeController, product?.barcode);
      _existingImageUrl ??= product?.imageUrl;
    });
  }

  String _formatNum(double value) {
    if (value.truncateToDouble() == value) {
      return value.toInt().toString();
    }
    return value.toString();
  }

  InputDecoration _buildDecoration(String label, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      suffixIcon: suffix,
    );
  }

  Future<void> _pickImage(ImageSource source, {bool runAi = false}) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (pickedFile == null) return;

    final imageBytes = await pickedFile.readAsBytes();
    if (!mounted) return;
    setState(() {
      _productImage = pickedFile;
      _productImageBytes = imageBytes;
    });

    if (runAi) {
      await _analyzeImageWithAi(File(pickedFile.path));
    }
  }

  Future<void> _scanBarcodeAndLookup() async {
    if (kIsWeb) {
      final controller = TextEditingController();
      final scanned = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(dialogContext.tr('enter_code_title')),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.text,
            decoration: InputDecoration(
              labelText: dialogContext.tr('barcode_or_qr_label'),
              hintText: dialogContext.tr('barcode_or_qr_hint'),
            ),
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) {
                Navigator.pop(dialogContext, value.trim());
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(dialogContext.tr('cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                controller.text.trim(),
              ),
              child: Text(dialogContext.tr('search')),
            ),
          ],
        ),
      );
      controller.dispose();
      if (scanned != null && scanned.trim().isNotEmpty && mounted) {
        await _handleScannedBarcode(scanned.trim());
      }
      return;
    }

    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const SimpleScannerScreen()),
    );
    if (scanned != null && scanned.trim().isNotEmpty && mounted) {
      await _handleScannedBarcode(scanned.trim());
    }
  }

  Future<void> _handleScannedBarcode(String barcode) async {
    setState(() {
      _barcodeController.text = barcode;
      _isAnalyzing = true;
      _lookupMessage =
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
          _isExistingProduct = true;
          _selectedExistingProduct = catalogMatch;
          _persistentProductId = catalogMatch!.id;
          _productNameController.text = catalogMatch.name;
          _brandController.text = catalogMatch.brand ?? '';
          _descriptionController.text = catalogMatch.description ?? '';
          _skuController.text = catalogMatch.sku ?? '';
          _unitController.text = catalogMatch.unit;
          _existingImageUrl = catalogMatch.imageUrl;
          if (catalog.categories.any((c) => c.id == catalogMatch!.categoryId)) {
            _selectedCategoryId = catalogMatch.categoryId;
          }
          _lookupMessage = context
              .trRead('found_in_catalog_msg', {'name': catalogMatch.name});
        });
        return;
      }

      // 2. Consultar en Open Food Facts
      final external = await _lookupService.lookupByBarcode(barcode);
      if (!mounted) return;

      if (external != null) {
        final fallbackUnknown = context.trRead('unknown_product_fallback');
        setState(() {
          _isExistingProduct = false;
          _selectedExistingProduct = null;
          if (_productNameController.text.trim().isEmpty ||
              _productNameController.text == 'Producto Desconocido' ||
              _productNameController.text == fallbackUnknown) {
            _productNameController.text = external.name;
          }
          if (external.brand != null && _brandController.text.trim().isEmpty) {
            _brandController.text = external.brand!;
          }
          if (external.quantity != null &&
              _descriptionController.text.trim().isEmpty) {
            _descriptionController.text =
                context.trRead('presentation_note', {'qty': external.quantity});
          }
          if (external.allergens.isNotEmpty &&
              _technicalNotesController.text.trim().isEmpty) {
            _technicalNotesController.text = context.trRead(
                'allergens_note', {'list': external.allergens.join(', ')});
          }
          if (external.imageUrl != null && _productImage == null) {
            _existingImageUrl = external.imageUrl;
          }
          // Intentar empatar categoría existente por coincidencia de nombre
          if (external.category != null && _selectedCategoryId == null) {
            final lowerCat = external.category!.toLowerCase();
            for (final cat in catalog.categories) {
              if (lowerCat.contains(cat.name.toLowerCase()) ||
                  cat.name.toLowerCase().contains(lowerCat)) {
                _selectedCategoryId = cat.id;
                break;
              }
            }
          }
          _lookupMessage =
              context.trRead('loaded_from_off_msg', {'name': external.name});
        });
      } else {
        setState(() {
          _lookupMessage =
              context.trRead('barcode_not_found_msg', {'code': barcode});
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lookupMessage = context.trRead('barcode_lookup_error', {'error': e});
      });
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  Future<void> _analyzeImageWithAi(File imageFile) async {
    if (!_supportsMlKit) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('ai_mobile_only_msg'))),
      );
      return;
    }

    setState(() {
      _isAnalyzing = true;
      _aiDetectedTexts = [];
      _aiDetectedLabels = [];
      _lookupMessage = context.trRead('ai_analyzing_msg');
    });

    try {
      _imageLabelingService ??= ImageLabelingService();

      final results = await Future.wait([
        _imageLabelingService!.getBarcodesFromImage(imageFile),
        _imageLabelingService!.getTextFromImage(imageFile),
        _imageLabelingService!.getImageLabels(imageFile),
      ]);

      if (!mounted) return;

      final barcodes = results[0];
      final texts = results[1]
          .map((t) => t.replaceAll('\n', ' ').trim())
          .where((t) => t.length > 2)
          .toSet()
          .toList();
      final labels = results[2].toSet().toList();

      setState(() {
        _aiDetectedTexts = texts;
        _aiDetectedLabels = labels;
      });

      if (barcodes.isNotEmpty) {
        await _handleScannedBarcode(barcodes.first);
        return;
      }

      if (mounted) {
        setState(() {
          if (texts.isEmpty && labels.isEmpty) {
            _lookupMessage = context.trRead('ai_nothing_detected_msg');
          } else {
            _lookupMessage = context.trRead('ai_suggestions_hint');
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lookupMessage = context.trRead('ai_analysis_error', {'error': e});
      });
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  void _applyAiSuggestion(String text) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ctx.tr('use_text_as_title', {'text': text}),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              ListTile(
                leading: const TintedIcon(icon: Icons.title_rounded),
                title: Text(ctx.tr('product_name_label')),
                onTap: () {
                  setState(() => _productNameController.text = text);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.sell_outlined),
                title: Text(ctx.tr('brand_label')),
                onTap: () {
                  setState(() => _brandController.text = text);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.notes_outlined),
                title: Text(ctx.tr('append_to_description')),
                onTap: () {
                  final current = _descriptionController.text.trim();
                  setState(() {
                    _descriptionController.text =
                        current.isEmpty ? text : '$current · $text';
                  });
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _printItemQrLabel() async {
    final item = widget.existingItem;
    if (item == null) return;
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final inv =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final lang = context.langCodeRead;
    String? locName;
    for (final l in inv.locations) {
      if (l.id == item.locationId) locName = l.name;
    }
    final subtitle = [
      if (locName != null) locName,
      if (item.subLocation != null && item.subLocation!.isNotEmpty)
        item.subLocation!,
      if (item.station != null && item.station!.isNotEmpty)
        HospitalityPresets.stationLabel(item.station!, lang),
    ].join(' · ');

    final pdfBytes = await PdfService.generateQrLabelsPdf(
      [
        QrLabelSpec(
          code: 'ITEM:${item.id}',
          title: item.productName,
          subtitle: subtitle,
        ),
      ],
      AppStrings.translate(lang, 'qr_label_title', {'name': item.productName}),
      appConfig.selectedRestaurant?.name ??
          AppStrings.translate(lang, 'app_name'),
      lang: lang,
    );
    await Printing.sharePdf(
      bytes: pdfBytes,
      filename: 'qr_${item.id}.pdf',
    );
  }

  Future<void> _deleteCurrentItem() async {
    final existing = widget.existingItem;
    if (existing == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('delete_product_title')),
        content: Text(
          ctx.tr('delete_product_msg', {'name': existing.productName}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('delete')),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _isLoading = true);
    try {
      final inventory =
          Provider.of<InventoryManagementProvider>(context, listen: false);
      final user =
          Provider.of<AppConfigProvider>(context, listen: false).currentUser;

      await inventory.deleteInventoryItem(
        existing.id,
        widget.restaurantId,
        userEmail: user?.email,
        userId: user?.uid,
      );

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context
                .trRead('product_deleted_msg', {'name': existing.productName})),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.trRead('delete_error', {'error': e}))),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveProduct() async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    if (!appConfig.canManageRestaurant(widget.restaurantId)) return;

    if (!_formKey.currentState!.validate()) return;
    final defaultUnit = context.trRead('unit_default');

    final quantity =
        FormValidators.parseLocalizedDouble(_quantityController.text);
    final minStock =
        FormValidators.parseLocalizedDouble(_minStockController.text);
    if (quantity == null || minStock == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('check_stock_numbers_msg'))),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      await _loadCatalogDetails();
      if (!mounted) return;
      final firestore = Provider.of<FirestoreService>(context, listen: false);
      final inventory =
          Provider.of<InventoryManagementProvider>(context, listen: false);
      final user = appConfig.currentUser;

      _persistentProductId ??=
          widget.existingItem?.productId ?? const Uuid().v4();
      _persistentInventoryItemId ??=
          widget.existingItem?.id ?? const Uuid().v4();

      String? imageUrl =
          _existingImageUrl ?? _selectedExistingProduct?.imageUrl;
      if (_productImage != null) {
        final imageBytes =
            _productImageBytes ?? await _productImage!.readAsBytes();
        imageUrl = await firestore.uploadImage(
          imageBytes,
          'restaurants/${widget.restaurantId}/products/$_persistentProductId',
          contentType: _productImage!.mimeType ?? 'image/jpeg',
        );
      }

      final unitText = _unitController.text.trim().isEmpty
          ? defaultUnit
          : _unitController.text.trim();

      final product = Product(
        id: _persistentProductId!,
        name: _productNameController.text.trim(),
        brand: _brandController.text.trim().isNotEmpty
            ? _brandController.text.trim()
            : null,
        description: _descriptionController.text.trim().isNotEmpty
            ? _descriptionController.text.trim()
            : null,
        barcode: _barcodeController.text.trim().isNotEmpty
            ? _barcodeController.text.trim()
            : null,
        sku: _skuController.text.trim().isNotEmpty
            ? _skuController.text.trim()
            : null,
        categoryId: _selectedCategoryId,
        unit: unitText,
        imageUrl: imageUrl,
        isArchived: false,
      );

      await firestore.createProduct(product, widget.restaurantId);

      final inventoryItem = InventoryItem(
        id: _persistentInventoryItemId!,
        productId: product.id,
        productName: product.name,
        productImageUrl: product.imageUrl,
        productBarcode: product.barcode,
        productUnit: product.unit,
        quantity: quantity,
        inventoryUnit: unitText,
        conversionFactorToProductUnit: FormValidators.parseLocalizedDouble(
            _conversionFactorController.text),
        minimumStockLevel: minStock,
        maximumStockLevel:
            FormValidators.parseLocalizedDouble(_maxStockController.text),
        averageCostPrice:
            FormValidators.parseLocalizedDouble(_costPriceController.text),
        lastPurchasePrice:
            FormValidators.parseLocalizedDouble(_purchasePriceController.text),
        locationId: _selectedLocationId,
        subLocation: _subLocationController.text.trim().isNotEmpty
            ? _subLocationController.text.trim()
            : null,
        station: _selectedStation,
        categoryId: _selectedCategoryId,
        supplierId: _selectedSupplierId,
        itemType: _itemType,
        equipmentStatus:
            (_itemType == ItemType.equipment || _itemType == ItemType.utensil)
                ? _equipmentStatus
                : null,
        technicalNotes: _technicalNotesController.text.trim().isNotEmpty
            ? _technicalNotesController.text.trim()
            : null,
        isOutOfService86: widget.existingItem?.isOutOfService86 ?? false,
        expiryDate:
            _expiryDate != null ? Timestamp.fromDate(_expiryDate!) : null,
        inventoryNotes: _inventoryNotesController.text.trim(),
        onShoppingList: _onShoppingList,
        quantityToBuy: _onShoppingList
            ? FormValidators.parseLocalizedDouble(_quantityToBuyController.text)
            : 0,
        lastStockTakeDate: widget.existingItem?.lastStockTakeDate,
        lastUpdated: Timestamp.now(),
      );

      if (widget.existingItem != null) {
        await inventory.updateInventoryItem(
          inventoryItem,
          widget.restaurantId,
          original: widget.existingItem!,
          userEmail: user?.email,
          userId: user?.uid,
        );
      } else {
        await inventory.addInventoryItem(
          inventoryItem,
          widget.restaurantId,
          userEmail: user?.email,
          userId: user?.uid,
        );
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.trRead('product_saved_msg'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.trRead('error_with_detail', {'error': e})),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showAddCategoryDialog() async {
    final nameController = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('new_category_title')),
        content: TextField(
            controller: nameController,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.tr('name'))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ctx.tr('cancel'))),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.trim().isEmpty) return;
              final user =
                  Provider.of<AppConfigProvider>(context, listen: false)
                      .currentUser;
              Navigator.pop(ctx);
              final newCat = await Provider.of<ProductCatalogProvider>(context,
                      listen: false)
                  .addCategory(
                nameController.text.trim(),
                widget.restaurantId,
                null,
                userEmail: user?.email,
                userId: user?.uid,
              );
              if (mounted) setState(() => _selectedCategoryId = newCat.id);
            },
            child: Text(ctx.tr('create')),
          )
        ],
      ),
    );
    nameController.dispose();
  }

  Future<void> _showManageCategoriesDialog() async {
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('manage_categories_title')),
        content: SizedBox(
          width: double.maxFinite,
          child: Consumer<ProductCatalogProvider>(
            builder: (context, catalog, _) {
              if (catalog.categories.isEmpty) {
                return Text(ctx.tr('no_categories_short'));
              }
              return ListView.builder(
                shrinkWrap: true,
                itemCount: catalog.categories.length,
                itemBuilder: (context, index) {
                  final cat = catalog.categories[index];
                  return ListTile(
                    title: Text(cat.name),
                    trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: AppColors.danger),
                        onPressed: () async {
                          final user = Provider.of<AppConfigProvider>(context,
                                  listen: false)
                              .currentUser;
                          await catalog.deleteCategory(
                            cat.id,
                            widget.restaurantId,
                            userEmail: user?.email,
                            userId: user?.uid,
                          );
                          if (mounted && _selectedCategoryId == cat.id) {
                            setState(() => _selectedCategoryId = null);
                          }
                        }),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('close')))
        ],
      ),
    );
  }

  Future<void> _showAddLocationDialog() async {
    final nameController = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('new_location_title')),
        content: TextField(
            controller: nameController,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.tr('name'))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ctx.tr('cancel'))),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              final newLoc = await Provider.of<InventoryManagementProvider>(
                      context,
                      listen: false)
                  .addLocation(
                      nameController.text.trim(), widget.restaurantId, null);
              if (mounted) setState(() => _selectedLocationId = newLoc.id);
            },
            child: Text(ctx.tr('create')),
          )
        ],
      ),
    );
    nameController.dispose();
  }

  Future<void> _showManageLocationsDialog() async {
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('manage_locations_title')),
        content: SizedBox(
          width: double.maxFinite,
          child: Consumer<InventoryManagementProvider>(
            builder: (context, inv, _) {
              if (inv.locations.isEmpty) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ctx.tr('no_locations_hint_modal'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                      label: Text(ctx.tr('add_suggested_btn')),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _addSuggestedLocations();
                      },
                    ),
                  ],
                );
              }
              return ListView.builder(
                shrinkWrap: true,
                itemCount: inv.locations.length,
                itemBuilder: (context, index) {
                  final loc = inv.locations[index];
                  return ListTile(
                    title: Text(loc.name),
                    trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: AppColors.danger),
                        onPressed: () async {
                          await inv.deleteLocation(loc.id, widget.restaurantId);
                          if (mounted && _selectedLocationId == loc.id) {
                            setState(() => _selectedLocationId = null);
                          }
                        }),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('close')))
        ],
      ),
    );
  }

  Future<void> _addSuggestedLocations() async {
    final inventory =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    try {
      final added = await inventory.seedDefaultLocations(widget.restaurantId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added == 0
                ? context.trRead('suggested_locations_exist')
                : context.trRead('suggested_locations_added', {'count': added}),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(context.trRead('suggested_locations_error', {'error': e})),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final canManage = appConfig.canManageRestaurant(widget.restaurantId);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existingItem != null
            ? context.tr('edit_product_title')
            : context.tr('add_product_title')),
        actions: [
          if (widget.existingItem != null)
            IconButton(
              icon: const Icon(Icons.qr_code_2_rounded),
              tooltip: context.tr('action_print_qr'),
              onPressed: _isLoading ? null : _printItemQrLabel,
            ),
          if (widget.existingItem != null && canManage)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded,
                  color: AppColors.danger),
              tooltip: context.tr('action_delete_item'),
              onPressed: _isLoading ? null : _deleteCurrentItem,
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.existingItem == null) ...[
                      _buildEntryCard(canManage),
                      const SizedBox(height: 20),
                    ],
                    SectionHeader(title: context.tr('product_info_section')),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            if (_isExistingProduct) ...[
                              _buildExistingProductSelector(),
                              const SizedBox(height: 12),
                            ],
                            _buildProductFields(canManage),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SectionHeader(
                      title: context.tr('inventory_stock_section'),
                      subtitle: context.tr('inventory_stock_subtitle'),
                    ),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: _buildInventoryFields(canManage),
                      ),
                    ),
                    const SizedBox(height: 26),
                    ElevatedButton.icon(
                      onPressed: canManage ? _saveProduct : null,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                      ),
                      icon: Icon(
                          canManage
                              ? Icons.save_outlined
                              : Icons.lock_outline_rounded,
                          size: 20),
                      label: Text(canManage
                          ? context.tr('save_product_btn')
                          : context.tr('read_only_mode')),
                    ),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildEntryCard(bool canManage) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr('how_to_add_product'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 10),
            _buildModeSelector(canManage),
            if (_entryMode == ProductEntryMode.barcode && canManage) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _isAnalyzing ? null : _scanBarcodeAndLookup,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
                label: Text(kIsWeb
                    ? context.tr('enter_code_title')
                    : context.tr('scan_barcode_btn')),
              ),
            ],
            if (_entryMode == ProductEntryMode.aiImage &&
                canManage &&
                !kIsWeb) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isAnalyzing
                          ? null
                          : () => _pickImage(ImageSource.camera, runAi: true),
                      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                      label: Text(context.tr('ai_photo_btn')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isAnalyzing
                          ? null
                          : () => _pickImage(ImageSource.gallery, runAi: true),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: Text(context.tr('ai_gallery_btn')),
                    ),
                  ),
                ],
              ),
            ],
            if (_isAnalyzing) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (_lookupMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 16, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _lookupMessage!,
                        style: const TextStyle(fontSize: 12, height: 1.3),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_aiDetectedTexts.isNotEmpty ||
                _aiDetectedLabels.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                context.tr('detected_suggestions'),
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ..._aiDetectedTexts.map(
                    (t) => ActionChip(
                      avatar: const Icon(Icons.text_fields_rounded, size: 15),
                      label: Text(
                        t,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () => _applyAiSuggestion(t),
                    ),
                  ),
                  ..._aiDetectedLabels.map(
                    (l) => ActionChip(
                      avatar: const Icon(Icons.label_outline_rounded, size: 15),
                      label: Text(l),
                      onPressed: () => _applyAiSuggestion(l),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            _buildProductTypeSelector(),
          ],
        ),
      ),
    );
  }

  Widget _buildModeSelector(bool canManage) {
    final mode = (kIsWeb && _entryMode == ProductEntryMode.aiImage)
        ? ProductEntryMode.manual
        : _entryMode;
    return SegmentedButton<ProductEntryMode>(
      segments: [
        ButtonSegment(
            value: ProductEntryMode.manual,
            icon: const Icon(Icons.edit),
            label: Text(context.tr('mode_manual'))),
        ButtonSegment(
            value: ProductEntryMode.barcode,
            icon: const Icon(Icons.qr_code),
            label: Text(context.tr('mode_code'))),
        if (!kIsWeb)
          ButtonSegment(
              value: ProductEntryMode.aiImage,
              icon: const Icon(Icons.camera_alt),
              label: Text(context.tr('mode_ai_photo'))),
      ],
      selected: {mode},
      onSelectionChanged: (set) {
        final next = set.first;
        setState(() => _entryMode = next);
        if (canManage && next == ProductEntryMode.barcode) {
          _scanBarcodeAndLookup();
        }
      },
    );
  }

  Widget _buildProductTypeSelector() {
    return Row(
      children: [
        Text(context.tr('is_new_product'),
            style: const TextStyle(fontWeight: FontWeight.bold)),
        const Spacer(),
        ChoiceChip(
            label: Text(context.tr('chip_new')),
            selected: !_isExistingProduct,
            onSelected: (val) => setState(() {
                  _isExistingProduct = !val;
                  if (!_isExistingProduct) {
                    _selectedExistingProduct = null;
                    _persistentProductId = null;
                  }
                })),
        const SizedBox(width: 8),
        ChoiceChip(
            label: Text(context.tr('chip_existing')),
            selected: _isExistingProduct,
            onSelected: (val) => setState(() => _isExistingProduct = val)),
      ],
    );
  }

  Widget _buildExistingProductSelector() {
    return Consumer<ProductCatalogProvider>(
      builder: (context, catalog, _) => DropdownButtonFormField<Product>(
        value: _selectedExistingProduct,
        decoration: _buildDecoration(context.tr('select_product_label')),
        items: catalog.products
            .map((p) => DropdownMenuItem(value: p, child: Text(p.name)))
            .toList(),
        onChanged: (p) => setState(() {
          _selectedExistingProduct = p;
          if (p != null) {
            _persistentProductId = p.id;
            _productNameController.text = p.name;
            _brandController.text = p.brand ?? '';
            _descriptionController.text = p.description ?? '';
            _skuController.text = p.sku ?? '';
            _barcodeController.text = p.barcode ?? '';
            _existingImageUrl = p.imageUrl;
            if (catalog.categories.any((c) => c.id == p.categoryId)) {
              _selectedCategoryId = p.categoryId;
            }
            _unitController.text = p.unit;
          }
        }),
      ),
    );
  }

  Widget _buildProductFields(bool canManage) {
    final bool productEditable = canManage && !_isExistingProduct;
    return Column(
      children: [
        TextFormField(
          controller: _productNameController,
          decoration: _buildDecoration(context.tr('name_required_label')),
          enabled: productEditable,
          validator: (v) => FormValidators.validateRequired(
            v,
            fieldName: context.trRead('venue_name_field'),
            lang: context.langCodeRead,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Consumer<ProductCatalogProvider>(
                builder: (context, catalog, _) {
                  final validCategoryId =
                      catalog.categories.any((c) => c.id == _selectedCategoryId)
                          ? _selectedCategoryId
                          : null;
                  return DropdownButtonFormField<String>(
                    value: validCategoryId,
                    decoration: _buildDecoration(context.tr('category_label')),
                    items: catalog.categories
                        .map((c) =>
                            DropdownMenuItem(value: c.id, child: Text(c.name)))
                        .toList(),
                    onChanged: productEditable
                        ? (v) => setState(() => _selectedCategoryId = v)
                        : null,
                  );
                },
              ),
            ),
            if (productEditable) ...[
              IconButton(
                  tooltip: context.tr('add_category_tooltip'),
                  onPressed: _showAddCategoryDialog,
                  icon: Icon(Icons.add_circle_outline,
                      color: Theme.of(context).colorScheme.primary)),
              IconButton(
                  tooltip: context.tr('manage_categories_tooltip'),
                  onPressed: _showManageCategoriesDialog,
                  icon: Icon(Icons.tune_rounded,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.5))),
            ]
          ],
        ),
        const SizedBox(height: 12),
        TextFormField(
            controller: _brandController,
            decoration: _buildDecoration(context.tr('brand_label')),
            enabled: productEditable),
        const SizedBox(height: 12),
        TextFormField(
            controller: _descriptionController,
            decoration: _buildDecoration(context.tr('description_label')),
            enabled: productEditable,
            maxLines: 2),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
                child: TextFormField(
                    controller: _skuController,
                    decoration: _buildDecoration('SKU'),
                    enabled: productEditable)),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _barcodeController,
                decoration: _buildDecoration(
                  context.tr('code_label'),
                  suffix: productEditable
                      ? IconButton(
                          tooltip: context.tr('scan_code_tooltip'),
                          icon: const Icon(Icons.qr_code_scanner_rounded),
                          onPressed:
                              _isAnalyzing ? null : _scanBarcodeAndLookup,
                        )
                      : const Icon(Icons.qr_code_scanner_rounded),
                ),
                enabled: productEditable,
                onFieldSubmitted: (value) {
                  if (value.trim().isNotEmpty && productEditable) {
                    _handleScannedBarcode(value.trim());
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (productEditable) _buildImagePicker(),
      ],
    );
  }

  Widget _buildImagePicker() {
    Widget? preview;
    if (_productImage != null && _productImageBytes != null) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(
          _productImageBytes!,
          height: 52,
          width: 52,
          fit: BoxFit.cover,
        ),
      );
    } else if (_existingImageUrl != null && _existingImageUrl!.isNotEmpty) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          _existingImageUrl!,
          height: 52,
          width: 52,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const TintedIcon(
            icon: Icons.broken_image_outlined,
            size: 52,
          ),
        ),
      );
    }

    return Row(
      children: [
        if (preview != null) ...[
          preview,
          const SizedBox(width: 12),
        ],
        if (!kIsWeb) ...[
          Expanded(
            child: OutlinedButton.icon(
                onPressed: () => _pickImage(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: Text(context.tr('camera_btn'))),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: OutlinedButton.icon(
              onPressed: () => _pickImage(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: Text(kIsWeb
                  ? context.tr('upload_image_btn')
                  : context.tr('gallery_btn'))),
        ),
      ],
    );
  }

  Widget _buildInventoryFields(bool canManage) {
    final isAsset =
        _itemType == ItemType.equipment || _itemType == ItemType.utensil;
    final lang = context.langCode;
    return Column(
      children: [
        DropdownButtonFormField<ItemType>(
          value: _itemType,
          decoration: _buildDecoration(context.tr('item_type_label')),
          items: ItemType.values
              .map((t) => DropdownMenuItem(
                    value: t,
                    child: Text(HospitalityPresets.itemTypeLabel(t, lang)),
                  ))
              .toList(),
          onChanged: canManage
              ? (v) => setState(() => _itemType = v ?? ItemType.consumable)
              : null,
        ),
        const SizedBox(height: 12),
        if (isAsset) ...[
          DropdownButtonFormField<EquipmentStatus>(
            value: _equipmentStatus,
            decoration: _buildDecoration(context.tr('asset_status_label')),
            items: EquipmentStatus.values
                .map((s) => DropdownMenuItem(
                      value: s,
                      child: Text(
                          HospitalityPresets.equipmentStatusLabel(s, lang)),
                    ))
                .toList(),
            onChanged: canManage
                ? (v) => setState(
                    () => _equipmentStatus = v ?? EquipmentStatus.available)
                : null,
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _quantityController,
                decoration:
                    _buildDecoration(context.tr('current_stock_required')),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                enabled: canManage,
                validator: (v) => FormValidators.validateNonNegativeNumber(
                  v,
                  fieldName: context.trRead('current_stock'),
                  lang: context.langCodeRead,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _unitController,
                decoration: _buildDecoration(context.tr('unit_label')),
                enabled: canManage,
                validator: (v) => FormValidators.validateRequired(
                  v,
                  fieldName: context.trRead('unit_label'),
                  lang: context.langCodeRead,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _minStockController,
                decoration: _buildDecoration(context.tr('min_stock_required')),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                enabled: canManage,
                validator: (v) => FormValidators.validateNonNegativeNumber(
                  v,
                  fieldName: context.trRead('min_stock'),
                  lang: context.langCodeRead,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _maxStockController,
                decoration: _buildDecoration(context.tr('max_stock_label')),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                enabled: canManage,
                validator: (v) => FormValidators.validateMaxGreaterThanMin(
                  v,
                  _minStockController.text,
                  maxFieldName: context.trRead('max_stock_label'),
                  minFieldName: context.trRead('min_stock'),
                  lang: context.langCodeRead,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _costPriceController,
                decoration: _buildDecoration(context.tr('average_cost_label')),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                enabled: canManage,
                validator: (v) =>
                    FormValidators.validateOptionalNonNegativeNumber(
                  v,
                  fieldName: context.trRead('average_cost_label'),
                  lang: context.langCodeRead,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _purchasePriceController,
                decoration: _buildDecoration(context.tr('last_purchase_label')),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                enabled: canManage,
                validator: (v) =>
                    FormValidators.validateOptionalNonNegativeNumber(
                  v,
                  fieldName: context.trRead('last_purchase_label'),
                  lang: context.langCodeRead,
                ),
              ),
            ),
          ],
        ),
        if (!isAsset) ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: _conversionFactorController,
            decoration: _buildDecoration(context.tr('conversion_factor_label')),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            enabled: canManage,
            validator: (v) => FormValidators.validateOptionalNonNegativeNumber(
              v,
              fieldName: context.trRead('conversion_factor_field'),
              lang: context.langCodeRead,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Consumer<InventoryManagementProvider>(
                builder: (context, inv, _) {
                  final validLocationId =
                      inv.locations.any((l) => l.id == _selectedLocationId)
                          ? _selectedLocationId
                          : null;
                  return DropdownButtonFormField<String>(
                    value: validLocationId,
                    decoration: _buildDecoration(context.tr('filter_location')),
                    items: inv.locations
                        .map((l) =>
                            DropdownMenuItem(value: l.id, child: Text(l.name)))
                        .toList(),
                    onChanged: canManage
                        ? (v) => setState(() => _selectedLocationId = v)
                        : null,
                  );
                },
              ),
            ),
            if (canManage) ...[
              IconButton(
                  tooltip: context.tr('add_location_tooltip'),
                  onPressed: _showAddLocationDialog,
                  icon: Icon(Icons.add_circle_outline,
                      color: Theme.of(context).colorScheme.primary)),
              IconButton(
                  tooltip: context.tr('manage_locations_tooltip'),
                  onPressed: _showManageLocationsDialog,
                  icon: Icon(Icons.tune_rounded,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.5))),
            ]
          ],
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _subLocationController,
          decoration: _buildDecoration(context.tr('sub_location_label')),
          enabled: canManage,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          value: HospitalityPresets.stations.contains(_selectedStation)
              ? _selectedStation
              : null,
          decoration: _buildDecoration(context.tr('assigned_station_label')),
          items: [
            DropdownMenuItem<String?>(
                value: null, child: Text(context.tr('no_station_option'))),
            ...HospitalityPresets.stations.map(
              (s) => DropdownMenuItem<String?>(
                value: s,
                child: Text(HospitalityPresets.stationLabel(s, lang)),
              ),
            ),
          ],
          onChanged:
              canManage ? (v) => setState(() => _selectedStation = v) : null,
        ),
        const SizedBox(height: 12),
        Consumer<InventoryManagementProvider>(
          builder: (context, inv, _) {
            if (inv.suppliers.isEmpty) return const SizedBox.shrink();
            final validSupId =
                inv.suppliers.any((s) => s.id == _selectedSupplierId)
                    ? _selectedSupplierId
                    : null;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String?>(
                value: validSupId,
                decoration:
                    _buildDecoration(context.tr('default_supplier_label')),
                items: [
                  DropdownMenuItem<String?>(
                      value: null,
                      child: Text(context.tr('no_supplier_option'))),
                  ...inv.suppliers.map((s) => DropdownMenuItem<String?>(
                        value: s.id,
                        child: Text(s.name),
                      )),
                ],
                onChanged: canManage
                    ? (v) => setState(() => _selectedSupplierId = v)
                    : null,
              ),
            );
          },
        ),
        TextFormField(
          controller: _technicalNotesController,
          decoration: _buildDecoration(
            _itemType == ItemType.cleaning
                ? context.tr('chemical_safety_label')
                : isAsset
                    ? context.tr('technical_sheet_label')
                    : context.tr('allergens_label'),
          ),
          maxLines: 2,
          enabled: canManage,
        ),
        Consumer<InventoryManagementProvider>(
          builder: (context, inv, _) {
            if (!canManage || inv.locations.isNotEmpty) {
              return const SizedBox.shrink();
            }
            final theme = Theme.of(context);
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.tertiary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.colorScheme.tertiary.withValues(alpha: 0.22),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 17, color: theme.colorScheme.tertiary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr('no_locations_banner'),
                        style: const TextStyle(fontSize: 12, height: 1.3),
                      ),
                    ),
                    TextButton(
                      onPressed: _addSuggestedLocations,
                      child: Text(context.tr('add')),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        ListTile(
          title: Text(context.tr('expiry_date_label')),
          subtitle: Text(_expiryDate == null
              ? context.tr('not_defined')
              : DateFormat.yMd(lang).format(_expiryDate!)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_expiryDate != null && canManage)
                IconButton(
                  tooltip: context.tr('clear_expiry_tooltip'),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => setState(() => _expiryDate = null),
                ),
              const Icon(Icons.calendar_today),
            ],
          ),
          onTap: canManage
              ? () async {
                  final date = await showDatePicker(
                      context: context,
                      initialDate: _expiryDate ??
                          DateTime.now().add(const Duration(days: 30)),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100));
                  if (date != null) setState(() => _expiryDate = date);
                }
              : null,
        ),
        CheckboxListTile(
          title: Text(context.tr('on_shopping_list_check')),
          value: _onShoppingList,
          onChanged:
              canManage ? (v) => setState(() => _onShoppingList = v!) : null,
        ),
        if (_onShoppingList)
          TextFormField(
            controller: _quantityToBuyController,
            decoration: _buildDecoration(context.tr('quantity_to_buy_label')),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            enabled: canManage,
            validator: (v) => FormValidators.validateOptionalNonNegativeNumber(
              v,
              fieldName: context.trRead('quantity_to_buy_label'),
              lang: context.langCodeRead,
            ),
          ),
        const SizedBox(height: 12),
        TextFormField(
            controller: _inventoryNotesController,
            decoration: _buildDecoration(context.tr('internal_notes_label')),
            maxLines: 2,
            enabled: canManage),
      ],
    );
  }
}
