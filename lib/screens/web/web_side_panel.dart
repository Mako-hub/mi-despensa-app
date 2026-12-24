import 'package:flutter/material.dart';

/// Una planilla con un panel a la derecha. Si no entran juntos, el panel la
/// tapa.
class WebSidePanelLayout extends StatelessWidget {
  static const double panelWidth = 340;
  static const double _gap = 8;

  final Widget child;

  /// null = cerrado.
  final Widget? panel;

  /// Desde este ancho el panel convive con la planilla.
  final double sideBySideMinWidth;

  const WebSidePanelLayout({
    super.key,
    required this.child,
    required this.panel,
    required this.sideBySideMinWidth,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final panel = this.panel;
          final beside = constraints.maxWidth >= sideBySideMinWidth;
          // Siempre un Stack: abrir el panel no reinicia el scroll.
          return Stack(
            children: [
              Positioned.fill(
                right: panel != null && beside ? panelWidth + _gap * 2 : 0,
                child: child,
              ),
              if (panel != null)
                Positioned(
                  top: _gap,
                  right: _gap,
                  bottom: _gap,
                  width: panelWidth,
                  child: panel,
                ),
            ],
          );
        },
      );
}
