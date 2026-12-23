import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';

/// Columna de [WebDataTable]. Con [sortKey] se puede ordenar tocando el título.
class WebColumn<T> {
  final String label;
  final int flex;
  final double? width;
  final bool alignEnd;

  /// Ancho de tabla desde el que se muestra; 0 = siempre.
  final double minTableWidth;
  final Comparable<Object>? Function(T row)? sortKey;
  final Widget Function(BuildContext context, T row) cell;

  const WebColumn({
    required this.label,
    required this.cell,
    this.sortKey,
    this.flex = 1,
    this.width,
    this.alignEnd = false,
    this.minTableWidth = 0,
  });

  Widget wrap(Widget child) {
    final padded = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Align(
        alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
        child: child,
      ),
    );
    return width == null
        ? Expanded(flex: flex, child: padded)
        : SizedBox(width: width, child: padded);
  }
}

/// Tabla de la consola web: encabezado fijo, columnas ordenables y, si se
/// pasa [onSelectionChanged], selección múltiple.
class WebDataTable<T> extends StatefulWidget {
  final List<T> rows;
  final List<WebColumn<T>> columns;
  final String Function(T row) idOf;

  /// Orden inicial; null respeta el orden de [rows].
  final int? initialSort;
  final bool initialAscending;
  final Set<String> selectedIds;
  final ValueChanged<Set<String>>? onSelectionChanged;

  /// Ocupa solo el alto de sus filas en vez de todo el disponible.
  final bool shrinkWrap;

  const WebDataTable({
    super.key,
    required this.rows,
    required this.columns,
    required this.idOf,
    this.initialSort,
    this.initialAscending = true,
    this.selectedIds = const {},
    this.onSelectionChanged,
    this.shrinkWrap = false,
  });

  @override
  State<WebDataTable<T>> createState() => _WebDataTableState<T>();
}

class _WebDataTableState<T> extends State<WebDataTable<T>> {
  static const double _rowHeight = 46;
  static const double _checkboxWidth = 40;
  static const double _sidePadding = 8;

  late int? _sort = widget.initialSort;
  late bool _ascending = widget.initialAscending;

  void _sortBy(int index) => setState(() {
        _ascending = index != _sort || !_ascending;
        _sort = index;
      });

  List<T> _sorted() {
    final sort = _sort;
    final key = sort == null ? null : widget.columns[sort].sortKey;
    if (key == null) return widget.rows;
    final entries = [
      for (final (index, row) in widget.rows.indexed)
        (index: index, key: key(row), row: row),
    ];
    entries.sort((a, b) {
      final (keyA, keyB) = (a.key, b.key);
      // Lo que no tiene dato va al final en los dos sentidos.
      if (keyA == null || keyB == null) {
        if (keyA != null) return -1;
        if (keyB != null) return 1;
        return a.index.compareTo(b.index);
      }
      final result = keyA.compareTo(keyB);
      if (result == 0) return a.index.compareTo(b.index);
      return _ascending ? result : -result;
    });
    return [for (final entry in entries) entry.row];
  }

  @override
  Widget build(BuildContext context) {
    final rows = _sorted();
    return WebCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(WebColors.radius - 1),
        child: Material(
          type: MaterialType.transparency,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = [
                for (final (index, column) in widget.columns.indexed)
                  if (constraints.maxWidth >= column.minTableWidth)
                    (index, column),
              ];
              final list = ListView.builder(
                shrinkWrap: widget.shrinkWrap,
                itemExtent: _rowHeight,
                itemCount: rows.length,
                itemBuilder: (context, index) =>
                    _buildRow(context, columns, rows[index]),
              );
              return Column(
                mainAxisSize:
                    widget.shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  _buildHeader(context, columns),
                  widget.shrinkWrap
                      ? Flexible(child: list)
                      : Expanded(child: list),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, List<(int, WebColumn<T>)> columns) {
    final onSelectionChanged = widget.onSelectionChanged;
    final ids = {for (final row in widget.rows) widget.idOf(row)};
    final count = ids.intersection(widget.selectedIds).length;
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: _sidePadding),
      color: WebPalette.surface2(context),
      child: Row(
        children: [
          if (onSelectionChanged != null)
            SizedBox(
              width: _checkboxWidth,
              child: Tooltip(
                message: context.tr('web_inv_select_all'),
                child: Checkbox(
                  tristate: true,
                  value: count == 0
                      ? false
                      : count == ids.length
                          ? true
                          : null,
                  onChanged: (_) => onSelectionChanged(count < ids.length
                      ? widget.selectedIds.union(ids)
                      : widget.selectedIds.difference(ids)),
                ),
              ),
            ),
          for (final (index, column) in columns)
            column.wrap(_buildHeaderLabel(context, index, column)),
        ],
      ),
    );
  }

  Widget _buildHeaderLabel(
      BuildContext context, int index, WebColumn<T> column) {
    final active = index == _sort;
    final color =
        active ? WebPalette.title(context) : WebPalette.muted(context);
    final label = Text(
      column.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: webSans(
        context,
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    );
    if (column.sortKey == null) return label;
    return InkWell(
      onTap: () => _sortBy(index),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: label),
          if (active)
            Icon(
              _ascending
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 13,
              color: color,
            ),
        ],
      ),
    );
  }

  Widget _buildRow(
      BuildContext context, List<(int, WebColumn<T>)> columns, T row) {
    final id = widget.idOf(row);
    final selected = widget.selectedIds.contains(id);
    final onSelectionChanged = widget.onSelectionChanged;
    return Container(
      key: ValueKey(id),
      padding: const EdgeInsets.symmetric(horizontal: _sidePadding),
      decoration: BoxDecoration(
        color: selected ? WebPalette.primarySoft(context) : null,
        border: Border(bottom: BorderSide(color: WebPalette.border(context))),
      ),
      child: Row(
        children: [
          if (onSelectionChanged != null)
            SizedBox(
              width: _checkboxWidth,
              child: Checkbox(
                value: selected,
                onChanged: (_) => onSelectionChanged(selected
                    ? widget.selectedIds.difference({id})
                    : widget.selectedIds.union({id})),
              ),
            ),
          for (final (_, column) in columns)
            column.wrap(column.cell(context, row)),
        ],
      ),
    );
  }
}

/// Texto de una celda; null o vacío se muestra como "—".
class WebCellText extends StatelessWidget {
  final String? text;
  final Color? color;
  final bool strong;

  /// Muestra el texto completo al pasar el mouse, para lo que se corta.
  final bool tooltip;

  const WebCellText(
    this.text, {
    super.key,
    this.color,
    this.strong = false,
    this.tooltip = false,
  });

  @override
  Widget build(BuildContext context) {
    final value = text?.trim() ?? '';
    final label = Text(
      value.isEmpty ? '—' : value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: webTabular(webSans(
        context,
        fontSize: strong ? 13 : 12.5,
        fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
        color: value.isEmpty
            ? WebPalette.muted(context)
            : color ??
                (strong ? WebPalette.title(context) : WebPalette.ink2(context)),
      )),
    );
    if (!tooltip || value.isEmpty) return label;
    return Tooltip(
      message: value,
      waitDuration: const Duration(milliseconds: 600),
      child: label,
    );
  }
}
