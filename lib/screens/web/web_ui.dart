import 'package:flutter/material.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';

/// Contexto de la consola web cuando una pantalla se muestra embebida en el
/// shell de escritorio. Las rutas empujadas con Navigator no heredan este
/// scope, por lo que conservan su AppBar y botón volver, pero igualmente
/// heredan [WebThemeData] cuando `kIsWeb`.
class WebShellScope extends InheritedWidget {
  final ValueChanged<int>? onNavigate;

  /// Abre Inventario con un filtro puesto.
  final ValueChanged<InventoryQuery>? onOpenInventory;

  const WebShellScope({
    super.key,
    required this.onNavigate,
    this.onOpenInventory,
    required super.child,
  });

  static WebShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WebShellScope>();

  static bool isEmbedded(BuildContext context) => maybeOf(context) != null;

  @override
  bool updateShouldNotify(WebShellScope oldWidget) =>
      oldWidget.onNavigate != onNavigate ||
      oldWidget.onOpenInventory != onOpenInventory;
}

/// Acceso rápido a los tokens semánticos según el tema activo (claro/oscuro).
class WebPalette {
  const WebPalette._();

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color bg(BuildContext context) => WebColors.bg(dark: isDark(context));
  static Color surface(BuildContext context) =>
      WebColors.surface(dark: isDark(context));
  static Color surface2(BuildContext context) =>
      WebColors.surface2(dark: isDark(context));
  static Color surface3(BuildContext context) =>
      WebColors.surface3(dark: isDark(context));
  static Color title(BuildContext context) =>
      WebColors.title(dark: isDark(context));
  static Color ink(BuildContext context) =>
      WebColors.ink(dark: isDark(context));
  static Color ink2(BuildContext context) =>
      WebColors.ink2(dark: isDark(context));
  static Color muted(BuildContext context) =>
      WebColors.muted(dark: isDark(context));
  static Color border(BuildContext context) =>
      WebColors.border(dark: isDark(context));
  static Color borderStrong(BuildContext context) =>
      WebColors.borderStrong(dark: isDark(context));

  static Color primary(BuildContext context) =>
      WebColors.primary(dark: isDark(context));
  static Color primaryStrong(BuildContext context) =>
      WebColors.primaryStrong(dark: isDark(context));
  static Color primarySoft(BuildContext context) =>
      WebColors.primarySoft(dark: isDark(context));
  static Color onPrimary(BuildContext context) =>
      WebColors.onPrimary(dark: isDark(context));
  static Color primaryInk(BuildContext context) =>
      WebColors.primaryInk(dark: isDark(context));

  static Color success(BuildContext context) =>
      WebColors.success(dark: isDark(context));
  static Color successSoft(BuildContext context) =>
      WebColors.successSoft(dark: isDark(context));
  static Color warning(BuildContext context) =>
      WebColors.warning(dark: isDark(context));
  static Color warningSoft(BuildContext context) =>
      WebColors.warningSoft(dark: isDark(context));
  static Color danger(BuildContext context) =>
      WebColors.danger(dark: isDark(context));
  static Color dangerSoft(BuildContext context) =>
      WebColors.dangerSoft(dark: isDark(context));
  static Color info(BuildContext context) =>
      WebColors.info(dark: isDark(context));
  static Color infoSoft(BuildContext context) =>
      WebColors.infoSoft(dark: isDark(context));

  static Color sidebarBg(BuildContext context) =>
      WebColors.sidebarBg(dark: isDark(context));
  static Color sidebarBorder(BuildContext context) =>
      WebColors.sidebarBorder(dark: isDark(context));
  static Color sidebarInk(BuildContext context) =>
      WebColors.sidebarInk(dark: isDark(context));
  static Color sidebarMuted(BuildContext context) =>
      WebColors.sidebarMuted(dark: isDark(context));
  static Color sidebarAccent(BuildContext context) =>
      WebColors.sidebarAccent(dark: isDark(context));

  static Color topbarBg(BuildContext context) =>
      WebColors.topbarBg(dark: isDark(context));
}

Color webBorder(BuildContext context) => WebPalette.border(context);
Color webSunken(BuildContext context) => WebPalette.surface2(context);
Color webMuted(BuildContext context, [double alpha = 0.72]) =>
    WebPalette.muted(context).withValues(alpha: alpha.clamp(0.0, 1.0));

TextStyle webTabular([TextStyle? style]) => (style ?? const TextStyle())
    .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

List<BoxShadow> webRestShadow(BuildContext context) {
  if (WebPalette.isDark(context)) {
    return const [
      BoxShadow(
        color: Color(0x40000000),
        blurRadius: 2,
        offset: Offset(0, 1),
      ),
    ];
  }
  return const [
    BoxShadow(
      color: Color(0x0D1B1A14),
      blurRadius: 3,
      offset: Offset(0, 1),
    ),
  ];
}

/// Cabecera unificada para TODAS las pantallas de la consola web.
///
/// Usa siempre [WebPalette.title] (`#FFFFFF` en modo oscuro — idéntico a
/// "Mi Despensa" en el sidebar — y `#181713` en modo claro).
class WebPageHeader extends StatelessWidget {
  static const double _minTitleWidth = 220;
  static const double _titleActionsGap = 12;

  final String title;
  final Color? titleColor;
  final String? subtitle;
  final List<Widget> actions;
  final String? eyebrow;

  const WebPageHeader({
    super.key,
    required this.title,
    this.titleColor,
    this.subtitle,
    this.actions = const [],
    this.eyebrow,
  });

  @override
  Widget build(BuildContext context) {
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (eyebrow != null) ...[
          Text(
            eyebrow!.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: webSans(
              context,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: WebPalette.primary(context),
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(height: 2),
        ],
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: webSans(
            context,
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: titleColor ?? WebPalette.title(context),
            letterSpacing: -0.45,
            height: 1.15,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: webSans(
              context,
              fontSize: 12,
              color: WebPalette.muted(context),
              height: 1.3,
            ),
          ),
        ],
      ],
    );

    return Padding(
      padding: WebColors.headerPadding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 680) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleBlock,
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actions,
                  ),
                ],
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: titleBlock),
              if (actions.isNotEmpty) ...[
                const SizedBox(width: _titleActionsGap),
                // Con muchas acciones bajan de línea en vez de desbordar.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth -
                        _minTitleWidth -
                        _titleActionsGap,
                  ),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actions,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Tarjeta estática unificada.
class WebCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;

  const WebCard({
    super.key,
    required this.child,
    this.padding = WebColors.cardPadding,
    this.radius = WebColors.radius,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color ?? WebPalette.surface(context),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: WebPalette.border(context)),
        boxShadow: webRestShadow(context),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Tarjeta con estado hover unificada.
class WebHoverCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;
  final bool lift;
  final Color? color;

  const WebHoverCard({
    super.key,
    required this.child,
    this.padding = WebColors.cardPadding,
    this.onTap,
    this.radius = WebColors.radius,
    this.lift = false,
    this.color,
  });

  @override
  State<WebHoverCard> createState() => _WebHoverCardState();
}

class _WebHoverCardState extends State<WebHoverCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null;
    final highlighted = _hover && interactive;
    final surface = widget.color ?? WebPalette.surface(context);

    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(widget.radius),
          border: Border.all(
            color: highlighted
                ? WebPalette.primary(context).withValues(alpha: 0.5)
                : WebPalette.border(context),
          ),
          boxShadow: webRestShadow(context),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(widget.radius),
            hoverColor: interactive
                ? WebPalette.primary(context).withValues(alpha: 0.05)
                : Colors.transparent,
            splashColor: WebPalette.primary(context).withValues(alpha: 0.08),
            highlightColor: Colors.transparent,
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// Hace que un control de la consola se alcance con Tab y se active con Enter o
/// Espacio, con un borde que muestra dónde está el foco. El clic lo maneja
/// [child].
class WebFocusable extends StatefulWidget {
  /// null = desactivado: no recibe foco.
  final VoidCallback? onPressed;
  final double radius;
  final Color? color;
  final Widget child;

  const WebFocusable({
    super.key,
    required this.onPressed,
    this.radius = WebColors.radiusSm,
    this.color,
    required this.child,
  });

  @override
  State<WebFocusable> createState() => _WebFocusableState();
}

class _WebFocusableState extends State<WebFocusable> {
  bool _focused = false;

  void _activate() => widget.onPressed?.call();

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: widget.onPressed != null,
        child: FocusableActionDetector(
          enabled: widget.onPressed != null,
          onShowFocusHighlight: (on) => setState(() => _focused = on),
          actions: {
            ActivateIntent:
                CallbackAction<ActivateIntent>(onInvoke: (_) => _activate()),
            ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
                onInvoke: (_) => _activate()),
          },
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(
                width: 2,
                color: _focused
                    ? widget.color ?? WebPalette.primaryInk(context)
                    : Colors.transparent,
              ),
            ),
            child: widget.child,
          ),
        ),
      );
}

/// Botón secundario unificado (32px).
class WebButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool enabled;

  /// 26px de alto, para las barras de las planillas.
  final bool dense;

  /// Muestra solo el ícono, con [label] como ayuda al pasar el mouse.
  final bool iconOnly;

  const WebButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.enabled = true,
    this.dense = false,
    this.iconOnly = false,
  });

  @override
  State<WebButton> createState() => _WebButtonState();
}

class _WebButtonState extends State<WebButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled && widget.onPressed != null;
    final hover = _hover && enabled;
    final color = enabled
        ? (hover ? WebPalette.title(context) : WebPalette.ink(context))
        : WebPalette.muted(context).withValues(alpha: 0.55);

    final button = WebFocusable(
      onPressed: enabled ? widget.onPressed : null,
      radius: widget.dense ? 4 : WebColors.radiusSm,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hover = true) : null,
        onExit: enabled ? (_) => setState(() => _hover = false) : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? widget.onPressed : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: widget.dense ? 26 : WebColors.controlHeight,
            padding: EdgeInsets.symmetric(horizontal: widget.dense ? 8 : 11),
            decoration: BoxDecoration(
              color: enabled
                  ? (hover
                      ? WebPalette.surface3(context)
                      : WebPalette.surface2(context))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(
                widget.dense ? 4 : WebColors.radiusSm,
              ),
              border: Border.all(
                color: hover
                    ? WebPalette.borderStrong(context)
                    : WebPalette.border(context),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: widget.dense ? 13 : 15, color: color),
                  if (!widget.iconOnly) const SizedBox(width: 6),
                ],
                if (!widget.iconOnly)
                  Text(
                    widget.label,
                    style: webSans(
                      context,
                      fontSize: widget.dense ? 11.5 : 12.5,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return widget.iconOnly
        ? Tooltip(message: widget.label, child: button)
        : button;
  }
}

/// Botón primario unificado (32px) con contraste AA garantizado en ambos temas.
class WebPrimaryButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool enabled;

  /// 26px de alto, para las barras de las planillas.
  final bool dense;

  const WebPrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.enabled = true,
    this.dense = false,
  });

  @override
  State<WebPrimaryButton> createState() => _WebPrimaryButtonState();
}

class _WebPrimaryButtonState extends State<WebPrimaryButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled && widget.onPressed != null;
    final hover = _hover && enabled;
    final fg = enabled
        ? WebPalette.onPrimary(context)
        : WebPalette.muted(context).withValues(alpha: 0.6);

    return WebFocusable(
      onPressed: enabled ? widget.onPressed : null,
      radius: widget.dense ? 4 : WebColors.radiusSm,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hover = true) : null,
        onExit: enabled ? (_) => setState(() => _hover = false) : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? widget.onPressed : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: widget.dense ? 26 : WebColors.controlHeight,
            padding: EdgeInsets.symmetric(horizontal: widget.dense ? 8 : 12),
            decoration: BoxDecoration(
              color: enabled
                  ? (hover
                      ? WebPalette.primaryStrong(context)
                      : WebPalette.primary(context))
                  : WebPalette.surface3(context),
              borderRadius: BorderRadius.circular(
                widget.dense ? 4 : WebColors.radiusSm,
              ),
              border: Border.all(
                color:
                    enabled ? Colors.transparent : WebPalette.border(context),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: widget.dense ? 13 : 15, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(
                  widget.label,
                  style: webSans(
                    context,
                    fontSize: widget.dense ? 11.5 : 12.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón de icono unificado (34×34).
class WebIconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;
  final Color? color;
  final String? badge;

  const WebIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.color,
    this.badge,
  });

  @override
  State<WebIconButton> createState() => _WebIconButtonState();
}

class _WebIconButtonState extends State<WebIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final hover = _hover && enabled;
    final tint = widget.color ?? WebPalette.primary(context);
    final bg = widget.active
        ? tint.withValues(alpha: 0.14)
        : hover
            ? WebPalette.surface2(context)
            : Colors.transparent;
    final borderColor = widget.active
        ? tint.withValues(alpha: 0.4)
        : hover
            ? WebPalette.border(context)
            : Colors.transparent;
    final iconColor = widget.active
        ? tint
        : hover
            ? WebPalette.title(context)
            : enabled
                ? WebPalette.muted(context)
                : WebPalette.muted(context).withValues(alpha: 0.55);

    final inner = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(WebColors.radiusSm),
        border: Border.all(color: borderColor),
      ),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Icon(widget.icon, size: 18, color: iconColor),
          if (widget.badge != null)
            Positioned(
              top: 4,
              right: 4,
              child: Container(
                constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
                padding: const EdgeInsets.symmetric(horizontal: 3),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: WebPalette.danger(context),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: WebPalette.topbarBg(context),
                    width: 1.5,
                  ),
                ),
                child: Text(
                  widget.badge!,
                  style: webSans(
                    context,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (!enabled) return inner;

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: WebFocusable(
        onPressed: widget.onPressed,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: inner,
          ),
        ),
      ),
    );
  }
}

/// Badge unificado.
class WebBadge extends StatelessWidget {
  final String text;
  final Color fill;
  final Color textColor;
  final bool dot;

  const WebBadge({
    super.key,
    required this.text,
    required this.fill,
    required this.textColor,
    this.dot = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 21,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(WebColors.radiusXs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: textColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            text,
            style: webSans(
              context,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

class WebSegment<T> {
  final T value;
  final String label;
  final String? tooltip;

  const WebSegment({required this.value, required this.label, this.tooltip});
}

/// Control segmentado unificado (32px). El globo se desliza hasta el elegido.
class WebSegmentedControl<T> extends StatelessWidget {
  static const slideDuration = Duration(milliseconds: 350);
  static const _slideCurve = Curves.easeOutCubic;
  static const double _labelPadding = 11;

  final List<WebSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  /// 26px de alto, para las barras de las planillas.
  final bool dense;

  const WebSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.dense = false,
  });

  static TextStyle _style(BuildContext context, {required bool active}) =>
      webTabular(
        webSans(
          context,
          fontSize: 11.5,
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          color:
              active ? WebPalette.onPrimary(context) : WebPalette.ink2(context),
        ),
      );

  /// Ancho con la letra del elegido, para que nada se corra al cambiar.
  static double _widthOf(BuildContext context, String label) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: DefaultTextStyle.of(context)
            .style
            .merge(_style(context, active: true)),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width.ceilToDouble() + _labelPadding * 2;
    painter.dispose();
    return width;
  }

  // La letra se descarga al abrir: cuando llega hay que volver a medir.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: PaintingBinding.instance.systemFonts,
        builder: (context, _) => _buildControl(context),
      );

  Widget _buildControl(BuildContext context) {
    final widths = [
      for (final segment in segments) _widthOf(context, segment.label),
    ];
    final index = segments.indexWhere((segment) => segment.value == selected);
    final duration =
        MediaQuery.disableAnimationsOf(context) ? Duration.zero : slideDuration;
    return Container(
      height: dense ? 26 : WebColors.controlHeight,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: WebPalette.surface(context),
        borderRadius: BorderRadius.circular(WebColors.radiusSm),
        border: Border.all(color: WebPalette.border(context)),
      ),
      child: Stack(
        children: [
          if (index >= 0)
            AnimatedPositioned(
              key: const ValueKey('segment_thumb'),
              duration: duration,
              curve: _slideCurve,
              left: widths.take(index).fold<double>(0, (sum, w) => sum + w),
              width: widths[index],
              top: 0,
              bottom: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: WebPalette.primary(context),
                  borderRadius: BorderRadius.circular(WebColors.radiusXs),
                ),
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, segment) in segments.indexed)
                SizedBox(
                  width: widths[i],
                  child: _SegmentButton<T>(
                    segment: segment,
                    active: i == index,
                    style: _style(context, active: i == index),
                    duration: duration,
                    curve: _slideCurve,
                    onTap: () {
                      if (i != index) onChanged(segment.value);
                    },
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SegmentButton<T> extends StatefulWidget {
  final WebSegment<T> segment;
  final bool active;
  final TextStyle style;
  final Duration duration;
  final Curve curve;
  final VoidCallback onTap;

  const _SegmentButton({
    required this.segment,
    required this.active,
    required this.style,
    required this.duration,
    required this.curve,
    required this.onTap,
  });

  @override
  State<_SegmentButton<T>> createState() => _SegmentButtonState<T>();
}

class _SegmentButtonState<T> extends State<_SegmentButton<T>> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final tooltip = widget.segment.tooltip;
    final child = WebFocusable(
      onPressed: widget.onTap,
      radius: WebColors.radiusXs,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hover && !widget.active
                  ? WebPalette.surface2(context)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(WebColors.radiusXs),
            ),
            child: AnimatedDefaultTextStyle(
              duration: widget.duration,
              curve: widget.curve,
              style: DefaultTextStyle.of(context).style.merge(widget.style),
              maxLines: 1,
              softWrap: false,
              child: Text(widget.segment.label),
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? child : Tooltip(message: tooltip, child: child);
  }
}

/// Estado vacío unificado.
class WebEmptyPanel extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final double minHeight;

  const WebEmptyPanel({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.minHeight = 140,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: WebPalette.surface2(context),
        borderRadius: BorderRadius.circular(WebColors.radius),
        border: Border.all(color: WebPalette.border(context)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: WebPalette.muted(context)),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: webSans(
              context,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: WebPalette.title(context),
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: webSans(
                context,
                fontSize: 12,
                color: WebPalette.muted(context),
                height: 1.35,
              ),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 12),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Placeholder de carga unificado.
class WebSkeleton extends StatefulWidget {
  final double? width;
  final double? height;
  final double radius;

  const WebSkeleton({
    super.key,
    this.width,
    this.height = 14,
    this.radius = WebColors.radiusXs,
  });

  @override
  State<WebSkeleton> createState() => _WebSkeletonState();
}

class _WebSkeletonState extends State<WebSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.9).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: WebPalette.surface3(context),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Punto de estado con pulso suave.
class WebPulseDot extends StatefulWidget {
  final Color color;
  final double size;

  const WebPulseDot({
    super.key,
    this.color = WebColors.lightSuccess,
    this.size = 6,
  });

  @override
  State<WebPulseDot> createState() => _WebPulseDotState();
}

class _WebPulseDotState extends State<WebPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size * 2.2,
      height: widget.size * 2.2,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final ringOpacity = (1 - t) * 0.45;
          final ringScale = 0.6 + t * 0.85;
          return Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: ringOpacity.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: ringScale,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: widget.color, width: 1.2),
                    ),
                  ),
                ),
              ),
              Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Encabezado de sección compacto dentro de una pantalla web.
class WebSectionHeader extends StatelessWidget {
  final String title;
  final int? count;
  final Widget? trailing;

  const WebSectionHeader({
    super.key,
    required this.title,
    this.count,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(
            title.toUpperCase(),
            style: webSans(
              context,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: WebPalette.muted(context),
              letterSpacing: 0.7,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: WebPalette.primarySoft(context),
                borderRadius: BorderRadius.circular(WebColors.radiusXs),
              ),
              child: Text(
                '$count',
                style: webTabular(
                  webSans(
                    context,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.primaryInk(context),
                  ),
                ),
              ),
            ),
          ],
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
