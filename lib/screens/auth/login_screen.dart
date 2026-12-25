import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/screens/auth/register_screen.dart';
import 'package:mi_despensa_app/widgets/auth_layout.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;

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
  Widget build(BuildContext context) => Form(
        key: _formKey,
        child: AutofillGroup(
          child: AuthLayout(
            entrance: true,
            title: context.tr('login_title'),
            subtitle: context.tr('login_subtitle'),
            error: _error,
            children: [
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
              PasswordField(
                controller: _passwordController,
                label: context.tr('password'),
                onSubmitted: _signIn,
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
              AuthPrimaryButton(
                label: context.tr('sign_in'),
                busy: _isLoading,
                onPressed: _signIn,
              ),
              const AuthSeparator(),
              OutlinedButton(
                style: authButtonStyle,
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
