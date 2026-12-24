import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/utils/session.dart';
import 'package:provider/provider.dart';

/// Pide confirmación y cierra la sesión.
Future<void> confirmLogout(BuildContext context) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(dialogContext.tr('logout_confirm_title')),
      content: Text(dialogContext.tr('logout_confirm_message')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(dialogContext.tr('cancel')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(dialogContext.tr('exit')),
        ),
      ],
    ),
  );
  if (confirm != true || !context.mounted) return;
  await closeSession(context);
}

/// Pide confirmación y manda el correo para cambiar la contraseña.
Future<void> confirmPasswordReset(BuildContext context) async {
  final email = context.read<AppConfigProvider>().currentUser?.email ?? '';
  final auth = context.read<AuthService>();
  final messenger = ScaffoldMessenger.of(context);
  final lang = context.langCodeRead;
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(dialogContext.tr('change_password')),
      content: Text(
        dialogContext.tr('reset_email_msg', {'email': email}),
        style: const TextStyle(fontSize: 13),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(dialogContext.tr('cancel')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(dialogContext.tr('send')),
        ),
      ],
    ),
  );
  if (confirm != true) return;
  String message;
  try {
    await auth.sendPasswordResetEmail(email);
    message = AppStrings.translate(lang, 'reset_email_sent', {'email': email});
  } catch (e) {
    message = AppStrings.translate(lang, 'error_with_detail', {'error': e});
  }
  messenger.showSnackBar(SnackBar(content: Text(message)));
}
