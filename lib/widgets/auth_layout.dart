import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/widgets/brand_panel.dart';
import 'package:mi_despensa_app/widgets/cloche_reveal.dart';
import 'package:mi_despensa_app/widgets/language_menu.dart';

/// Botones a todo el ancho de las pantallas de acceso.
const authButtonStyle = ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size.fromHeight(42)),
  visualDensity: VisualDensity.standard,
);

/// Tarjeta de las pantallas de acceso: la marca a un lado, el contenido al
/// otro y el idioma arriba. En la web va siempre en oscuro, tenga el tema que
/// tenga la consola.
class AuthLayout extends StatelessWidget {
  /// Desde este ancho la marca va al costado del contenido.
  static const _wideMinWidth = 780.0;

  static final _darkTheme = WebThemeData.dark();

  final String title;
  final String subtitle;

  /// Aviso de error arriba del contenido.
  final String? error;
  final List<Widget> children;

  /// Si la tarjeta entra tapada por una campana que se levanta.
  final bool entrance;
  final bool dark;

  const AuthLayout({
    super.key,
    required this.title,
    required this.subtitle,
    this.error,
    required this.children,
    this.entrance = false,
    this.dark = kIsWeb,
  });

  @override
  Widget build(BuildContext context) {
    if (!dark) return _buildPage();
    final background = ColorTween(
      begin: entrance ? Theme.of(context).scaffoldBackgroundColor : null,
      end: _darkTheme.scaffoldBackgroundColor,
    );
    return Theme(
      data: _darkTheme,
      // Con la consola en claro, el fondo no se corta de golpe.
      child: TweenAnimationBuilder<Color?>(
        tween: background,
        duration: const Duration(milliseconds: 250),
        child: _buildPage(),
        builder: (context, color, page) => ColoredBox(
          color: color ?? _darkTheme.scaffoldBackgroundColor,
          child: page,
        ),
      ),
    );
  }

  Widget _buildPage() => Scaffold(
        backgroundColor: dark ? Colors.transparent : null,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= _wideMinWidth;
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  // El idioma se desliza con la tarjeta: nunca la tapa.
                  child: Stack(
                    fit: StackFit.passthrough,
                    children: [
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 60,
                          ),
                          child: ConstrainedBox(
                            constraints:
                                BoxConstraints(maxWidth: wide ? 860 : 430),
                            child: ClocheReveal(
                              enabled: entrance && wide,
                              viewHeight: constraints.maxHeight,
                              child: _buildCard(context, wide: wide),
                            ),
                          ),
                        ),
                      ),
                      const Positioned(
                        top: 12,
                        right: 14,
                        child: LanguageMenu(),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );

  Widget _buildCard(BuildContext context, {required bool wide}) {
    final content = Padding(
      padding: wide
          ? const EdgeInsets.fromLTRB(40, 34, 40, 34)
          : const EdgeInsets.fromLTRB(22, 22, 22, 24),
      child: _buildContent(context),
    );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: wide
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(width: 370, child: BrandPanel()),
                  Expanded(child: content),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [const BrandPanel(compact: true), content],
            ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: theme.textTheme.titleLarge
              ?.copyWith(fontSize: 22, letterSpacing: -0.5),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontSize: 13,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
          ),
        ),
        const SizedBox(height: 22),
        if (error case final error?) ...[
          _ErrorBox(error),
          const SizedBox(height: 16),
        ],
        ...children,
      ],
    );
  }
}

/// Contraseña con el botón para verla.
class PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String? Function(String? value) validator;
  final Iterable<String> autofillHints;

  /// Al apretar Enter; sin esto, pasa al campo siguiente.
  final VoidCallback? onSubmitted;

  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.icon = Icons.lock_outline,
    required this.validator,
    this.autofillHints = const [AutofillHints.password],
    this.onSubmitted,
  });

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        decoration: InputDecoration(
          labelText: widget.label,
          prefixIcon: Icon(widget.icon, size: 20),
          suffixIcon: IconButton(
            icon: Icon(
              _obscure
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 20,
            ),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
        ),
        obscureText: _obscure,
        autofillHints: widget.autofillHints,
        textInputAction: widget.onSubmitted == null
            ? TextInputAction.next
            : TextInputAction.done,
        onFieldSubmitted: switch (widget.onSubmitted) {
          final submit? => (_) => submit(),
          null => null,
        },
        validator: widget.validator,
      );
}

/// Botón principal; mientras [busy], muestra que está trabajando.
class AuthPrimaryButton extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback onPressed;

  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => ElevatedButton(
        style: authButtonStyle,
        onPressed: busy ? null : onPressed,
        child: busy
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label),
      );
}

/// La línea con "o" entre el botón principal y el otro camino.
class AuthSeparator extends StatelessWidget {
  const AuthSeparator({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    final line = Expanded(
      child: Divider(color: color.withValues(alpha: 0.12)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          line,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              context.tr('or_separator'),
              style: TextStyle(
                fontSize: 12,
                color: color.withValues(alpha: 0.65),
              ),
            ),
          ),
          line,
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String message;

  const _ErrorBox(this.message);

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(color: color, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
