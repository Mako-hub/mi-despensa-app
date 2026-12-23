import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  Future<void> _loadData() async {
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final catalog = Provider.of<ProductCatalogProvider>(context, listen: false);
    final inventory =
        Provider.of<InventoryManagementProvider>(context, listen: false);
    final restaurantId = appConfig.selectedRestaurant?.id;

    if (restaurantId == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      await Future.wait([
        catalog.loadCategories(restaurantId),
        if (inventory.inventoryItems.isEmpty)
          inventory.loadInventoryItems(restaurantId),
      ]);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text(context.trRead('categories_load_error', {'error': e})),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showAddCategoryDialog(String restaurantId) async {
    final catalog = Provider.of<ProductCatalogProvider>(context, listen: false);
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;
    final controller = TextEditingController();
    String? error;

    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: Text(ctx.tr('new_category_title')),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: ctx.tr('name'),
              hintText: ctx.tr('category_name_hint'),
              errorText: error,
            ),
            onSubmitted: (_) {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.pop(ctx, value);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ctx.tr('cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isEmpty) {
                  setLocalState(() => error = ctx.trRead('write_a_name'));
                  return;
                }
                final exists = catalog.categories.any(
                  (c) => c.name.trim().toLowerCase() == value.toLowerCase(),
                );
                if (exists) {
                  setLocalState(
                      () => error = ctx.trRead('duplicate_category_error'));
                  return;
                }
                Navigator.pop(ctx, value);
              },
              child: Text(ctx.tr('create')),
            ),
          ],
        ),
      ),
    );

    controller.dispose();
    if (name == null || !mounted) return;

    try {
      await catalog.addCategory(
        name,
        restaurantId,
        null,
        userEmail: user?.email,
        userId: user?.uid,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.trRead('category_created_msg', {'name': name})),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.trRead('category_create_error', {'error': e})),
        ),
      );
    }
  }

  Future<void> _showEditCategoryDialog(
    ProductCategory category,
    String restaurantId,
  ) async {
    final catalog = Provider.of<ProductCatalogProvider>(context, listen: false);
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;
    final controller = TextEditingController(text: category.name);
    String? error;

    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: Text(ctx.tr('edit')),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: ctx.tr('name'),
              hintText: ctx.tr('category_name_hint'),
              errorText: error,
            ),
            onSubmitted: (_) {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.pop(ctx, value);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ctx.tr('cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isEmpty) {
                  setLocalState(() => error = ctx.trRead('write_a_name'));
                  return;
                }
                final exists = catalog.categories.any(
                  (c) =>
                      c.id != category.id &&
                      c.name.trim().toLowerCase() == value.toLowerCase(),
                );
                if (exists) {
                  setLocalState(
                      () => error = ctx.trRead('duplicate_category_error'));
                  return;
                }
                Navigator.pop(ctx, value);
              },
              child: Text(ctx.tr('save')),
            ),
          ],
        ),
      ),
    );

    controller.dispose();
    if (name == null || name == category.name || !mounted) return;

    try {
      await catalog.updateCategory(
        ProductCategory(
          id: category.id,
          name: name,
          description: category.description,
          restaurantId: category.restaurantId,
        ),
        restaurantId,
        userEmail: user?.email,
        userId: user?.uid,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.trRead('category_created_msg', {'name': name})),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('delete_error', {'error': e}))),
      );
    }
  }

  Future<void> _deleteCategory(
    ProductCategory category,
    int productCount,
    String restaurantId,
  ) async {
    if (productCount > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.trPluralRead('category_has_products_msg', productCount, {
              'name': category.name,
            }),
          ),
        ),
      );
      return;
    }

    final catalog = Provider.of<ProductCatalogProvider>(context, listen: false);
    final user =
        Provider.of<AppConfigProvider>(context, listen: false).currentUser;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('delete_category_title')),
        content: Text(ctx.tr('delete_category_msg', {'name': category.name})),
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

    if (confirm != true) return;

    try {
      await catalog.deleteCategory(
        category.id,
        restaurantId,
        userEmail: user?.email,
        userId: user?.uid,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              context.trRead('category_deleted_msg', {'name': category.name})),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.trRead('delete_error', {'error': e}))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final restaurant = appConfig.selectedRestaurant;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);

    if (restaurant == null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.tr('categories'))),
        body: EmptyState(
          icon: Icons.storefront_outlined,
          title: context.tr('select_restaurant_title'),
          message: context.tr('categories_need_restaurant'),
        ),
      );
    }

    final canManage = appConfig.canManageRestaurant(restaurant.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('categories')),
        actions: [
          if (canManage)
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: context.tr('new_category_title'),
              onPressed: () => _showAddCategoryDialog(restaurant.id),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Consumer2<ProductCatalogProvider, InventoryManagementProvider>(
              builder: (context, catalog, inventory, _) {
                final categories = catalog.categories;

                return RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color:
                              theme.colorScheme.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: theme.colorScheme.primary
                                .withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          children: [
                            const TintedIcon(
                              icon: Icons.category_outlined,
                              size: 48,
                              iconSize: 24,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.tr('categories_banner_title'),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    context.tr('categories_banner_sub'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: muted,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      SectionHeader(
                        title: context.tr('categories'),
                        subtitle: categories.isEmpty
                            ? context.tr('categories_empty_sub')
                            : context.trPlural(
                                'categories_count_sub', categories.length),
                      ),
                      if (categories.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: EmptyState(
                            icon: Icons.category_outlined,
                            title: context.tr('no_categories_title'),
                            message: context.tr('no_categories_msg'),
                            action: canManage
                                ? ElevatedButton.icon(
                                    icon:
                                        const Icon(Icons.add_rounded, size: 19),
                                    label:
                                        Text(context.tr('create_category_btn')),
                                    onPressed: () =>
                                        _showAddCategoryDialog(restaurant.id),
                                  )
                                : null,
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              const gap = 8.0;
                              final cols = constraints.maxWidth >= 1100
                                  ? 3
                                  : constraints.maxWidth >= 680
                                      ? 2
                                      : 1;
                              final cardWidth =
                                  (constraints.maxWidth - gap * (cols - 1)) /
                                      cols;
                              return Wrap(
                                spacing: gap,
                                runSpacing: gap,
                                children: categories.map((category) {
                                  final productCount = inventory.inventoryItems
                                      .where((i) => i.categoryId == category.id)
                                      .length;

                                  return SizedBox(
                                    width: cardWidth,
                                    child: Card(
                                      margin: EdgeInsets.zero,
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            10, 10, 6, 10),
                                        child: Row(
                                          children: [
                                            const TintedIcon(
                                              icon: Icons.label_outline_rounded,
                                              size: 32,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    category.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  Text(
                                                    productCount == 0
                                                        ? context.tr(
                                                            'no_assigned_products')
                                                        : context.trPlural(
                                                            'assigned_products_count',
                                                            productCount),
                                                    style: TextStyle(
                                                        fontSize: 11,
                                                        color: muted),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (canManage) ...[
                                              IconButton(
                                                icon: const Icon(
                                                    Icons.edit_outlined,
                                                    size: 18),
                                                tooltip: context.tr('edit'),
                                                onPressed: () =>
                                                    _showEditCategoryDialog(
                                                  category,
                                                  restaurant.id,
                                                ),
                                              ),
                                              IconButton(
                                                icon: const Icon(
                                                    Icons
                                                        .delete_outline_rounded,
                                                    color: AppColors.danger,
                                                    size: 18),
                                                tooltip: context.tr(
                                                    'delete_category_tooltip'),
                                                onPressed: () =>
                                                    _deleteCategory(
                                                  category,
                                                  productCount,
                                                  restaurant.id,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
