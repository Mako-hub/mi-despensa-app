import 'package:flutter/material.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

/// Contexto de la consola web cuando una pantalla se muestra embebida en el
/// shell de escritorio. Las rutas empujadas con Navigator no heredan este
/// scope, por lo que conservan su AppBar y su comportamiento móvil.
class WebShellScope extends InheritedWidget {
  final ValueChanged<int>? onNavigate;

  const WebShellScope({
    super.key,
    required this.onNavigate,
    required super.child,
  });

  static WebShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WebShellScope>();

  /// True solo cuando la pantalla está dentro del shell ancho de escritorio.
  static bool isEmbedded(BuildContext context) => maybeOf(context) != null;

  @override
  bool updateShouldNotify(WebShellScope oldWidget) =>
      oldWidget.onNavigate != onNavigate;
}

Color webBorder(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? AppColors.darkBorder : AppColors.lightBorder;
}

Color webMuted(BuildContext context, [double alpha = 0.58]) =>
    Theme.of(context).colorScheme.onSurface.withValues(alpha: alpha);

Color webSunken(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? AppColors.darkSurfaceAlt : AppColors.lightBg;
}

TextStyle webTabular([TextStyle? style]) => (style ?? const TextStyle())
    .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

List<BoxShadow> webRestShadow(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  if (isDark) {
    return const [
      BoxShadow(
        color: Color(0x33000000),
        blurRadius: 2,
        offset: Offset(0, 1),
      ),
    ];
  }
  return const [
    BoxShadow(
      color: Color(0x0A101828),
      blurRadius: 2,
      offset: Offset(0, 1),
    ),
    BoxShadow(
      color: Color(0x06101828),
      blurRadius: 10,
      offset: Offset(0, 3),
    ),
  ];
}

List<BoxShadow> webHoverShadow(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  if (isDark) {
    return const [
      BoxShadow(
        color: Color(0x66000000),
        blurRadius: 24,
        offset: Offset(0, 10),
      ),
    ];
  }
  return const [
    BoxShadow(
      color: Color(0x14101828),
      blurRadius: 24,
      offset: Offset(0, 10),
    ),
    BoxShadow(
      color: Color(0x0A101828),
      blurRadius: 4,
      offset: Offset(0, 1),
    ),
  ];
}

/// Cabecera de página para la consola web: título, subtítulo y acciones.
class WebPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final String? eyebrow;

  const WebPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.eyebrow,
  });

  @override
  Widget build(BuildContext context) {
    final muted = webMuted(context);
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (eyebrow != null) ...[
          Text(
            eyebrow!.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: muted,
            ),
          ),
          const SizedBox(height: 4),
        ],
        Text(
          title,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            height: 1.15,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 5),
          Text(
            subtitle!,
            style: TextStyle(fontSize: 13, color: muted, height: 1.35),
          ),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleBlock,
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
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
                const SizedBox(width: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Tarjeta con hover: borde, sombra y elevación sutil.
class WebHoverCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? accent;
  final bool lift;
  final double? width;
  final double? height;
  final Color? color;

  const WebHoverCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.radius = 18,
    this.accent,
    this.lift = true,
    this.width,
    this.height,
    this.color,
  });

  @override
  State<WebHoverCard> createState() => _WebHoverCardState();
}

class _WebHoverCardState extends State<WebHoverCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = widget.accent ?? theme.colorScheme.primary;
    final interactive = widget.onTap != null;
    final highlighted = _hover && interactive;
    final surface =
        widget.color ?? theme.cardTheme.color ?? theme.colorScheme.surface;

    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOut,
        width: widget.width,
        height: widget.height,
        transform: interactive && widget.lift
            ? Matrix4.translationValues(0, _hover ? -2 : 0, 0)
            : null,
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(widget.radius),
          border: Border.all(
            color: highlighted
                ? accent.withValues(alpha: isDark ? 0.55 : 0.35)
                : webBorder(context),
          ),
          boxShadow:
              highlighted ? webHoverShadow(context) : webRestShadow(context),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(widget.radius),
            hoverColor: interactive
                ? accent.withValues(alpha: isDark ? 0.04 : 0.02)
                : Colors.transparent,
            splashColor: accent.withValues(alpha: 0.08),
            highlightColor: Colors.transparent,
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// Botón de icono con estado hover, activo y tooltip; área táctil de 40px.
class WebIconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;
  final Color? color;
  final double size;
  final double iconSize;
  final String? badge;

  const WebIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.color,
    this.size = 40,
    this.iconSize = 20,
    this.badge,
  });

  @override
  State<WebIconButton> createState() => _WebIconButtonState();
}

class _WebIconButtonState extends State<WebIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final enabled = widget.onPressed != null;
    final tint = widget.color ?? theme.colorScheme.primary;
    final iconColor = !enabled
        ? webMuted(context, 0.35)
        : widget.active
            ? tint
            : theme.colorScheme.onSurface
                .withValues(alpha: _hover ? 0.95 : 0.68);
    final background = !enabled
        ? Colors.transparent
        : widget.active
            ? tint.withValues(alpha: isDark ? 0.2 : 0.12)
            : _hover
                ? theme.colorScheme.onSurface
                    .withValues(alpha: isDark ? 0.1 : 0.06)
                : Colors.transparent;

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: widget.active
                    ? tint.withValues(alpha: isDark ? 0.4 : 0.22)
                    : Colors.transparent,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Icon(widget.icon, size: widget.iconSize, color: iconColor),
                if (widget.badge != null)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        widget.badge!,
                        style: webTabular(
                          TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: isDark ? Colors.black87 : Colors.white,
                            height: 1.1,
                          ),
                        ),
                      ),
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

class WebSegment<T> {
  final T value;
  final String label;
  final String? tooltip;

  const WebSegment({required this.value, required this.label, this.tooltip});
}

/// Control segmentado tipo píldora con transición de estado.
class WebSegmentedControl<T> extends StatelessWidget {
  final List<WebSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  const WebSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = webMuted(context);

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkBg : AppColors.lightBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: webBorder(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final segment in segments)
            _SegmentButton<T>(
              segment: segment,
              active: segment.value == selected,
              onTap: () {
                if (segment.value != selected) onChanged(segment.value);
              },
              theme: theme,
              isDark: isDark,
              muted: muted,
            ),
        ],
      ),
    );
  }
}

class _SegmentButton<T> extends StatefulWidget {
  final WebSegment<T> segment;
  final bool active;
  final VoidCallback onTap;
  final ThemeData theme;
  final bool isDark;
  final Color muted;

  const _SegmentButton({
    required this.segment,
    required this.active,
    required this.onTap,
    required this.theme,
    required this.isDark,
    required this.muted,
  });

  @override
  State<_SegmentButton<T>> createState() => _SegmentButtonState<T>();
}

class _SegmentButtonState<T> extends State<_SegmentButton<T>> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final surface =
        widget.theme.cardTheme.color ?? widget.theme.colorScheme.surface;
    final child = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? surface
                : _hover
                    ? widget.theme.colorScheme.onSurface
                        .withValues(alpha: widget.isDark ? 0.07 : 0.045)
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: active ? webBorder(context) : Colors.transparent,
            ),
            boxShadow: active ? webRestShadow(context) : null,
          ),
          child: Text(
            widget.segment.label,
            style: webTabular(
              TextStyle(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                color: active ? widget.theme.colorScheme.primary : widget.muted,
              ),
            ),
          ),
        ),
      ),
    );
    final tooltip = widget.segment.tooltip;
    return tooltip == null ? child : Tooltip(message: tooltip, child: child);
  }
}

/// Placeholder con pulso suave para estados de carga.
class WebSkeleton extends StatefulWidget {
  final double? width;
  final double? height;
  final double radius;

  const WebSkeleton({
    super.key,
    this.width,
    this.height = 16,
    this.radius = 10,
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? AppColors.darkSurfaceAlt : const Color(0xFFE8ECE7);
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.9).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Estado vacío compacto para paneles de la consola web.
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
    this.minHeight = 150,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = webMuted(context);
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      decoration: BoxDecoration(
        color: webSunken(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: webBorder(context)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          TintedIcon(icon: icon, size: 44, iconSize: 21),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.78),
              letterSpacing: -0.1,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: muted, height: 1.4),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 14),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Punto de estado con halo que late suavemente.
class WebPulseDot extends StatefulWidget {
  final Color color;
  final double size;

  const WebPulseDot({
    super.key,
    this.color = AppColors.mint,
    this.size = 7,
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
      width: widget.size * 2.4,
      height: widget.size * 2.4,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final ringOpacity = (1 - t) * 0.5;
          final ringScale = 0.55 + t * 0.9;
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
                      border: Border.all(color: widget.color, width: 1.4),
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
                  boxShadow: [
                    BoxShadow(
                      color: widget.color.withValues(alpha: 0.45),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
