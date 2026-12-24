import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/menu_models.dart';
import 'package:mi_despensa_app/providers/menu_provider.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';

/// Asigna receta y cubiertos a un servicio de la semana.
class ServiceDialog extends StatefulWidget {
  final MenuProvider menu;
  final MenuSlot slot;
  final String title;
  final int defaultCovers;

  const ServiceDialog({
    super.key,
    required this.menu,
    required this.slot,
    required this.title,
    required this.defaultCovers,
  });

  @override
  State<ServiceDialog> createState() => _ServiceDialogState();
}

class _ServiceDialogState extends State<ServiceDialog> {
  late final MenuEntry? _entry = widget.menu.entries[widget.slot];
  late final List<Recipe> _recipes = widget.menu.recipes;
  late String? _recipeId = _recipes.any((r) => r.id == _entry?.recipeId)
      ? _entry!.recipeId
      : _recipes.firstOrNull?.id;
  late final _covers =
      TextEditingController(text: '${_entry?.covers ?? widget.defaultCovers}');
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _covers.dispose();
    super.dispose();
  }

  void _submit() {
    final covers = int.tryParse(_covers.text.trim()) ?? 0;
    final recipeId = _recipeId;
    if (covers <= 0 || recipeId == null) {
      setState(() => _error = context.trRead('menus_covers_invalid'));
      return;
    }
    _apply(MenuEntry(recipeId: recipeId, covers: covers));
  }

  Future<void> _apply(MenuEntry? entry) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.menu.setEntry(widget.slot, entry);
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
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: _recipeId,
              isExpanded: true,
              decoration:
                  InputDecoration(labelText: context.tr('menus_recipe')),
              items: [
                for (final recipe in _recipes)
                  DropdownMenuItem(
                    value: recipe.id,
                    child: Text(recipe.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (id) => setState(() => _recipeId = id),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _covers,
              keyboardType: TextInputType.number,
              decoration:
                  InputDecoration(labelText: context.tr('menus_covers')),
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!,
                  style: TextStyle(color: WebPalette.danger(context))),
            ],
          ],
        ),
      ),
      actions: [
        if (_entry != null)
          TextButton(
            onPressed: _saving ? null : () => _apply(null),
            child: Text(context.tr('menus_remove_service')),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(context.tr('cancel')),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: Text(context.tr('save')),
        ),
      ],
    );
  }
}
