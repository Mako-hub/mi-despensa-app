import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/screens/inventory/product_form_logic.dart';
import 'package:mi_despensa_app/services/image_labeling_service.dart';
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

class AddEditProductScreen extends ProductFormWidget {
  final String? initialBarcode;

  const AddEditProductScreen({
    super.key,
    super.existingItem,
    required super.restaurantId,
    this.initialBarcode,
  });

  @override
  State<AddEditProductScreen> createState() => _AddEditProductScreenState();
}

class _AddEditProductScreenState extends State<AddEditProductScreen>
    with ProductFormLogic {
  final _formKey = GlobalKey<FormState>();

  ImageLabelingService? _imageLabelingService;
  ProductEntryMode _entryMode = ProductEntryMode.manual;
  List<String> _aiDetectedTexts = [];
  List<String> _aiDetectedLabels = [];

  bool get _supportsMlKit => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  void onInitialDataLoaded() {
    final barcode = widget.initialBarcode?.trim() ?? '';
    if (widget.existingItem != null || barcode.isEmpty) return;
    _entryMode = ProductEntryMode.barcode;
    handleScannedBarcode(barcode);
  }

  @override
  void dispose() {
    _imageLabelingService?.dispose();
    super.dispose();
  }

  Future<void> _pickAndAnalyze(ImageSource source) async {
    final picked = await pickImage(source);
    if (picked != null) await _analyzeImageWithAi(File(picked.path));
  }

  InputDecoration _buildDecoration(String label, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      suffixIcon: suffix,
    );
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
        await handleScannedBarcode(scanned.trim());
      }
      return;
    }

    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const SimpleScannerScreen()),
    );
    if (scanned != null && scanned.trim().isNotEmpty && mounted) {
      await handleScannedBarcode(scanned.trim());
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
      isAnalyzing = true;
      _aiDetectedTexts = [];
      _aiDetectedLabels = [];
      lookupMessage = context.trRead('ai_analyzing_msg');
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
        await handleScannedBarcode(barcodes.first);
        return;
      }

      if (mounted) {
        setState(() {
          if (texts.isEmpty && labels.isEmpty) {
            lookupMessage = context.trRead('ai_nothing_detected_msg');
          } else {
            lookupMessage = context.trRead('ai_suggestions_hint');
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        lookupMessage = context.trRead('ai_analysis_error', {'error': e});
      });
    } finally {
      if (mounted) setState(() => isAnalyzing = false);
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
                  setState(() => productNameController.text = text);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.sell_outlined),
                title: Text(ctx.tr('brand_label')),
                onTap: () {
                  setState(() => brandController.text = text);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.notes_outlined),
                title: Text(ctx.tr('append_to_description')),
                onTap: () {
                  final current = descriptionController.text.trim();
                  setState(() {
                    descriptionController.text =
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

    setState(() => isLoading = true);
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
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _saveProduct() async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    if (!appConfig.canManageRestaurant(widget.restaurantId)) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => isLoading = true);
    try {
      await persistProduct();
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.trRead('product_saved_msg'))),
        );
      }
    } on FormatException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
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
      if (mounted) setState(() => isLoading = false);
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
              if (mounted) setState(() => selectedCategoryId = newCat.id);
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
                          if (mounted && selectedCategoryId == cat.id) {
                            setState(() => selectedCategoryId = null);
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
              if (mounted) setState(() => selectedLocationId = newLoc.id);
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
                          if (mounted && selectedLocationId == loc.id) {
                            setState(() => selectedLocationId = null);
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
              onPressed: isLoading ? null : _printItemQrLabel,
            ),
          if (widget.existingItem != null && canManage)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded,
                  color: AppColors.danger),
              tooltip: context.tr('action_delete_item'),
              onPressed: isLoading ? null : _deleteCurrentItem,
            ),
        ],
      ),
      body: isLoading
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
                            if (isExistingProduct) ...[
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
                onPressed: isAnalyzing ? null : _scanBarcodeAndLookup,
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
                      onPressed: isAnalyzing
                          ? null
                          : () => _pickAndAnalyze(ImageSource.camera),
                      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                      label: Text(context.tr('ai_photo_btn')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isAnalyzing
                          ? null
                          : () => _pickAndAnalyze(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: Text(context.tr('ai_gallery_btn')),
                    ),
                  ),
                ],
              ),
            ],
            if (isAnalyzing) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (lookupMessage != null) ...[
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
                        lookupMessage!,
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
            selected: !isExistingProduct,
            onSelected: (val) => setState(() {
                  isExistingProduct = !val;
                  if (!isExistingProduct) {
                    selectedExistingProduct = null;
                    persistentProductId = null;
                  }
                })),
        const SizedBox(width: 8),
        ChoiceChip(
            label: Text(context.tr('chip_existing')),
            selected: isExistingProduct,
            onSelected: (val) => setState(() => isExistingProduct = val)),
      ],
    );
  }

  Widget _buildExistingProductSelector() {
    return Consumer<ProductCatalogProvider>(
      builder: (context, catalog, _) => DropdownButtonFormField<Product>(
        value: selectedExistingProduct,
        decoration: _buildDecoration(context.tr('select_product_label')),
        items: catalog.products
            .map((p) => DropdownMenuItem(value: p, child: Text(p.name)))
            .toList(),
        onChanged: (p) => setState(() {
          selectedExistingProduct = p;
          if (p != null) {
            persistentProductId = p.id;
            productNameController.text = p.name;
            brandController.text = p.brand ?? '';
            descriptionController.text = p.description ?? '';
            skuController.text = p.sku ?? '';
            barcodeController.text = p.barcode ?? '';
            existingImageUrl = p.imageUrl;
            if (catalog.categories.any((c) => c.id == p.categoryId)) {
              selectedCategoryId = p.categoryId;
            }
            unitController.text = p.unit;
          }
        }),
      ),
    );
  }

  Widget _buildProductFields(bool canManage) {
    final bool productEditable = canManage && !isExistingProduct;
    return Column(
      children: [
        TextFormField(
          controller: productNameController,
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
                      catalog.categories.any((c) => c.id == selectedCategoryId)
                          ? selectedCategoryId
                          : null;
                  return DropdownButtonFormField<String>(
                    value: validCategoryId,
                    decoration: _buildDecoration(context.tr('category_label')),
                    items: catalog.categories
                        .map((c) =>
                            DropdownMenuItem(value: c.id, child: Text(c.name)))
                        .toList(),
                    onChanged: productEditable
                        ? (v) => setState(() => selectedCategoryId = v)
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
            controller: brandController,
            decoration: _buildDecoration(context.tr('brand_label')),
            enabled: productEditable),
        const SizedBox(height: 12),
        TextFormField(
            controller: descriptionController,
            decoration: _buildDecoration(context.tr('description_label')),
            enabled: productEditable,
            maxLines: 2),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
                child: TextFormField(
                    controller: skuController,
                    decoration: _buildDecoration('SKU'),
                    enabled: productEditable)),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: barcodeController,
                decoration: _buildDecoration(
                  context.tr('code_label'),
                  suffix: productEditable
                      ? IconButton(
                          tooltip: context.tr('scan_code_tooltip'),
                          icon: const Icon(Icons.qr_code_scanner_rounded),
                          onPressed: isAnalyzing ? null : _scanBarcodeAndLookup,
                        )
                      : const Icon(Icons.qr_code_scanner_rounded),
                ),
                enabled: productEditable,
                onFieldSubmitted: (value) {
                  if (value.trim().isNotEmpty && productEditable) {
                    handleScannedBarcode(value.trim());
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
    if (productImage != null && productImageBytes != null) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(
          productImageBytes!,
          height: 52,
          width: 52,
          fit: BoxFit.cover,
        ),
      );
    } else if (existingImageUrl != null && existingImageUrl!.isNotEmpty) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          existingImageUrl!,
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
                onPressed: () => pickImage(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: Text(context.tr('camera_btn'))),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: OutlinedButton.icon(
              onPressed: () => pickImage(ImageSource.gallery),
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
        itemType == ItemType.equipment || itemType == ItemType.utensil;
    final lang = context.langCode;
    return Column(
      children: [
        DropdownButtonFormField<ItemType>(
          value: itemType,
          decoration: _buildDecoration(context.tr('item_type_label')),
          items: ItemType.values
              .map((t) => DropdownMenuItem(
                    value: t,
                    child: Text(HospitalityPresets.itemTypeLabel(t, lang)),
                  ))
              .toList(),
          onChanged: canManage
              ? (v) => setState(() => itemType = v ?? ItemType.consumable)
              : null,
        ),
        const SizedBox(height: 12),
        if (isAsset) ...[
          DropdownButtonFormField<EquipmentStatus>(
            value: equipmentStatus,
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
                    () => equipmentStatus = v ?? EquipmentStatus.available)
                : null,
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: quantityController,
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
                controller: unitController,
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
                controller: minStockController,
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
                controller: maxStockController,
                decoration: _buildDecoration(context.tr('max_stock_label')),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                enabled: canManage,
                validator: (v) => FormValidators.validateMaxGreaterThanMin(
                  v,
                  minStockController.text,
                  maxFieldName: context.trRead('max_stock_label'),
                  minFieldName: context.trRead('min_stock'),
                  lang: context.langCodeRead,
                ),
              ),
            ),
          ],
        ),
        if (context.watch<AppConfigProvider>().canSeeCosts) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: costPriceController,
                  decoration:
                      _buildDecoration(context.tr('average_cost_label')),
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
                  controller: purchasePriceController,
                  decoration:
                      _buildDecoration(context.tr('last_purchase_label')),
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
        ],
        if (!isAsset) ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: conversionFactorController,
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
                      inv.locations.any((l) => l.id == selectedLocationId)
                          ? selectedLocationId
                          : null;
                  return DropdownButtonFormField<String>(
                    value: validLocationId,
                    decoration: _buildDecoration(context.tr('filter_location')),
                    items: inv.locations
                        .map((l) =>
                            DropdownMenuItem(value: l.id, child: Text(l.name)))
                        .toList(),
                    onChanged: canManage
                        ? (v) => setState(() => selectedLocationId = v)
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
          controller: subLocationController,
          decoration: _buildDecoration(context.tr('sub_location_label')),
          enabled: canManage,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          value: HospitalityPresets.stations.contains(selectedStation)
              ? selectedStation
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
              canManage ? (v) => setState(() => selectedStation = v) : null,
        ),
        const SizedBox(height: 12),
        Consumer<InventoryManagementProvider>(
          builder: (context, inv, _) {
            if (inv.suppliers.isEmpty) return const SizedBox.shrink();
            final validSupId =
                inv.suppliers.any((s) => s.id == selectedSupplierId)
                    ? selectedSupplierId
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
                    ? (v) => setState(() => selectedSupplierId = v)
                    : null,
              ),
            );
          },
        ),
        TextFormField(
          controller: technicalNotesController,
          decoration: _buildDecoration(
            itemType == ItemType.cleaning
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
          subtitle: Text(expiryDate == null
              ? context.tr('not_defined')
              : DateFormat.yMd(lang).format(expiryDate!)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (expiryDate != null && canManage)
                IconButton(
                  tooltip: context.tr('clear_expiry_tooltip'),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => setState(() => expiryDate = null),
                ),
              const Icon(Icons.calendar_today),
            ],
          ),
          onTap: canManage
              ? () async {
                  final date = await showDatePicker(
                      context: context,
                      initialDate: expiryDate ??
                          DateTime.now().add(const Duration(days: 30)),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100));
                  if (date != null) setState(() => expiryDate = date);
                }
              : null,
        ),
        CheckboxListTile(
          title: Text(context.tr('on_shopping_list_check')),
          value: onShoppingList,
          onChanged:
              canManage ? (v) => setState(() => onShoppingList = v!) : null,
        ),
        if (onShoppingList)
          TextFormField(
            controller: quantityToBuyController,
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
            controller: inventoryNotesController,
            decoration: _buildDecoration(context.tr('internal_notes_label')),
            maxLines: 2,
            enabled: canManage),
      ],
    );
  }
}
