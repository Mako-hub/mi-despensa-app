import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/widgets/auth_layout.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;

    if (_passwordController.text != _confirmPasswordController.text) {
      setState(() {
        _error = context.trRead('passwords_not_match');
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final AuthService authService =
          Provider.of<AuthService>(context, listen: false);
      final AppConfigProvider appConfig =
          Provider.of<AppConfigProvider>(context, listen: false);

      // El usuario se registra como Viewer por defecto.
      // Se convertirá en Owner si declara un restaurante.
      final newUser = await authService.createUserWithEmailAndPassword(
        _emailController.text.trim(),
        _passwordController.text.trim(),
        _nameController.text.trim(),
        UserRole.viewer,
        [],
      );

      await appConfig.syncAfterAuth(newUser);

      if (mounted) {
        Navigator.of(context).pop();
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppStrings.authErrorMessage(
            context.langCodeRead, e.code, e.message);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = context.trRead('unexpected_error', {'error': e});
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _formKey,
        child: AutofillGroup(
          child: AuthLayout(
            title: context.tr('register_heading'),
            subtitle: context.tr('register_subtitle'),
            error: _error,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: context.tr('full_name'),
                  prefixIcon: const Icon(Icons.person_outline, size: 20),
                ),
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                validator: (value) => FormValidators.validateRequired(
                  value,
                  fieldName: context.trRead('name'),
                  lang: context.langCodeRead,
                ),
              ),
              const SizedBox(height: 14),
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
                autofillHints: const [AutofillHints.newPassword],
                validator: (v) => FormValidators.validatePassword(
                  v,
                  lang: context.langCodeRead,
                ),
              ),
              const SizedBox(height: 14),
              PasswordField(
                controller: _confirmPasswordController,
                label: context.tr('confirm_password'),
                icon: Icons.lock_reset_outlined,
                autofillHints: const [AutofillHints.newPassword],
                onSubmitted: _register,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return context.trRead('confirm_password_required');
                  }
                  if (value != _passwordController.text) {
                    return context.trRead('passwords_not_match');
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              AuthPrimaryButton(
                label: context.tr('create_account_btn'),
                busy: _isLoading,
                onPressed: _register,
              ),
              const AuthSeparator(),
              OutlinedButton(
                style: authButtonStyle,
                onPressed: _isLoading ? null : () => Navigator.pop(context),
                child: Text(context.tr('already_account')),
              ),
            ],
          ),
        ),
      );
}
