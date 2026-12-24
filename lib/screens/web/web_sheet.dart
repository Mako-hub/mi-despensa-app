import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';

/// Piezas del formato planilla: listas compactas, de borde a borde y con
/// letra de consola en títulos, números y fechas.
class WebSheet {
  const WebSheet._();

  static const double rowHeight = 24;
  static const double headerHeight = 24;
  static const double controlHeight = 26;
  static const double controlRadius = 4;

  /// Ámbar suave sobre el gris de la planilla.
  static Color tint(BuildContext context, double strength) => Color.alphaBlend(
        WebPalette.primary(context).withValues(alpha: strength),
        WebPalette.surface2(context),
      );

  /// Encabezado de un grupo: el ámbar de los títulos de columna, más oscuro.
  static Color groupColor(BuildContext context) =>
      tint(context, WebPalette.isDark(context) ? 0.05 : 0.24);

  static Color rowLine(BuildContext context) =>
      WebPalette.border(context).withValues(alpha: 0.8);

  static Color columnLine(BuildContext context) =>
      WebPalette.border(context).withValues(alpha: 0.45);

  /// Fondo de una fila; opaco, para tapar los renglones de abajo.
  static Color rowColor(
    BuildContext context,
    int index, {
    bool highlighted = false,
  }) {
    if (highlighted) return tint(context, 0.18);
    final surface = WebPalette.surface(context);
    return index.isEven
        ? surface
        : Color.alphaBlend(
            WebPalette.surface2(context).withValues(alpha: 0.7),
            surface,
          );
  }
}

/// Título en mayúsculas con la cantidad al lado y las acciones a la derecha.
class WebSheetHeader extends StatelessWidget {
  final String title;
  final String? count;
  final List<Widget> actions;

  const WebSheetHeader({
    super.key,
    required this.title,
    this.count,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final count = this.count;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      child: SizedBox(
        height: WebColors.controlHeight,
        child: Row(
          children: [
            Text(
              title.toUpperCase(),
              style: webMono(
                context,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: WebPalette.title(context),
                letterSpacing: 0.64,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: count == null
                  ? const SizedBox.shrink()
                  : Text(
                      count,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: webMono(
                        context,
                        fontSize: 11,
                        color: WebPalette.muted(context),
                      ),
                    ),
            ),
            for (final action in actions) ...[
              const SizedBox(width: 6),
              action,
            ],
          ],
        ),
      ),
    );
  }
}

/// Un número grande con su nombre; con [onTap] filtra la lista.
class WebSheetTile {
  final String label;
  final String value;

  /// null = color del título.
  final Color? color;
  final bool active;
  final VoidCallback? onTap;

  const WebSheetTile({
    required this.label,
    required this.value,
    this.color,
    this.active = false,
    this.onTap,
  });
}

/// Casilleros con números grandes, todos del mismo ancho.
class WebSheetTiles extends StatelessWidget {
  final List<WebSheetTile> tiles;

  const WebSheetTiles({super.key, required this.tiles});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 7),
        child: Row(
          children: [
            for (final (index, tile) in tiles.indexed) ...[
              if (index > 0) const SizedBox(width: 6),
              Expanded(child: _buildTile(context, tile)),
            ],
          ],
        ),
      );

  Widget _buildTile(BuildContext context, WebSheetTile tile) {
    final clickable = tile.onTap != null;
    return Semantics(
      button: clickable,
      selected: clickable ? tile.active : null,
      child: Material(
        color: WebPalette.surface(context),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
          side: BorderSide(
            color: tile.active
                ? WebPalette.primary(context)
                : WebPalette.border(context),
            width: tile.active ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: tile.onTap,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                child: Text(
                  tile.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: webMono(
                    context,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: tile.color ?? WebPalette.primaryInk(context),
                    height: 1.2,
                  ),
                ),
              ),
              Ink(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                color: WebSheet.tint(context, tile.active ? 0.22 : 0.12),
                child: Text(
                  tile.label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: webMono(
                    context,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.primaryInk(context),
                    letterSpacing: 0.76,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Franja de búsqueda, filtros y acciones encima de la planilla.
class WebSheetToolbar extends StatelessWidget {
  final Widget child;

  const WebSheetToolbar({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: WebPalette.surface2(context),
          border: Border.symmetric(
            horizontal: BorderSide(color: WebPalette.border(context)),
          ),
        ),
        child: child,
      );
}

/// Franja que titula una planilla cuando hay varias en la misma pantalla.
class WebSheetSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final int? count;
  final double height;

  /// null = gris de las barras.
  final Color? color;
  final List<Widget> actions;

  const WebSheetSection({
    super.key,
    required this.title,
    this.subtitle,
    this.count,
    this.height = 36,
    this.color,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final note = webMono(
      context,
      fontSize: 11,
      color: WebPalette.muted(context),
    );
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: color ?? WebPalette.surface2(context),
        border: Border(top: BorderSide(color: WebPalette.border(context))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: webSans(
                          context,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: WebPalette.title(context),
                        ),
                      ),
                    ),
                    if (count != null) ...[
                      const SizedBox(width: 8),
                      Text('$count', style: note),
                    ],
                  ],
                ),
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: note,
                  ),
              ],
            ),
          ),
          for (final action in actions) ...[const SizedBox(width: 6), action],
        ],
      ),
    );
  }
}

/// Fila de títulos de columna.
class WebSheetHeaderRow extends StatelessWidget {
  final List<Widget> children;

  const WebSheetHeaderRow({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Container(
        height: WebSheet.headerHeight,
        decoration: BoxDecoration(
          color: WebSheet.tint(context, 0.12),
          border: Border(
            bottom: BorderSide(color: WebSheet.tint(context, 0.4)),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
}

/// Título de columna; con [onTap] ordena y muestra el sentido.
class WebSheetHeaderLabel extends StatelessWidget {
  final String label;
  final bool active;
  final bool ascending;
  final VoidCallback? onTap;

  const WebSheetHeaderLabel(
    this.label, {
    super.key,
    this.active = false,
    this.ascending = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) return const SizedBox.shrink();
    final color =
        active ? WebPalette.title(context) : WebPalette.primaryInk(context);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: webMono(
              context,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.76,
            ),
          ),
        ),
        if (active)
          Icon(
            ascending
                ? Icons.arrow_upward_rounded
                : Icons.arrow_downward_rounded,
            size: 11,
            color: color,
          ),
      ],
    );
    return Tooltip(
      message: label,
      waitDuration: const Duration(milliseconds: 600),
      child: onTap == null ? row : InkWell(onTap: onTap, child: row),
    );
  }
}

/// Celda con la línea que la separa de la siguiente.
class WebSheetCell extends StatelessWidget {
  static const textPadding = EdgeInsets.symmetric(horizontal: 6);

  final EdgeInsets padding;
  final Alignment alignment;
  final Widget? child;

  const WebSheetCell({
    super.key,
    this.padding = EdgeInsets.zero,
    this.alignment = Alignment.center,
    this.child,
  });

  /// Celda de texto o números.
  const WebSheetCell.text({super.key, bool alignEnd = false, this.child})
      : padding = textPadding,
        alignment = alignEnd ? Alignment.centerRight : Alignment.centerLeft;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        alignment: alignment,
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(color: WebSheet.columnLine(context)),
          ),
        ),
        child: child,
      );
}

/// Casilla de 14px; se marca tocando cualquier parte de la celda.
class WebSheetCheckbox extends StatelessWidget {
  static const double width = 32;

  /// null = marcado en parte.
  final bool? value;
  final VoidCallback onChanged;

  const WebSheetCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onChanged,
        child: SizedBox.expand(
          child: Transform.scale(
            scale: 0.78,
            child: Checkbox(
              tristate: value == null,
              value: value,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
              onChanged: (_) => onChanged(),
            ),
          ),
        ),
      );
}

/// Marca o desmarca todas las filas que se ven.
class WebSheetSelectAll extends StatelessWidget {
  final int selected;
  final int total;
  final ValueChanged<bool> onChanged;

  const WebSheetSelectAll({
    super.key,
    required this.selected,
    required this.total,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Tooltip(
        message: context.tr('web_inv_select_all'),
        child: WebSheetCheckbox(
          value: selected == 0
              ? false
              : selected == total
                  ? true
                  : null,
          onChanged: () => onChanged(selected < total),
        ),
      );
}

/// Situación de una fila: texto de color, sin recuadro.
class WebSheetStatus extends StatelessWidget {
  final String text;
  final Color color;

  const WebSheetStatus(this.text, {super.key, required this.color});

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: webMono(
          context,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 0.4,
        ),
      );
}

/// Renglones en el espacio que las filas dejan vacío.
class WebSheetRules extends StatelessWidget {
  final Widget child;

  const WebSheetRules({super.key, required this.child});

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _RulesPainter(
          WebPalette.border(context).withValues(alpha: 0.4),
        ),
        child: child,
      );
}

class _RulesPainter extends CustomPainter {
  final Color color;

  const _RulesPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var y = WebSheet.rowHeight;
        y <= size.height;
        y += WebSheet.rowHeight) {
      canvas.drawRect(Rect.fromLTWH(0, y - 1, size.width, 1), paint);
    }
  }

  @override
  bool shouldRepaint(_RulesPainter oldDelegate) => oldDelegate.color != color;
}
