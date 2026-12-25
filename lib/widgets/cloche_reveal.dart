import 'package:flutter/material.dart';
import 'package:mi_despensa_app/utils/reduced_motion.dart';

/// Una campana de servir tapa a [child] y se levanta, una sola vez.
class ClocheReveal extends StatefulWidget {
  /// Con false, [child] aparece directamente. Solo cuenta al abrir.
  final bool enabled;

  /// Alto visible: la campana sube hasta salir de él.
  final double viewHeight;
  final Widget child;

  const ClocheReveal({
    super.key,
    this.enabled = true,
    required this.viewHeight,
    required this.child,
  });

  @override
  State<ClocheReveal> createState() => _ClocheRevealState();
}

class _ClocheRevealState extends State<ClocheReveal>
    with SingleTickerProviderStateMixin {
  static const _easeOut = Cubic(0.16, 1, 0.3, 1);
  static const _easeLift = Cubic(0.6, 0, 0.3, 1);

  /// Cuánto sobresale la campana de lo que tapa.
  static const _overTop = 146.0;
  static const _overSides = 84.0;
  static const _overBottom = 14.0;

  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.enabled || prefersReducedMotion(context)) {
      _controller.value = 1;
      return;
    }
    // Recién con la pantalla dibujada, para no perder el comienzo.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Avance entre [from] y [to] del recorrido completo.
  double _step(double from, double to, [Curve curve = _easeOut]) =>
      Interval(from, to, curve: curve).transform(_controller.value);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) => Stack(
          clipBehavior: Clip.none,
          children: [
            Opacity(
              opacity: _step(0.2, 0.3, Curves.linear),
              child: Transform.scale(
                scale: 0.97 + 0.03 * _step(0.4, 1),
                child: child,
              ),
            ),
            if (!_controller.isCompleted) _buildCloche(),
          ],
        ),
      );

  Widget _buildCloche() {
    final landing = 26 * (1 - _step(0, 0.26));
    final lift = _step(0.34, 1, _easeLift);
    // De la mitad de la pantalla hasta pasar el borde de arriba.
    final distance = widget.viewHeight / 2 + 480;
    return Positioned(
      top: -_overTop,
      left: -_overSides,
      right: -_overSides,
      bottom: -_overBottom,
      child: IgnorePointer(
        child: Opacity(
          opacity: _step(0, 0.14, Curves.easeOut),
          child: Transform.translate(
            offset: Offset(26 * lift, -landing - distance * lift),
            child: Transform.rotate(
              angle: 0.07 * lift,
              alignment: Alignment.bottomRight,
              child: const CustomPaint(
                key: ValueKey('cloche'),
                painter: _ClochePainter(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClochePainter extends CustomPainter {
  static const _greenLight = Color(0xFF2C6B4F);
  static const _greenDark = Color(0xFF1B3B2C);
  static const _cream = Color(0xFFF6F2E7);
  static const _amber = Color(0xFFE9A83C);

  /// Lugar para la perilla, arriba, y para la base, abajo.
  static const _knobSpace = 46.0;
  static const _baseSpace = 16.0;
  static const _curveHeight = 260.0;

  const _ClochePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.width / 2;
    final base = size.height - _baseSpace;
    const shoulder = _knobSpace + _curveHeight;

    final dome = Path()
      ..moveTo(0, base)
      ..lineTo(0, shoulder)
      ..arcToPoint(
        Offset(size.width, shoulder),
        radius: Radius.elliptical(middle, _curveHeight),
      )
      ..lineTo(size.width, base)
      ..close();
    canvas.drawPath(
      dome,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.5),
          radius: 1,
          colors: [_greenLight, _greenDark],
        ).createShader(Rect.fromLTRB(0, _knobSpace, size.width, base)),
    );

    final shine = Path()
      ..moveTo(70, base - 60)
      ..lineTo(70, shoulder + 2)
      ..arcToPoint(
        Offset(size.width * 0.36, _knobSpace + 66),
        radius: Radius.elliptical(middle - 70, 206),
      );
    canvas.drawPath(
      shine,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..color = _cream.withValues(alpha: 0.25),
    );

    final cream = Paint()..color = _cream;
    canvas.drawRRect(
      RRect.fromLTRBR(
        -22,
        base - 6,
        size.width + 22,
        base + 14,
        const Radius.circular(10),
      ),
      cream,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(middle, _knobSpace - 2),
          width: 34,
          height: 18,
        ),
        const Radius.circular(6),
      ),
      cream,
    );
    canvas.drawCircle(
      Offset(middle, _knobSpace - 24),
      21,
      Paint()..color = _amber,
    );
  }

  @override
  bool shouldRepaint(_ClochePainter oldDelegate) => false;
}
