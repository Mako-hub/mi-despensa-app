import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key});

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  bool _isChecking = false;
  bool _isResending = false;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = 60);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        timer.cancel();
        setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _checkNow() async {
    setState(() => _isChecking = true);
    try {
      final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
      final verified = await appConfig.checkEmailVerified();
      if (!mounted) return;
      if (!verified) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Todavía no figura verificado. Abre el enlace que enviamos a tu correo (revisa Spam) y vuelve a tocar aquí.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo comprobar: $e')),
      );
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  Future<void> _resendEmail() async {
    setState(() => _isResending = true);
    try {
      final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
      await appConfig.resendVerificationEmail();
      if (!mounted) return;
      _startCooldown();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Te reenviamos el correo de verificación.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo reenviar el correo: $e')),
      );
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final email = appConfig.currentUser?.email ?? '';
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(
                        child: TintedIcon(
                          icon: Icons.mark_email_unread_outlined,
                          size: 72,
                          iconSize: 34,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Verifica tu correo',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Enviamos un enlace de verificación a:',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: muted),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        email,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Abre ese enlace desde tu bandeja de entrada (o Spam) para confirmar tu identidad y entrar a Mi Despensa.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 13, color: muted, height: 1.45),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        onPressed: _isChecking ? null : _checkNow,
                        icon: _isChecking
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.verified_outlined, size: 20),
                        label: const Text('Ya verifiqué mi correo'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: (_isResending || _cooldownSeconds > 0)
                            ? null
                            : _resendEmail,
                        icon: const Icon(Icons.send_outlined, size: 18),
                        label: Text(
                          _cooldownSeconds > 0
                              ? 'Reenviar en ${_cooldownSeconds}s'
                              : 'Reenviar correo de verificación',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () async {
                          Provider.of<InventoryManagementProvider>(context,
                                  listen: false)
                              .clear();
                          Provider.of<ProductCatalogProvider>(context,
                                  listen: false)
                              .clear();
                          Provider.of<ReportingProvider>(context, listen: false)
                              .clearReports();
                          await appConfig.logout();
                        },
                        child: const Text('Usar otro correo / Cerrar sesión'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
