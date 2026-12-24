import 'package:flutter/material.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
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

  /// Lo que se imprime de la celda; sin esto, la columna no va al papel.
  final String? Function(T row)? text;

  const WebColumn({
    required this.label,
    required this.cell,
    this.text,
    this.sortKey,
    this.flex = 1,
    this.width,
    this.alignEnd = false,
    this.minTableWidth = 0,
  });

  Widget wrap(Widget child) {
    final cell = WebSheetCell.text(alignEnd: alignEnd, child: child);
    return width == null
        ? Expanded(flex: flex, child: cell)
        : SizedBox(width: width, child: cell);
  }

  /// Un punto de [flex] equivale, en el papel, a este ancho de pantalla.
  static const double _pixelsPerFlex = 50;

  PrintColumn get printed {
    final width = this.width;
    return PrintColumn(
      label,
      flex: width == null ? flex.toDouble() : width / _pixelsPerFlex,
      alignEnd: alignEnd,
    );
  }
}

/// Da acceso a las filas de una [WebDataTable] en el orden en que se ven.
class WebTableController<T> {
  _WebDataTableState<T>? _table;

  /// La planilla para imprimir, con [blanks] al final para escribir a mano.
  PrintSection printSection({
    String? title,
    String? note,
    List<PrintColumn> blanks = const [],
  }) {
    final table = _table;
    final columns = [
      if (table != null)
        for (final column in table.widget.columns)
          if (column.text case final text?) (column.printed, text),
    ];
    return PrintSection(
      title: title,
      note: note,
      columns: [for (final (column, _) in columns) column, ...blanks],
      rows: [
        if (table != null)
          for (final row in table._sorted())
            [for (final (_, text) in columns) text(row)],
      ],
    );
  }
}

/// Planilla de la consola web: encabezado fijo, columnas ordenables y, si se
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

  /// Con esto las filas se pueden tocar enteras.
  final ValueChanged<T>? onRowTap;

  /// Fila abierta en un panel; queda resaltada.
  final String? openId;

  /// Ocupa solo el alto de sus filas en vez de todo el disponible.
  final bool shrinkWrap;
  final WebTableController<T>? controller;

  const WebDataTable({
    super.key,
    required this.rows,
    required this.columns,
    required this.idOf,
    this.initialSort,
    this.initialAscending = true,
    this.selectedIds = const {},
    this.onSelectionChanged,
    this.onRowTap,
    this.openId,
    this.shrinkWrap = false,
    this.controller,
  });

  @override
  State<WebDataTable<T>> createState() => _WebDataTableState<T>();
}

class _WebDataTableState<T> extends State<WebDataTable<T>> {
  late int? _sort = widget.initialSort;
  late bool _ascending = widget.initialAscending;

  @override
  void initState() {
    super.initState();
    widget.controller?._table = this;
  }

  @override
  void didUpdateWidget(WebDataTable<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    _detach(oldWidget.controller);
    widget.controller?._table = this;
  }

  @override
  void dispose() {
    _detach(widget.controller);
    super.dispose();
  }

  void _detach(WebTableController<T>? controller) {
    if (controller?._table == this) controller?._table = null;
  }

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
    return Material(
      color: WebPalette.surface(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = [
            for (final (index, column) in widget.columns.indexed)
              if (constraints.maxWidth >= column.minTableWidth) (index, column),
          ];
          final list = ListView.builder(
            shrinkWrap: widget.shrinkWrap,
            itemExtent: WebSheet.rowHeight,
            itemCount: rows.length,
            itemBuilder: (context, index) =>
                _buildRow(context, columns, rows[index], index),
          );
          return Column(
            mainAxisSize:
                widget.shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
            children: [
              _buildHeader(columns),
              widget.shrinkWrap
                  ? Flexible(child: list)
                  : Expanded(child: WebSheetRules(child: list)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeader(List<(int, WebColumn<T>)> columns) {
    final onSelectionChanged = widget.onSelectionChanged;
    final ids = {for (final row in widget.rows) widget.idOf(row)};
    return WebSheetHeaderRow(
      children: [
        if (onSelectionChanged != null)
          SizedBox(
            width: WebSheetCheckbox.width,
            child: WebSheetCell(
              child: WebSheetSelectAll(
                selected: ids.intersection(widget.selectedIds).length,
                total: ids.length,
                onChanged: (select) => onSelectionChanged(select
                    ? widget.selectedIds.union(ids)
                    : widget.selectedIds.difference(ids)),
              ),
            ),
          ),
        for (final (index, column) in columns)
          column.wrap(WebSheetHeaderLabel(
            column.label,
            active: index == _sort,
            ascending: _ascending,
            onTap: column.sortKey == null ? null : () => _sortBy(index),
          )),
      ],
    );
  }

  Widget _buildRow(
    BuildContext context,
    List<(int, WebColumn<T>)> columns,
    T row,
    int index,
  ) {
    final id = widget.idOf(row);
    final selected = widget.selectedIds.contains(id);
    final onSelectionChanged = widget.onSelectionChanged;
    final onRowTap = widget.onRowTap;
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onSelectionChanged != null)
          SizedBox(
            width: WebSheetCheckbox.width,
            child: WebSheetCell(
              child: WebSheetCheckbox(
                value: selected,
                onChanged: () => onSelectionChanged(selected
                    ? widget.selectedIds.difference({id})
                    : widget.selectedIds.union({id})),
              ),
            ),
          ),
        for (final (_, column) in columns)
          column.wrap(column.cell(context, row)),
      ],
    );
    return Material(
      key: ValueKey(id),
      color: WebSheet.rowColor(context, index,
          highlighted: selected || id == widget.openId),
      shape: Border(bottom: BorderSide(color: WebSheet.rowLine(context))),
      child: onRowTap == null
          ? content
          : InkWell(onTap: () => onRowTap(row), child: content),
    );
  }
}

/// Texto de una celda; null o vacío se muestra como "—".
class WebCellText extends StatelessWidget {
  final String? text;
  final Color? color;
  final bool strong;

  /// Letra de consola, para números y fechas.
  final bool mono;

  /// Muestra el texto completo al pasar el mouse, para lo que se corta.
  final bool tooltip;

  const WebCellText(
    this.text, {
    super.key,
    this.color,
    this.strong = false,
    this.mono = false,
    this.tooltip = false,
  });

  @override
  Widget build(BuildContext context) {
    final value = text?.trim() ?? '';
    final textColor = value.isEmpty
        ? WebPalette.muted(context)
        : color ??
            (strong ? WebPalette.title(context) : WebPalette.ink2(context));
    final weight = strong ? FontWeight.w600 : FontWeight.w400;
    final label = Text(
      value.isEmpty ? '—' : value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: mono
          ? webMono(context, fontSize: 11, fontWeight: weight, color: textColor)
          : webSans(
              context,
              fontSize: strong ? 12.5 : 11.5,
              fontWeight: weight,
              color: textColor,
            ),
    );
    if (!tooltip || value.isEmpty) return label;
    return Tooltip(
      message: value,
      waitDuration: const Duration(milliseconds: 600),
      child: label,
    );
  }
}
