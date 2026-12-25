import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/utils/session.dart';
import 'package:mi_despensa_app/widgets/auth_layout.dart';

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
          SnackBar(content: Text(context.trRead('verify_not_yet'))),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(context.trRead('verify_check_error', {'error': e}))),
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
        SnackBar(content: Text(context.trRead('verify_resent_ok'))),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(context.trRead('verify_resend_error', {'error': e}))),
      );
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = context.watch<AppConfigProvider>().currentUser?.email ?? '';

    return AuthLayout(
      title: context.tr('verify_title'),
      subtitle: context.tr('verify_sent_to'),
      children: [
        _SentTo(email),
        const SizedBox(height: 22),
        AuthPrimaryButton(
          label: context.tr('verify_check_btn'),
          busy: _isChecking,
          onPressed: _checkNow,
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: authButtonStyle,
          onPressed: _isResending || _cooldownSeconds > 0 ? null : _resendEmail,
          child: Text(
            _cooldownSeconds > 0
                ? context.tr(
                    'verify_resend_wait',
                    {'seconds': _cooldownSeconds},
                  )
                : context.tr('verify_resend_btn'),
          ),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => closeSession(context),
          child: Text(context.tr('verify_logout_btn')),
        ),
      ],
    );
  }
}

/// A qué correo se envió el enlace y qué hacer con él.
class _SentTo extends StatelessWidget {
  final String email;

  const _SentTo(this.email);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                Icons.mark_email_unread_outlined,
                size: 20,
                color: colors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  email,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: colors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          context.tr('verify_hint'),
          style: TextStyle(
            fontSize: 13,
            height: 1.45,
            color: colors.onSurface.withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }
}
