import 'package:flutter/material.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';

/// Casilleros, barra de filtros y acciones, y la planilla en el resto del alto.
class WebTablePage extends StatelessWidget {
  final List<WebSheetTile> tiles;
  final List<Widget> toolbar;
  final Widget child;

  const WebTablePage({
    super.key,
    this.tiles = const [],
    this.toolbar = const [],
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (tiles.isNotEmpty) WebSheetTiles(tiles: tiles),
          if (toolbar.isNotEmpty)
            WebSheetToolbar(
              child: Wrap(
                spacing: 6,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: toolbar,
              ),
            ),
          Expanded(child: SizedBox(width: double.infinity, child: child)),
        ],
      );
}

/// Pestañas de una pantalla, en su propia línea bajo el título. Si no entran
/// se deslizan de costado.
class WebTabBar<T> extends StatelessWidget {
  final Map<T, String> tabs;
  final T selected;
  final ValueChanged<T> onChanged;

  const WebTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 7),
        child: WebSegmentedControl<T>(
          dense: true,
          segments: [
            for (final tab in tabs.entries)
              WebSegment(value: tab.key, label: tab.value),
          ],
          selected: selected,
          onChanged: onChanged,
        ),
      );
}

/// Estado vacío arriba de todo, en lugar de la tabla.
class WebTableEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;

  const WebTableEmpty({
    super.key,
    required this.icon,
    required this.title,
    this.message,
  });

  @override
  Widget build(BuildContext context) => Container(
        alignment: Alignment.topCenter,
        padding: const EdgeInsets.all(16),
        child: WebEmptyPanel(icon: icon, title: title, message: message),
      );
}

/// Mientras llegan los datos de la planilla.
class WebTableLoading extends StatelessWidget {
  const WebTableLoading({super.key});

  @override
  Widget build(BuildContext context) => Container(
        alignment: Alignment.topCenter,
        padding: const EdgeInsets.all(16),
        child: const WebSkeleton(height: 140),
      );
}

/// Dato corto con su nombre, ej. "Faltantes −$120".
class WebStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const WebStat({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(
          text: '$label ',
          style:
              webSans(context, fontSize: 12, color: WebPalette.muted(context)),
          children: [
            TextSpan(
              text: value,
              style: webMono(
                context,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color ?? WebPalette.title(context),
              ),
            ),
          ],
        ),
      );
}

enum WebTone { danger, warning, success, neutral }

/// Situación en rojo, ámbar o verde.
class WebToneText extends StatelessWidget {
  final String text;
  final WebTone tone;

  const WebToneText(this.text, {super.key, required this.tone});

  @override
  Widget build(BuildContext context) => WebSheetStatus(
        text,
        color: switch (tone) {
          WebTone.danger => WebPalette.danger(context),
          WebTone.warning => WebPalette.warning(context),
          WebTone.success => WebPalette.success(context),
          WebTone.neutral => WebPalette.muted(context),
        },
      );
}

/// Botón de una fila: se achica si el texto no entra en la columna.
class WebRowButton extends StatelessWidget {
  static const double height = 20;

  final String label;
  final VoidCallback? onPressed;

  const WebRowButton({super.key, required this.label, this.onPressed});

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, height),
            fixedSize: const Size.fromHeight(height),
            padding: const EdgeInsets.symmetric(horizontal: 7),
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle:
                webSans(context, fontSize: 11, fontWeight: FontWeight.w600),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(WebSheet.controlRadius),
            ),
          ),
          onPressed: onPressed,
          child: Text(label),
        ),
      );
}

/// Botón de icono de una fila.
class WebRowIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const WebRowIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => IconButton(
        icon: Icon(icon, size: 14),
        tooltip: tooltip,
        style: IconButton.styleFrom(
          fixedSize: const Size(24, WebRowButton.height),
          minimumSize: const Size(24, WebRowButton.height),
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: onPressed,
      );
}
