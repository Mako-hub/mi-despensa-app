import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';

/// Dirección que va en el mensaje para la persona invitada.
const String _appUrl = 'https://midespensa.makotech.ch/';

const Map<UserRole, String> inviteRoleOptions = {
  UserRole.restaurantManager: 'role_opt_manager',
  UserRole.employee: 'role_opt_employee',
  UserRole.viewer: 'role_opt_viewer',
};

/// Invitar a una persona a uno o más locales, o a ser ADMIN de la empresa.
/// Devuelve true si se creó la invitación.
Future<bool> showInviteDialog(
        BuildContext context, AppConfigProvider appConfig) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _InviteDialog(appConfig: appConfig),
    ) ??
    false;

class _InviteDialog extends StatefulWidget {
  final AppConfigProvider appConfig;

  const _InviteDialog({required this.appConfig});

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _email = TextEditingController();
  late final List<Restaurant> _venues = widget.appConfig.invitableVenues;
  late final Company? _company = widget.appConfig
      .companyById(widget.appConfig.selectedRestaurant?.companyId);
  late final Map<String, UserRole> _roles = {
    for (final venue in _venues)
      if (venue.id == widget.appConfig.selectedRestaurant?.id)
        venue.id: UserRole.employee,
  };
  bool _asAdmin = false;
  bool _busy = false;
  String? _error;

  /// Ya creada: mensaje para mandarle a la persona.
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = Invite.normalizeEmail(_email.text);
    final error = email == null
        ? 'invite_bad_email'
        : !_asAdmin && _roles.isEmpty
            ? 'invite_pick_venue'
            : null;
    if (error != null) {
      setState(() => _error = context.trRead(error));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? failure;
    String? message;
    try {
      final invites = await widget.appConfig.invite(
        email!,
        roles: _asAdmin ? const {} : _roles,
        adminOf: _asAdmin ? _company?.id : null,
      );
      if (!mounted) return;
      message = context.trRead('invite_message', {
        'places': invites.map((invite) => invite.place).join(', '),
        'url': _appUrl,
        'email': email,
      });
    } on AlreadyMemberException catch (e) {
      if (!mounted) return;
      failure = context
          .trRead('invite_already_member', {'email': email, 'place': e.place});
    } catch (e) {
      if (!mounted) return;
      failure = context.trRead('error_with_detail', {'error': e});
    }
    setState(() {
      _busy = false;
      _error = failure;
      _message = message;
    });
  }

  Future<void> _copy() async {
    final messenger = ScaffoldMessenger.of(context);
    final copied = context.trRead('invite_copied');
    await Clipboard.setData(ClipboardData(text: _message!));
    messenger.showSnackBar(SnackBar(content: Text(copied)));
  }

  @override
  Widget build(BuildContext context) {
    final message = _message;
    if (message != null) return _buildReady(context, message);
    return AlertDialog(
      title: Text(context.tr('invite_title')),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _email,
                enabled: !_busy,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: InputDecoration(labelText: context.tr('email')),
              ),
              const SizedBox(height: 10),
              if (_company case final company?)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _asAdmin,
                  title: Text(context
                      .tr('invite_company_admin', {'company': company.name})),
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _asAdmin = value ?? false),
                ),
              if (!_asAdmin)
                for (final venue in _venues) _buildVenue(context, venue),
              if (_error case final error?) ...[
                const SizedBox(height: 10),
                Text(
                  error,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: Text(context.tr('cancel')),
        ),
        ElevatedButton(
          onPressed: _busy ? null : _send,
          child: Text(context.tr('invite_btn')),
        ),
      ],
    );
  }

  Widget _buildVenue(BuildContext context, Restaurant venue) {
    final role = _roles[venue.id];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: role != null,
          title: Text(venue.name),
          onChanged: _busy
              ? null
              : (value) => setState(() => value ?? false
                  ? _roles[venue.id] = UserRole.employee
                  : _roles.remove(venue.id)),
        ),
        if (role != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 48, bottom: 4),
            child: DropdownButton<UserRole>(
              value: role,
              isExpanded: true,
              items: [
                for (final option in inviteRoleOptions.entries)
                  DropdownMenuItem(
                    value: option.key,
                    child: Text(context.tr(option.value),
                        overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _roles[venue.id] = value!),
            ),
          ),
      ],
    );
  }

  Widget _buildReady(BuildContext context, String message) => AlertDialog(
        title: Text(context.tr('invite_ready_title')),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('invite_ready_msg')),
              const SizedBox(height: 14),
              SelectableText(
                message,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('close')),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: Text(context.tr('invite_copy')),
            onPressed: _copy,
          ),
        ],
      );
}

/// Responder una invitación recibida.
Future<void> showInviteReplyDialog(
  BuildContext context,
  AppConfigProvider appConfig,
  Invite invite,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final lang = context.langCodeRead;
  final accept = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(dialogContext.tr('invite_received', {'place': invite.place})),
      content: Text(dialogContext.tr('invite_received_msg', {
        'role': AppStrings.roleLabel(dialogContext.langCode, invite.role),
      })),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(dialogContext.tr('invite_decline')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(dialogContext.tr('invite_accept')),
        ),
      ],
    ),
  );
  if (accept == null) return;
  try {
    await (accept
        ? appConfig.acceptInvite(invite)
        : appConfig.declineInvite(invite));
  } catch (e) {
    messenger.showSnackBar(SnackBar(
      content:
          Text(AppStrings.translate(lang, 'error_with_detail', {'error': e})),
    ));
  }
}
