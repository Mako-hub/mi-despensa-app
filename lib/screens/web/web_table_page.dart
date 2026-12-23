import 'package:flutter/material.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';

/// Barra de filtros y acciones sobre una tabla que ocupa el resto del alto.
class WebTablePage extends StatelessWidget {
  final List<Widget> toolbar;
  final Widget child;

  const WebTablePage({super.key, this.toolbar = const [], required this.child});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (toolbar.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: toolbar,
              ),
            ),
          Expanded(
            child: Padding(
              padding: WebColors.pagePadding,
              child: SizedBox(width: double.infinity, child: child),
            ),
          ),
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
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: WebSegmentedControl<T>(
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
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: WebEmptyPanel(icon: icon, title: title, message: message),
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
              style: webTabular(webSans(
                context,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: color ?? WebPalette.title(context),
              )),
            ),
          ],
        ),
      );
}

/// Badge rojo, ámbar o verde.
enum WebTone { danger, warning, success, neutral }

class WebToneBadge extends StatelessWidget {
  final String text;
  final WebTone tone;

  const WebToneBadge(this.text, {super.key, required this.tone});

  @override
  Widget build(BuildContext context) {
    final (fill, color) = switch (tone) {
      WebTone.danger => (
          WebPalette.dangerSoft(context),
          WebPalette.danger(context)
        ),
      WebTone.warning => (
          WebPalette.warningSoft(context),
          WebPalette.warning(context)
        ),
      WebTone.success => (
          WebPalette.successSoft(context),
          WebPalette.success(context)
        ),
      WebTone.neutral => (
          WebPalette.surface3(context),
          WebPalette.ink2(context)
        ),
    };
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: WebBadge(text: text, dot: false, fill: fill, textColor: color),
    );
  }
}

/// Botón de una fila: se achica si el texto no entra en la columna.
class WebRowButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const WebRowButton({super.key, required this.label, this.onPressed});

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: WebButton(label: label, onPressed: onPressed),
      );
}
