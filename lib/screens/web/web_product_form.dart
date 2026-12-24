import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/inventory/product_form_logic.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_product_form_fields.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';
import 'package:provider/provider.dart';

/// Abre la ventana para agregar un producto, o para editar [existingItem].
Future<void> showWebProductForm(
  BuildContext context, {
  required String restaurantId,
  InventoryItem? existingItem,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => WebProductForm(
        restaurantId: restaurantId,
        existingItem: existingItem,
      ),
    );

/// Formulario de producto de la consola: todo a la vista, en tres columnas.
class WebProductForm extends ProductFormWidget {
  const WebProductForm({
    super.key,
    super.existingItem,
    required super.restaurantId,
  });

  @override
  State<WebProductForm> createState() => _WebProductFormState();
}

class _WebProductFormState extends State<WebProductForm> with ProductFormLogic {
  static const double _maxWidth = 1100;
  static const double _threeColumnsMinWidth = 900;
  static const double _twoColumnsMinWidth = 600;
  static const double _columnGap = 20;

  /// Espera antes de avisar que el servidor no responde.
  static const _slowAfter = Duration(seconds: 8);

  final _formKey = GlobalKey<FormState>();
  final _nameFocus = FocusNode();
  final _barcodeFocus = FocusNode();

  /// Valores al abrir o después de guardar, para saber si hubo cambios.
  List<Object?>? _baseline;

  /// Lo que completó la última búsqueda por código, para poder quitarlo.
  Map<TextEditingController, String> _autofilled = const {};
  String? _autofilledCategoryId;
  String? _notice;
  bool _noticeIsError = false;

  /// Ya se envió, pero no llega la respuesta: se puede cerrar la ventana.
  bool _isSlow = false;
  Timer? _slowTimer;

  bool get _isEditing => widget.existingItem != null;
  bool get _isAsset =>
      itemType == ItemType.equipment || itemType == ItemType.utensil;
  bool get _busy => isLoading || isAnalyzing;

  List<TextEditingController> get _productControllers => [
        productNameController,
        brandController,
        descriptionController,
        skuController,
        barcodeController,
      ];

  List<TextEditingController> get _stockControllers => [
        quantityController,
        minStockController,
        maxStockController,
        costPriceController,
        purchasePriceController,
        conversionFactorController,
        subLocationController,
        technicalNotesController,
        quantityToBuyController,
        inventoryNotesController,
      ];

  List<Object?> get _snapshot => [
        for (final controller in [
          ..._productControllers,
          ..._stockControllers,
          unitController,
        ])
          controller.text.trim(),
        selectedCategoryId,
        selectedLocationId,
        selectedSupplierId,
        selectedStation,
        itemType,
        equipmentStatus,
        expiryDate,
        onShoppingList,
        productImage?.path,
        selectedExistingProduct?.id,
      ];

  bool get _hasChanges {
    final baseline = _baseline;
    if (baseline == null) return false;
    final current = _snapshot;
    return Iterable<int>.generate(current.length)
        .any((i) => current[i] != baseline[i]);
  }

  @override
  void onInitialDataLoaded() {
    _baseline = _snapshot;
    if (!_isEditing) _focusAfterFrame(_nameFocus);
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    _nameFocus.dispose();
    _barcodeFocus.dispose();
    super.dispose();
  }

  void _focusAfterFrame(FocusNode node) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) node.requestFocus();
      });

  void _show(String message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _notice = message;
      _noticeIsError = isError;
      lookupMessage = null;
    });
  }

  /// Cierra esta ventana y nada más, aunque ya se esté cerrando.
  void _pop() {
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.pop(context);
  }

  Future<void> _close() async {
    if (_isSlow) return _pop();
    // Mientras guarda no se cierra; mientras carga no hay nada que perder.
    if (isLoading && _baseline != null) return;
    if (_hasChanges && !await confirmDiscardChanges(context)) return;
    if (mounted) _pop();
  }

  /// Sin conexión, Firestore espera sin fallar: pasado un rato se avisa y se
  /// deja cerrar, porque el cambio ya está en cola.
  void _watchForSlowServer() {
    _slowTimer?.cancel();
    _slowTimer = Timer(_slowAfter, () {
      if (!mounted || !isLoading) return;
      _isSlow = true;
      _show(context.trRead('web_prod_slow'));
    });
  }

  void _finishSending() {
    _slowTimer?.cancel();
    if (!mounted) return;
    setState(() {
      isLoading = false;
      _isSlow = false;
    });
  }

  Future<void> _lookup(String code) async {
    if (code.trim().isEmpty || _busy) return;
    setState(() {
      _notice = null;
      _clearAutofilled();
    });
    final fillable = [
      productNameController,
      brandController,
      descriptionController,
      technicalNotesController,
    ];
    final before = [for (final controller in fillable) controller.text];
    final categoryBefore = selectedCategoryId;
    await handleScannedBarcode(code.trim());
    if (!mounted) return;
    final found = selectedExistingProduct;
    if (isExistingProduct && found != null) {
      _selectProduct(found);
      return;
    }
    _autofilled = {
      for (final (i, controller) in fillable.indexed)
        if (controller.text != before[i]) controller: controller.text,
    };
    _autofilledCategoryId =
        selectedCategoryId != categoryBefore ? selectedCategoryId : null;
  }

  /// Quita los datos de la búsqueda anterior que nadie haya corregido.
  void _clearAutofilled() {
    for (final MapEntry(key: controller, :value) in _autofilled.entries) {
      if (controller.text == value) controller.clear();
    }
    if (_autofilledCategoryId != null &&
        selectedCategoryId == _autofilledCategoryId) {
      selectedCategoryId = null;
    }
    existingImageUrl = widget.existingItem?.productImageUrl;
    _autofilled = const {};
    _autofilledCategoryId = null;
  }

  void _clearProduct() {
    for (final controller in _productControllers) {
      controller.clear();
    }
    selectedExistingProduct = null;
    persistentProductId = null;
    existingImageUrl = null;
    productImage = null;
    productImageBytes = null;
  }

  void _setExisting(bool existing) => setState(() {
        // Lo del producto elegido no puede quedar en uno nuevo.
        _clearAutofilled();
        if (selectedExistingProduct != null) _clearProduct();
        isExistingProduct = existing;
        lookupMessage = null;
      });

  void _selectProduct(Product? product) {
    if (product == null) return;
    final categories = context.read<ProductCatalogProvider>().categories;
    setState(() {
      selectedExistingProduct = product;
      persistentProductId = product.id;
      productNameController.text = product.name;
      brandController.text = product.brand ?? '';
      descriptionController.text = product.description ?? '';
      skuController.text = product.sku ?? '';
      barcodeController.text = product.barcode ?? '';
      unitController.text = product.unit;
      existingImageUrl = product.imageUrl;
      productImage = null;
      productImageBytes = null;
      // Sin categoría propia no hereda la que estaba elegida.
      selectedCategoryId = categories.any((c) => c.id == product.categoryId)
          ? product.categoryId
          : null;
    });
  }

  /// Deja el formulario listo para otro producto, con la misma categoría,
  /// ubicación y proveedor.
  void _startAnother() {
    final nextFocus =
        barcodeController.text.trim().isEmpty ? _nameFocus : _barcodeFocus;
    setState(() {
      _autofilled = const {};
      _autofilledCategoryId = null;
      _clearProduct();
      for (final controller in _stockControllers) {
        controller.clear();
      }
      unitController.text = context.trRead('unit_default');
      isExistingProduct = false;
      persistentInventoryItemId = null;
      selectedStation = null;
      itemType = ItemType.consumable;
      equipmentStatus = EquipmentStatus.available;
      expiryDate = null;
      onShoppingList = false;
      isLoading = false;
      _baseline = _snapshot;
    });
    _focusAfterFrame(nextFocus);
  }

  Future<void> _save({bool addAnother = false}) async {
    if (_busy || !_canManage(listen: false)) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    void notify(String key, Map<String, Object?> params) =>
        messenger.showSnackBar(
            SnackBar(content: Text(AppStrings.translate(lang, key, params))));
    final name = productNameController.text.trim();
    setState(() => isLoading = true);
    try {
      await persistProduct(onSending: _watchForSlowServer);
      if (!mounted || !addAnother) {
        notify('product_saved_msg', const {});
        if (mounted) _pop();
        return;
      }
      _startAnother();
      _show(context.trRead('web_prod_saved_next', {'name': name}));
      // El recién guardado ya se puede elegir como existente.
      unawaited(context
          .read<ProductCatalogProvider>()
          .loadProducts(widget.restaurantId));
    } on FormatException catch (e) {
      _show(e.message, isError: true);
    } catch (e) {
      // Con la ventana ya cerrada, el error se avisa igual.
      if (!mounted) return notify('save_error', {'error': e});
      _show(context.trRead('save_error', {'error': e}), isError: true);
    } finally {
      _finishSending();
    }
  }

  Future<void> _delete() async {
    final item = widget.existingItem;
    if (item == null || _busy) return;
    final confirmed = await confirmDeleteProduct(context, item.productName);
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    void notify(String key, Map<String, Object?> params) =>
        messenger.showSnackBar(
            SnackBar(content: Text(AppStrings.translate(lang, key, params))));
    final user = context.read<AppConfigProvider>().currentUser;
    setState(() => isLoading = true);
    _watchForSlowServer();
    try {
      await context.read<InventoryManagementProvider>().deleteInventoryItem(
            item.id,
            widget.restaurantId,
            userEmail: user?.email,
            userId: user?.uid,
          );
      notify('product_deleted_msg', {'name': item.productName});
      if (mounted) _pop();
    } catch (e) {
      if (!mounted) return notify('delete_error', {'error': e});
      _show(context.trRead('delete_error', {'error': e}), isError: true);
    } finally {
      _finishSending();
    }
  }

  Future<void> _createCategory() async {
    final catalog = context.read<ProductCatalogProvider>();
    final user = context.read<AppConfigProvider>().currentUser;
    final id = await showDialog<String>(
      context: context,
      builder: (_) => WebCreateNameDialog(
        titleKey: 'new_category_title',
        duplicateKey: 'duplicate_category_error',
        taken: [for (final category in catalog.categories) category.name],
        onCreate: (name) async {
          final created = await catalog.addCategory(
            name,
            widget.restaurantId,
            null,
            userEmail: user?.email,
            userId: user?.uid,
          );
          return created.id;
        },
      ),
    );
    if (id != null && mounted) setState(() => selectedCategoryId = id);
  }

  Future<void> _createLocation() async {
    final inventory = context.read<InventoryManagementProvider>();
    final id = await showDialog<String>(
      context: context,
      builder: (_) => WebCreateNameDialog(
        titleKey: 'new_location_title',
        duplicateKey: 'duplicate_location_error',
        taken: [for (final location in inventory.locations) location.name],
        onCreate: (name) async {
          final created =
              await inventory.addLocation(name, widget.restaurantId, null);
          return created.id;
        },
      ),
    );
    if (id != null && mounted) setState(() => selectedLocationId = id);
  }

  Future<void> _addSuggestedLocations() async {
    try {
      final added = await context
          .read<InventoryManagementProvider>()
          .seedDefaultLocations(widget.restaurantId);
      if (!mounted) return;
      _show(added == 0
          ? context.trRead('suggested_locations_exist')
          : context.trRead('suggested_locations_added', {'count': added}));
    } catch (e) {
      if (!mounted) return;
      _show(context.trRead('suggested_locations_error', {'error': e}),
          isError: true);
    }
  }

  Future<void> _pickImage() async {
    try {
      await pickImage(ImageSource.gallery);
    } catch (e) {
      if (!mounted) return;
      _show(context.trRead('error_with_detail', {'error': e}), isError: true);
    }
  }

  Future<void> _pickExpiry() async {
    final date = await showDatePicker(
      context: context,
      initialDate: expiryDate ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date != null && mounted) setState(() => expiryDate = date);
  }

  Future<void> _printLabel() async {
    final item = widget.existingItem;
    if (item == null) return;
    final locations = context.read<InventoryManagementProvider>().locations;
    await printQrLabels(context, [
      InventoryItemActions(
        item: item,
        restaurantId: widget.restaurantId,
        locationName: locations
            .where((location) => location.id == item.locationId)
            .firstOrNull
            ?.name,
      ),
    ]);
  }

  bool _canManage({bool listen = true}) =>
      Provider.of<AppConfigProvider>(context, listen: listen)
          .canManageRestaurant(widget.restaurantId);

  @override
  Widget build(BuildContext context) {
    final canManage = _canManage();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Dialog(
        insetPadding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxWidth),
          child: LayoutBuilder(
            builder: (context, constraints) => Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(canManage,
                      wide: constraints.maxWidth >= _threeColumnsMinWidth),
                  SizedBox(
                    height: 2,
                    child: _busy ? const LinearProgressIndicator() : null,
                  ),
                  Flexible(
                    child: AbsorbPointer(
                      absorbing: isLoading,
                      child: _lockWhileSaving(SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: _buildBody(canManage, constraints.maxWidth),
                      )),
                    ),
                  ),
                  _buildFooter(canManage,
                      narrow: constraints.maxWidth < _twoColumnsMinWidth),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Lo que se tipee mientras guarda no puede cambiar los datos.
  Widget _lockWhileSaving(Widget child) =>
      ExcludeFocus(excluding: isLoading, child: child);

  Widget _buildHeader(bool canManage, {required bool wide}) {
    final title = Text(
      context.tr(_isEditing ? 'edit_product_title' : 'add_product_title'),
      style: webSans(context,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: WebPalette.title(context)),
    );
    final mode = _isEditing
        ? null
        : IgnorePointer(
            ignoring: _busy || !canManage,
            child: WebSegmentedControl<bool>(
              segments: [
                WebSegment(value: false, label: context.tr('chip_new')),
                WebSegment(value: true, label: context.tr('chip_existing')),
              ],
              selected: isExistingProduct,
              onChanged: _setExisting,
            ),
          );
    final codeEditable = canManage && !isExistingProduct;
    final code = _lockWhileSaving(WebProductText(
      id: 'barcode',
      label: context.tr('barcode_or_qr_label'),
      controller: barcodeController,
      focusNode: _barcodeFocus,
      enabled: codeEditable,
      onSubmitted: _isEditing ? null : _lookup,
      suffix: _isEditing
          ? null
          : FieldIconButton(
              icon: Icons.search_rounded,
              tooltip: context.tr('search'),
              onPressed:
                  codeEditable ? () => _lookup(barcodeController.text) : null,
            ),
    ));
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      decoration: BoxDecoration(
        color: WebPalette.surface2(context),
        border: Border(bottom: BorderSide(color: WebPalette.border(context))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (wide) title else Expanded(child: title),
              if (wide) ...[
                const SizedBox(width: 20),
                if (mode != null) mode,
                const Spacer(),
                SizedBox(width: 320, child: code),
                const SizedBox(width: 8),
              ],
              if (_isEditing) ..._buildItemButtons(canManage),
              WebIconButton(
                icon: Icons.close_rounded,
                tooltip: context.tr('close'),
                onPressed: _close,
              ),
            ],
          ),
          if (!wide) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (mode != null) ...[mode, const SizedBox(width: 12)],
                Expanded(child: code),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildItemButtons(bool canManage) => [
        WebIconButton(
          icon: Icons.qr_code_2_rounded,
          tooltip: context.tr('action_print_qr'),
          onPressed: _busy ? null : _printLabel,
        ),
        const SizedBox(width: 4),
        if (canManage) ...[
          WebIconButton(
            icon: Icons.delete_outline_rounded,
            tooltip: context.tr('action_delete_item'),
            color: WebPalette.danger(context),
            onPressed: _busy ? null : _delete,
          ),
          const SizedBox(width: 4),
        ],
      ];

  Widget _buildBody(bool canManage, double width) {
    final product = _buildProductColumn(canManage && !isExistingProduct);
    final stock = _buildStockColumn(canManage);
    final place = _buildPlaceColumn(canManage);
    final technical = WebProductText(
      id: 'technical',
      label: context.tr(itemType == ItemType.cleaning
          ? 'chemical_safety_label'
          : _isAsset
              ? 'technical_sheet_label'
              : 'allergens_label'),
      controller: technicalNotesController,
      enabled: canManage,
      maxLines: 2,
    );
    final notes = WebProductText(
      id: 'notes',
      label: context.tr('internal_notes_label'),
      controller: inventoryNotesController,
      enabled: canManage,
      maxLines: 2,
    );
    Widget stack(List<Widget> sections) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, section) in sections.indexed)
              Padding(
                padding: EdgeInsets.only(top: index == 0 ? 0 : FormColumn.gap),
                child: section,
              ),
          ],
        );
    if (width >= _threeColumnsMinWidth) {
      return stack([
        FieldRow(gap: _columnGap, children: [product, stock, place]),
        FieldRow(gap: _columnGap, children: [technical, notes]),
      ]);
    }
    if (width >= _twoColumnsMinWidth) {
      return FieldRow(gap: _columnGap, children: [
        stack([product, technical, notes]),
        stack([stock, place]),
      ]);
    }
    return stack([product, stock, place, technical, notes]);
  }

  Widget _buildProductColumn(bool editable) {
    final catalog = context.watch<ProductCatalogProvider>();
    return FormColumn(
      title: context.tr('web_prod_section_product'),
      children: [
        if (isExistingProduct)
          WebProductSelect<Product>(
            id: 'existing',
            label: '${context.tr('select_product_label')} *',
            value: catalog.products
                .where((p) => p.id == selectedExistingProduct?.id)
                .firstOrNull,
            options: {for (final p in catalog.products) p: p.name},
            onChanged: _selectProduct,
            validator: (product) =>
                product == null ? context.trRead('select_product_label') : null,
          )
        else
          WebProductText(
            id: 'name',
            label: context.tr('name_required_label'),
            controller: productNameController,
            focusNode: _nameFocus,
            enabled: editable,
            validator: (value) => FormValidators.validateRequired(
              value,
              fieldName: context.trRead('venue_name_field'),
              lang: context.langCodeRead,
            ),
          ),
        WebProductSelect<String>(
          id: 'category',
          label: context.tr('category_label'),
          value: selectedCategoryId,
          options: {for (final c in catalog.categories) c.id: c.name},
          onChanged:
              editable ? (id) => setState(() => selectedCategoryId = id) : null,
          trailing: editable
              ? FieldIconButton(
                  icon: Icons.add_rounded,
                  tooltip: context.tr('add_category_tooltip'),
                  onPressed: _createCategory,
                )
              : null,
        ),
        FieldRow(children: [
          WebProductText(
            id: 'brand',
            label: context.tr('brand_label'),
            controller: brandController,
            enabled: editable,
          ),
          WebProductText(
            id: 'sku',
            label: 'SKU',
            controller: skuController,
            enabled: editable,
          ),
        ]),
        WebProductText(
          id: 'description',
          label: context.tr('description_label'),
          controller: descriptionController,
          enabled: editable,
        ),
        WebProductImage(
          bytes: productImageBytes,
          url: existingImageUrl,
          onPick: editable ? _pickImage : null,
        ),
      ],
    );
  }

  Widget _number(
    String id,
    String labelKey,
    TextEditingController controller, {
    required bool enabled,
    String? Function(String?)? validator,
  }) =>
      WebProductText(
        id: id,
        label: context.tr(labelKey),
        controller: controller,
        enabled: enabled,
        isNumber: true,
        validator: validator ??
            (value) => FormValidators.validateOptionalNonNegativeNumber(
                  value,
                  fieldName: context.trRead(labelKey),
                  lang: context.langCodeRead,
                ),
      );

  Widget _buildStockColumn(bool canManage) {
    final lang = context.langCode;
    String? required(String? value, String nameKey) =>
        FormValidators.validateNonNegativeNumber(
          value,
          fieldName: context.trRead(nameKey),
          lang: context.langCodeRead,
        );
    return FormColumn(
      title: context.tr('web_prod_section_stock'),
      children: [
        FieldRow(children: [
          WebProductSelect<ItemType>(
            id: 'type',
            label: context.tr('filter_type'),
            value: itemType,
            options: {
              for (final type in ItemType.values)
                type: HospitalityPresets.itemTypeLabel(type, lang),
            },
            onChanged: canManage
                ? (type) => setState(() => itemType = type ?? itemType)
                : null,
          ),
          if (_isAsset)
            WebProductSelect<EquipmentStatus>(
              id: 'status',
              label: context.tr('web_col_status'),
              value: equipmentStatus,
              options: {
                for (final status in EquipmentStatus.values)
                  status: HospitalityPresets.equipmentStatusLabel(status, lang),
              },
              onChanged: canManage
                  ? (status) => setState(
                      () => equipmentStatus = status ?? equipmentStatus)
                  : null,
            ),
        ]),
        FieldRow(children: [
          _number('quantity', 'current_stock_required', quantityController,
              enabled: canManage,
              validator: (value) => required(value, 'current_stock')),
          WebProductText(
            id: 'unit',
            label: '${context.tr('unit_label')} *',
            controller: unitController,
            enabled: canManage,
            validator: (value) => FormValidators.validateRequired(
              value,
              fieldName: context.trRead('unit_label'),
              lang: context.langCodeRead,
            ),
          ),
        ]),
        FieldRow(children: [
          _number('min', 'min_stock_required', minStockController,
              enabled: canManage,
              validator: (value) => required(value, 'min_stock')),
          _number('max', 'max_stock_label', maxStockController,
              enabled: canManage,
              validator: (value) => FormValidators.validateMaxGreaterThanMin(
                    value,
                    minStockController.text,
                    maxFieldName: context.trRead('max_stock_label'),
                    minFieldName: context.trRead('min_stock'),
                    lang: context.langCodeRead,
                  )),
        ]),
        if (context.watch<AppConfigProvider>().canSeeCosts)
          FieldRow(children: [
            _number('cost', 'average_cost_label', costPriceController,
                enabled: canManage),
            _number('purchase', 'last_purchase_label', purchasePriceController,
                enabled: canManage),
          ]),
        if (!_isAsset)
          _number('conversion', 'web_prod_units_per_case',
              conversionFactorController,
              enabled: canManage),
      ],
    );
  }

  Widget _buildPlaceColumn(bool canManage) {
    final inventory = context.watch<InventoryManagementProvider>();
    final lang = context.langCode;
    final expiry = expiryDate;
    return FormColumn(
      title: context.tr('web_prod_section_place'),
      children: [
        WebProductSelect<String>(
          id: 'location',
          label: context.tr('filter_location'),
          value: selectedLocationId,
          options: {for (final l in inventory.locations) l.id: l.name},
          onChanged: canManage
              ? (id) => setState(() => selectedLocationId = id)
              : null,
          trailing: canManage
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  if (inventory.locations.isEmpty)
                    FieldIconButton(
                      icon: Icons.auto_awesome_outlined,
                      tooltip: context.tr('add_suggested_btn'),
                      onPressed: _addSuggestedLocations,
                    ),
                  FieldIconButton(
                    icon: Icons.add_rounded,
                    tooltip: context.tr('add_location_tooltip'),
                    onPressed: _createLocation,
                  ),
                ])
              : null,
        ),
        FieldRow(children: [
          WebProductText(
            id: 'shelf',
            label: context.tr('web_prod_shelf'),
            controller: subLocationController,
            enabled: canManage,
          ),
          WebProductSelect<String?>(
            id: 'station',
            label: context.tr('web_inv_col_station'),
            value: selectedStation,
            options: {
              null: context.tr('no_station_option'),
              for (final station in HospitalityPresets.stations)
                station: HospitalityPresets.stationLabel(station, lang),
            },
            onChanged: canManage
                ? (station) => setState(() => selectedStation = station)
                : null,
          ),
        ]),
        WebProductSelect<String?>(
          id: 'supplier',
          label: context.tr('default_supplier_label'),
          value: selectedSupplierId,
          options: {
            null: context.tr('no_supplier_option'),
            for (final s in inventory.suppliers) s.id: s.name,
          },
          onChanged: canManage
              ? (id) => setState(() => selectedSupplierId = id)
              : null,
        ),
        WebProductDate(
          label: context.tr('expiry_date_label'),
          text: expiry == null
              ? context.tr('not_defined')
              : DateFormat.yMd(lang).format(expiry),
          onTap: canManage ? _pickExpiry : null,
          onClear: canManage && expiry != null
              ? () => setState(() => expiryDate = null)
              : null,
        ),
        FieldRow(children: [
          WebProductCheck(
            label: context.tr('on_shopping_list_check'),
            value: onShoppingList,
            onChanged: canManage
                ? (value) => setState(() => onShoppingList = value)
                : null,
          ),
          _number('to_buy', 'quantity_to_buy_label', quantityToBuyController,
              enabled: canManage && onShoppingList),
        ]),
      ],
    );
  }

  Widget _buildFooter(bool canManage, {required bool narrow}) {
    final notice = _notice ?? lookupMessage;
    final color = notice == null
        ? WebPalette.muted(context)
        : _notice != null && _noticeIsError
            ? WebPalette.danger(context)
            : WebPalette.ink(context);
    final message = Semantics(
      liveRegion: notice != null,
      child: Tooltip(
        message: notice ?? '',
        child: Text(
          notice ??
              context.tr(canManage ? 'web_prod_required' : 'read_only_mode'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: webSans(context, fontSize: 12, color: color),
        ),
      ),
    );
    final buttons = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      children: [
        WebButton(
          label: context.tr(canManage && !_isSlow ? 'cancel' : 'close'),
          enabled: !isLoading || _isSlow,
          onPressed: _close,
        ),
        if (canManage && !_isEditing)
          WebButton(
            label: context.tr('web_prod_save_another'),
            enabled: !_busy,
            onPressed: () => _save(addAnother: true),
          ),
        if (canManage)
          WebPrimaryButton(
            icon: Icons.check_rounded,
            label: context.tr('save'),
            enabled: !_busy,
            onPressed: _save,
          ),
      ],
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: WebPalette.surface2(context),
        border: Border(top: BorderSide(color: WebPalette.border(context))),
      ),
      child: narrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [message, const SizedBox(height: 8), buttons],
            )
          : Row(
              children: [
                Expanded(child: message),
                const SizedBox(width: 12),
                buttons,
              ],
            ),
    );
  }
}
