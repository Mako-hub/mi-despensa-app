import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';

/// La marca sobre el verde del ícono, en claro y en oscuro.
class BrandPanel extends StatelessWidget {
  /// El dibujo del ícono, sin fondo.
  static const drawing = AssetImage('assets/icons/app_icon_foreground.png');

  static const _greenLight = Color(0xFF26583F);
  static const _greenDark = Color(0xFF12291F);
  static const _cream = Color(0xFFF6EFE2);

  /// Una franja baja, para ventanas angostas y celulares.
  final bool compact;

  const BrandPanel({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final soft = _cream.withValues(alpha: 0.78);
    final name = Text(
      'Mi Despensa',
      style: theme.textTheme.titleLarge?.copyWith(
        fontSize: compact ? 20 : 30,
        letterSpacing: compact ? -0.4 : -0.9,
        color: _cream,
      ),
    );
    final subtitle = Text(
      context.tr('app_subtitle'),
      style: theme.textTheme.bodyMedium?.copyWith(
        fontSize: compact ? 12 : 13,
        height: 1.45,
        color: soft,
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: compact
            ? const LinearGradient(colors: [_greenLight, _greenDark])
            : const RadialGradient(
                center: Alignment(0, -0.35),
                radius: 1.1,
                colors: [_greenLight, _greenDark],
              ),
      ),
      child: compact
          ? Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 20, 10),
              child: Row(
                children: [
                  const _Cloche(size: 64),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [name, const SizedBox(height: 2), subtitle],
                    ),
                  ),
                ],
              ),
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(30, 26, 26, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(child: Center(child: _Cloche(size: 200))),
                  const SizedBox(height: 14),
                  name,
                  const SizedBox(height: 6),
                  // Angosto, para que no quede una palabra sola abajo.
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 245),
                    child: subtitle,
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Icon(Icons.verified_user_outlined, size: 14, color: soft),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          context.tr('secure_footer'),
                          style: TextStyle(fontSize: 11.5, color: soft),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}

/// El dibujo del ícono, recortado sin el margen que pide Android.
class _Cloche extends StatelessWidget {
  final double size;

  const _Cloche({required this.size});

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: ClipRect(
          child: Transform.scale(
            scale: 1.55,
            child: const Image(image: BrandPanel.drawing),
          ),
        ),
      );
}
