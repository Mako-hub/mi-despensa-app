import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/menu_models.dart';
import 'package:mi_despensa_app/providers/menu_provider.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/utils/validators.dart';

const double _dialogWidth = 520;

/// Lista de recetas con alta, edición y baja.
class RecipesDialog extends StatelessWidget {
  final MenuProvider menu;
  final List<InventoryItem> items;

  const RecipesDialog({super.key, required this.menu, required this.items});

  void _edit(BuildContext context, [Recipe? recipe]) => showDialog<void>(
        context: context,
        builder: (_) =>
            RecipeEditorDialog(menu: menu, items: items, recipe: recipe),
      );

  Future<void> _delete(BuildContext context, Recipe recipe) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(ctx.tr('menus_delete_recipe_msg', {'name': recipe.name})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await menu.deleteRecipe(recipe.id);
    } catch (e) {
      if (!context.mounted) return;
      messenger.showSnackBar(SnackBar(
          content: Text(context.trRead('error_with_detail', {'error': e}))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: menu,
      builder: (context, _) => AlertDialog(
        title: Text(context.tr('menus_recipes')),
        content: SizedBox(
          width: _dialogWidth,
          child: menu.recipes.isEmpty
              ? Text(context.tr('menus_empty_msg'))
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final recipe in menu.recipes)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(recipe.name),
                        subtitle: Text(context.trPlural(
                            'menus_ingredient_count',
                            recipe.ingredients.length)),
                        onTap: () => _edit(context, recipe),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded),
                          tooltip: context.tr('delete'),
                          onPressed: () => _delete(context, recipe),
                        ),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
          ),
          ElevatedButton(
            onPressed: () => _edit(context),
            child: Text(context.tr('menus_new_recipe')),
          ),
        ],
      ),
    );
  }
}

class _IngredientRow {
  final String itemId;
  final String name;
  final String unit;
  final TextEditingController quantity;

  _IngredientRow(this.itemId, this.name, this.unit, String quantity)
      : quantity = TextEditingController(text: quantity);
}

class RecipeEditorDialog extends StatefulWidget {
  final MenuProvider menu;
  final List<InventoryItem> items;
  final Recipe? recipe;

  const RecipeEditorDialog({
    super.key,
    required this.menu,
    required this.items,
    this.recipe,
  });

  @override
  State<RecipeEditorDialog> createState() => _RecipeEditorDialogState();
}

class _RecipeEditorDialogState extends State<RecipeEditorDialog> {
  late final _name = TextEditingController(text: widget.recipe?.name);
  late List<_IngredientRow> _rows = [
    for (final i in widget.recipe?.ingredients ?? const <RecipeIngredient>[])
      _rowFor(i),
  ];

  /// Filas quitadas: su controlador se libera al cerrar, no en pleno rebuild.
  final List<_IngredientRow> _removedRows = [];
  String? _error;
  bool _saving = false;

  _IngredientRow _rowFor(RecipeIngredient ingredient) {
    final item =
        widget.items.where((i) => i.id == ingredient.itemId).firstOrNull;
    return _IngredientRow(
      ingredient.itemId,
      item?.productName ?? ingredient.name,
      item?.inventoryUnit ?? '',
      ingredient.quantityPerCover.toString(),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    for (final row in [..._rows, ..._removedRows]) {
      row.quantity.dispose();
    }
    super.dispose();
  }

  List<InventoryItem> get _available {
    final used = {for (final row in _rows) row.itemId};
    return widget.items
        .where((i) => i.itemType == ItemType.consumable && !used.contains(i.id))
        .toList()
      ..sort((a, b) =>
          a.productName.toLowerCase().compareTo(b.productName.toLowerCase()));
  }

  Future<void> _save() async {
    final ingredients = [
      for (final row in _rows)
        RecipeIngredient(
          itemId: row.itemId,
          name: row.name,
          quantityPerCover:
              FormValidators.parseLocalizedDouble(row.quantity.text) ?? 0,
        ),
    ];
    final name = _name.text.trim();
    if (name.isEmpty ||
        ingredients.isEmpty ||
        ingredients.any((i) => i.quantityPerCover <= 0)) {
      setState(() => _error = context.trRead('menus_recipe_invalid'));
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.menu.saveRecipe(Recipe(
        id: widget.recipe?.id ?? const Uuid().v4(),
        name: name,
        ingredients: ingredients,
      ));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = context.trRead('error_with_detail', {'error': e});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = _available;
    return AlertDialog(
      title: Text(context.tr(
          widget.recipe == null ? 'menus_new_recipe' : 'menus_edit_recipe')),
      content: SizedBox(
        width: _dialogWidth,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                decoration:
                    InputDecoration(labelText: context.tr('menus_recipe_name')),
              ),
              const SizedBox(height: 12),
              for (final row in _rows) _buildRow(context, row),
              if (available.isNotEmpty)
                DropdownMenu<InventoryItem>(
                  key: ValueKey('add_${_rows.length}'),
                  expandedInsets: EdgeInsets.zero,
                  enableFilter: true,
                  requestFocusOnTap: true,
                  menuHeight: 260,
                  label: Text(context.tr('menus_add_ingredient')),
                  dropdownMenuEntries: [
                    for (final item in available)
                      DropdownMenuEntry(value: item, label: item.productName),
                  ],
                  onSelected: (item) {
                    if (item == null) return;
                    setState(() => _rows = [
                          ..._rows,
                          _IngredientRow(item.id, item.productName,
                              item.inventoryUnit, ''),
                        ]);
                  },
                )
              else if (_rows.isEmpty)
                Text(context.tr('menus_no_items')),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!,
                    style: TextStyle(color: WebPalette.danger(context))),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(context.tr('cancel')),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: Text(context.tr('save')),
        ),
      ],
    );
  }

  Widget _buildRow(BuildContext context, _IngredientRow row) {
    return Padding(
      key: ValueKey(row.itemId),
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(child: Text(row.name)),
          const SizedBox(width: 8),
          SizedBox(
            width: 190,
            child: TextField(
              controller: row.quantity,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText:
                    context.tr('menus_qty_per_cover', {'unit': row.unit}),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            tooltip: context.tr('delete'),
            onPressed: () => setState(() {
              _removedRows.add(row);
              _rows = _rows.where((r) => r != row).toList();
            }),
          ),
        ],
      ),
    );
  }
}
