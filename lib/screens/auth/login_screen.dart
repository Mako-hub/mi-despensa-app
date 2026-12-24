import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/screens/auth/register_screen.dart';
import 'package:mi_despensa_app/widgets/brand_panel.dart';
import 'package:mi_despensa_app/widgets/language_menu.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  /// Desde este ancho la marca va al costado del formulario.
  static const double _wideMinWidth = 780;

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final AuthService authService =
          Provider.of<AuthService>(context, listen: false);
      final AppConfigProvider appConfig =
          Provider.of<AppConfigProvider>(context, listen: false);
      final user = await authService.signInWithEmailAndPassword(
        _emailController.text.trim(),
        _passwordController.text.trim(),
      );
      await appConfig.syncAfterAuth(user);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppStrings.authErrorMessage(
            context.langCodeRead, e.code, e.message);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = context.trRead('auth_sign_in_failed', {'error': e});
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    void notify(String key, [Map<String, Object?> params = const {}]) =>
        messenger.showSnackBar(
          SnackBar(content: Text(AppStrings.translate(lang, key, params))),
        );
    if (email.isEmpty) {
      notify('email_first');
      return;
    }

    try {
      await context.read<AuthService>().sendPasswordResetEmail(email);
      notify('reset_email_sent', {'email': email});
    } on FirebaseAuthException catch (e) {
      // Que nadie pueda averiguar por acá qué correos tienen cuenta.
      if (e.code == 'user-not-found') {
        notify('reset_email_sent', {'email': email});
      } else {
        notify('reset_email_error', {'error': e});
      }
    } catch (e) {
      notify('reset_email_error', {'error': e});
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
                            child: _buildCard(context, wide: wide),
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
    final form = Padding(
      padding: wide
          ? const EdgeInsets.fromLTRB(40, 34, 40, 34)
          : const EdgeInsets.fromLTRB(22, 22, 22, 24),
      child: _buildForm(context),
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
                  Expanded(child: form),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [const BrandPanel(compact: true), form],
            ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.65);
    final line = Expanded(
      child: Divider(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.12),
      ),
    );
    const buttonStyle = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size.fromHeight(42)),
      visualDensity: VisualDensity.standard,
    );
    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr('login_title'),
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontSize: 22, letterSpacing: -0.5),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr('login_subtitle'),
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontSize: 13, color: muted),
            ),
            const SizedBox(height: 22),
            if (_error case final error?) ...[
              _ErrorBox(error),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _emailController,
              decoration: InputDecoration(
                labelText: context.tr('email'),
                prefixIcon: const Icon(Icons.alternate_email, size: 20),
              ),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: (v) => FormValidators.validateEmail(
                v,
                lang: context.langCodeRead,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordController,
              decoration: InputDecoration(
                labelText: context.tr('password'),
                prefixIcon: const Icon(Icons.lock_outline, size: 20),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              obscureText: _obscurePassword,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _isLoading ? null : _signIn(),
              validator: (v) => FormValidators.validatePassword(
                v,
                lang: context.langCodeRead,
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                onPressed: _isLoading ? null : _resetPassword,
                child: Text(context.tr('forgot_password')),
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              style: buttonStyle,
              onPressed: _isLoading ? null : _signIn,
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(context.tr('sign_in')),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  line,
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      context.tr('or_separator'),
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
                  line,
                ],
              ),
            ),
            OutlinedButton(
              style: buttonStyle,
              onPressed: _isLoading
                  ? null
                  : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const RegisterScreen(),
                        ),
                      ),
              child: Text(context.tr('create_account')),
            ),
          ],
        ),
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
