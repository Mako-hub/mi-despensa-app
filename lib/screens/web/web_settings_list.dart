import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_settings_form.dart';
import 'package:mi_despensa_app/screens/web/web_side_panel.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/item_group.dart';
import 'package:provider/provider.dart';

/// Claves de los textos propios de una lista de Ajustes.
class WebSettingsTexts {
  final String title;
  final String add;
  final String edit;
  final String deleteTitle;
  final String deleteMessage;
  final String deleted;
  final String emptyTitle;
  final String emptyMessage;

  const WebSettingsTexts({
    required this.title,
    required this.add,
    required this.edit,
    required this.deleteTitle,
    required this.deleteMessage,
    required this.deleted,
    required this.emptyTitle,
    required this.emptyMessage,
  });
}

/// Lista de Ajustes (ubicaciones, categorías o proveedores): planilla con
/// buscador y, al costado, la ficha para crear, editar o eliminar.
class WebSettingsList<T extends Object> extends StatefulWidget {
  final String restaurantId;
  final WebFormController form;

  /// Qué productos cuelgan de cada fila; null si no les pertenece ninguno.
  final ItemGroup? group;
  final WebSettingsTexts texts;
  final List<T> rows;
  final String Function(T row) idOf;
  final String Function(T row) nameOf;

  /// Otros datos donde busca el buscador, además del nombre.
  final List<String?> Function(T row) searchIn;

  /// Columnas después del nombre; la cantidad de productos se agrega sola.
  final List<WebColumn<T>> columns;
  final List<Widget> toolbar;
  final bool loading;

  /// Falla al traer la lista; se muestra si quedó vacía.
  final String? error;

  /// null = uno nuevo.
  final List<WebFormField> Function(T? row) fieldsOf;
  final Map<String, String> Function(FormValues values, T? row) validate;
  final Future<String> Function(FormValues values, T? row) onSave;
  final Future<void> Function(T row) onDelete;

  const WebSettingsList({
    super.key,
    required this.restaurantId,
    required this.form,
    this.group,
    required this.texts,
    required this.rows,
    required this.idOf,
    required this.nameOf,
    required this.searchIn,
    required this.columns,
    this.toolbar = const [],
    this.loading = false,
    this.error,
    required this.fieldsOf,
    required this.validate,
    required this.onSave,
    required this.onDelete,
  });

  @override
  State<WebSettingsList<T>> createState() => _WebSettingsListState<T>();
}

class _WebSettingsListState<T extends Object>
    extends State<WebSettingsList<T>> {
  static const double _sideBySideMinWidth = 900;

  final _table = WebTableController<T>();

  /// Cambia al abrir otra ficha, para empezar con el formulario limpio.
  int _formId = 0;
  String _search = '';
  String? _openId;
  bool _adding = false;
  bool _deleting = false;

  void _show({String? id, bool adding = false}) => setState(() {
        _openId = id;
        _adding = adding;
        _formId++;
      });

  Future<void> _open({String? id, bool adding = false}) async {
    if (_deleting) return;
    if (await widget.form.canLeave(context) && mounted) {
      _show(id: id, adding: adding);
    }
  }

  Future<void> _delete(T row) async {
    final inventory = context.read<InventoryManagementProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    final id = widget.idOf(row);
    final name = widget.nameOf(row);
    setState(() => _deleting = true);
    String? message;
    try {
      final group = widget.group;
      final count = group == null
          ? 0
          : await inventory.countItems(widget.restaurantId, group, id);
      if (!mounted) return;
      final target = await _askDelete(id, name, count);
      if (target != null) {
        // Si esto falla no se elimina: los productos quedarían sueltos.
        if ((group, target.id) case (final group?, final to?)) {
          await inventory.moveItems(widget.restaurantId, group, id, to);
        }
        await widget.onDelete(row);
        message =
            AppStrings.translate(lang, widget.texts.deleted, {'name': name});
        if (mounted) _show();
      }
    } catch (e) {
      message = AppStrings.translate(lang, 'delete_error', {'error': e});
    }
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
    if (mounted) setState(() => _deleting = false);
  }

  /// null = no eliminar.
  Future<_DeleteTarget?> _askDelete(String id, String name, int count) =>
      showDialog<_DeleteTarget>(
        context: context,
        builder: (_) => _DeleteDialog(
          texts: widget.texts,
          name: name,
          count: count,
          options: {
            for (final other in widget.rows)
              if (widget.idOf(other) != id)
                widget.idOf(other): widget.nameOf(other),
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final texts = widget.texts;
    final inventory = context.watch<InventoryManagementProvider>();
    final counts = <String, int>{};
    for (final item in inventory.inventoryItems) {
      if (widget.group?.idOf(item) case final id?) {
        counts[id] = (counts[id] ?? 0) + 1;
      }
    }
    int countOf(T row) => counts[widget.idOf(row)] ?? 0;

    final search = InventoryQuery.fold(_search.trim());
    final visible = [
      for (final row in widget.rows)
        if ([widget.nameOf(row), ...widget.searchIn(row)].any((text) =>
            text != null && InventoryQuery.fold(text).contains(search)))
          row,
    ];
    final open =
        widget.rows.where((row) => widget.idOf(row) == _openId).firstOrNull;

    return WebTablePage(
      toolbar: [
        WebSearchField(
          hint: 'search',
          onChanged: (text) => setState(() => _search = text),
        ),
        WebPrintButton(
          enabled: visible.isNotEmpty,
          sheet: () => PrintSheet(
            title: context.trRead(texts.title),
            note: printSearch(_search),
            sections: [_table.printSection()],
          ),
        ),
        WebPrimaryButton(
          dense: true,
          icon: Icons.add_rounded,
          label: context.tr(texts.add),
          // Sin la lista no se sabe qué nombres están usados.
          enabled:
              widget.rows.isNotEmpty || !widget.loading && widget.error == null,
          onPressed: () => _open(adding: true),
        ),
        ...widget.toolbar,
      ],
      child: WebSidePanelLayout(
        sideBySideMinWidth: _sideBySideMinWidth,
        panel: open == null && !_adding ? null : _buildPanel(open),
        child: visible.isEmpty
            ? _buildEmpty()
            : _buildTable(visible, open, countOf),
      ),
    );
  }

  Widget _buildEmpty() {
    if (widget.loading) return const WebTableLoading();
    if (widget.rows.isNotEmpty) {
      return WebTableEmpty(
        icon: Icons.search_off_rounded,
        title: context.tr('no_results_title'),
      );
    }
    final error = widget.error;
    return WebTableEmpty(
      icon:
          error == null ? Icons.playlist_add_rounded : Icons.cloud_off_rounded,
      title: error ?? context.tr(widget.texts.emptyTitle),
      message: error == null ? context.tr(widget.texts.emptyMessage) : null,
    );
  }

  Widget _buildTable(List<T> rows, T? open, int Function(T row) countOf) {
    final openInventory = WebShellScope.maybeOf(context)?.onOpenInventory;
    return WebDataTable<T>(
      controller: _table,
      rows: rows,
      idOf: widget.idOf,
      initialSort: 0,
      openId: open == null ? null : widget.idOf(open),
      onRowTap: (row) =>
          _open(id: identical(row, open) ? null : widget.idOf(row)),
      columns: [
        WebColumn(
          label: context.tr('name'),
          flex: 4,
          sortKey: (row) => InventoryQuery.fold(widget.nameOf(row)),
          text: widget.nameOf,
          cell: (_, row) =>
              WebCellText(widget.nameOf(row), strong: true, tooltip: true),
        ),
        ...widget.columns,
        if (widget.group case final group?)
          WebColumn(
            label: context.tr('web_set_products'),
            width: 110,
            alignEnd: true,
            sortKey: countOf,
            text: (row) => '${countOf(row)}',
            cell: (context, row) => countOf(row) == 0 || openInventory == null
                ? WebCellText('${countOf(row)}', mono: true)
                : Tooltip(
                    message: context.tr('web_set_view_products'),
                    child: WebRowButton(
                      label: '${countOf(row)}',
                      // La consola pregunta si hay cambios sin guardar.
                      onPressed: () =>
                          openInventory(group.query(widget.idOf(row))),
                    ),
                  ),
          ),
      ],
    );
  }

  Widget _buildPanel(T? row) => WebCard(
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(
                            row == null ? widget.texts.add : widget.texts.edit),
                        style: webSans(
                          context,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: WebPalette.title(context),
                        ),
                      ),
                    ),
                    WebIconButton(
                      icon: Icons.close_rounded,
                      tooltip: context.tr('close'),
                      onPressed: _open,
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: WebPalette.border(context)),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: WebSettingsForm(
                    key: ValueKey(_formId),
                    controller: widget.form,
                    autofocus: true,
                    enabled: !_deleting,
                    fields: widget.fieldsOf(row),
                    validate: (values) => widget.validate(values, row),
                    onSave: (values) => widget.onSave(values, row),
                    onSaved: _show,
                    actions: [
                      if (row != null)
                        WebButton(
                          icon: Icons.delete_outline_rounded,
                          label: context.tr('delete'),
                          enabled: !_deleting,
                          onPressed: () => _delete(row),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

/// Respuesta de [_DeleteDialog]: a dónde pasar los productos, si los hay.
class _DeleteTarget {
  final String? id;

  const _DeleteTarget(this.id);
}

class _DeleteDialog extends StatefulWidget {
  final WebSettingsTexts texts;
  final String name;
  final int count;
  final Map<String, String> options;

  const _DeleteDialog({
    required this.texts,
    required this.name,
    required this.count,
    required this.options,
  });

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  String? _target;

  @override
  Widget build(BuildContext context) {
    final moving = widget.count > 0;
    final stuck = moving && widget.options.isEmpty;
    final options = widget.options.entries.toList()
      ..sort((a, b) =>
          InventoryQuery.fold(a.value).compareTo(InventoryQuery.fold(b.value)));
    return AlertDialog(
      title: Text(context.tr(widget.texts.deleteTitle)),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(moving
                ? context.trPlural(
                    'web_set_move_msg', widget.count, {'name': widget.name})
                : context
                    .tr(widget.texts.deleteMessage, {'name': widget.name})),
            if (moving) const SizedBox(height: 14),
            if (stuck)
              Text(context.tr('web_set_no_target'))
            else if (moving)
              DropdownButtonFormField<String>(
                isExpanded: true,
                value: _target,
                decoration:
                    InputDecoration(labelText: context.tr('web_set_move_to')),
                items: [
                  for (final option in options)
                    DropdownMenuItem(
                      value: option.key,
                      child: Text(option.value,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (id) => setState(() => _target = id),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr(stuck ? 'close' : 'cancel')),
        ),
        if (!stuck)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: WebPalette.danger(context),
              foregroundColor: WebPalette.surface(context),
            ),
            onPressed: moving && _target == null
                ? null
                : () => Navigator.pop(context, _DeleteTarget(_target)),
            child: Text(context.tr(moving ? 'web_set_move_btn' : 'delete')),
          ),
      ],
    );
  }
}
