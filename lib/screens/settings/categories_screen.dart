import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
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
          SnackBar(content: Text('No se pudieron cargar las categorías: $e')),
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
          title: const Text('Nueva categoría'),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Nombre',
              hintText: 'Ej. Lácteos, Carnes, Bebidas, Limpieza',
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
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isEmpty) {
                  setLocalState(() => error = 'Escribe un nombre');
                  return;
                }
                final exists = catalog.categories.any(
                  (c) => c.name.trim().toLowerCase() == value.toLowerCase(),
                );
                if (exists) {
                  setLocalState(() => error = 'Ya existe una categoría así');
                  return;
                }
                Navigator.pop(ctx, value);
              },
              child: const Text('Crear'),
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
        SnackBar(content: Text('Categoría "$name" creada.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo crear la categoría: $e')),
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
            'No puedes eliminar "${category.name}": tiene $productCount '
            '${productCount == 1 ? 'producto asignado' : 'productos asignados'}. '
            'Reasígnalos primero.',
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
        title: const Text('¿Eliminar categoría?'),
        content: Text('Se eliminará "${category.name}" del establecimiento.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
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
        SnackBar(content: Text('Categoría "${category.name}" eliminada.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo eliminar: $e')),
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
        appBar: AppBar(title: const Text('Categorías')),
        body: const EmptyState(
          icon: Icons.storefront_outlined,
          title: 'Selecciona un establecimiento',
          message:
              'Necesitas un establecimiento para gestionar sus categorías.',
        ),
      );
    }

    final canManage = appConfig.canManageRestaurant(restaurant.id);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Categorías'),
        actions: [
          if (canManage)
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: 'Nueva categoría',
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
                                  const Text(
                                    'Organiza tu despensa',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Agrupa insumos por rubro (Carnes, Lácteos, Bebidas, Secos) para filtrar rápido.',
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
                        title: 'Categorías',
                        subtitle: categories.isEmpty
                            ? 'Aún no hay categorías creadas.'
                            : '${categories.length} ${categories.length == 1 ? 'categoría disponible' : 'categorías disponibles'}',
                      ),
                      if (categories.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: EmptyState(
                            icon: Icons.category_outlined,
                            title: 'Sin categorías todavía',
                            message:
                                'Crea tus primeras categorías para ordenar el inventario.',
                            action: canManage
                                ? ElevatedButton.icon(
                                    icon: const Icon(Icons.add_rounded,
                                        size: 19),
                                    label: const Text('Crear categoría'),
                                    onPressed: () =>
                                        _showAddCategoryDialog(restaurant.id),
                                  )
                                : null,
                          ),
                        )
                      else
                        ...categories.map((category) {
                          final productCount = inventory.inventoryItems
                              .where((i) => i.categoryId == category.id)
                              .length;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                              child: Row(
                                children: [
                                  const TintedIcon(
                                    icon: Icons.label_outline_rounded,
                                    size: 44,
                                  ),
                                  const SizedBox(width: 13),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          category.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          productCount == 0
                                              ? 'Sin productos asignados'
                                              : '$productCount ${productCount == 1 ? 'producto' : 'productos'}',
                                          style: TextStyle(
                                              fontSize: 12, color: muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (canManage)
                                    IconButton(
                                      icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: AppColors.danger,
                                          size: 21),
                                      tooltip: 'Eliminar categoría',
                                      onPressed: () => _deleteCategory(
                                        category,
                                        productCount,
                                        restaurant.id,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
