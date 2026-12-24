import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/screens/web/web_data_table.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/invite_dialogs.dart';
import 'package:provider/provider.dart';

/// Personal: quién entra al local, con qué rol, y las invitaciones. Un gerente
/// invita; cambiar roles y quitar gente es de los ADMIN.
class WebSettingsStaff extends StatefulWidget {
  const WebSettingsStaff({super.key});

  @override
  State<WebSettingsStaff> createState() => _WebSettingsStaffState();
}

class _WebSettingsStaffState extends State<WebSettingsStaff> {
  final _table = WebTableController<AppUser>();
  List<AppUser>? _users;
  List<Invite> _invites = const [];
  Object? _loadError;
  String _search = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final config = context.read<AppConfigProvider>();
    final firestore = context.read<FirestoreService>();
    final restaurant = config.selectedRestaurant;
    if (restaurant == null) return;
    final companyId = restaurant.companyId;
    try {
      final (users, venueInvites, adminInvites) = await (
        firestore.getRestaurantMembers(restaurant),
        companyId == null
            ? Future.value(const <Invite>[])
            : firestore.getVenueInvites(restaurant.id),
        companyId != null && config.isCompanyAdmin(companyId)
            ? firestore.getAdminInvites(companyId)
            : Future.value(const <Invite>[]),
      ).wait;
      if (!mounted) return;
      setState(() {
        _users = users;
        _invites = [...adminInvites, ...venueInvites];
        _loadError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _retry() {
    setState(() => _loadError = null);
    _load();
  }

  /// Hace [task] con los botones bloqueados y avisa cómo salió.
  Future<void> _run(Future<String> Function() task) async {
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    setState(() => _busy = true);
    String message;
    try {
      message = await task();
    } catch (e) {
      message = AppStrings.translate(lang, 'error_with_detail', {'error': e});
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (mounted) setState(() => _busy = false);
  }

  Future<bool> _confirm(
    String title,
    String message,
    String button, {
    Map<String, Object> args = const {},
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(dialogContext.tr(title)),
          content: Text(dialogContext.tr(message, args)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(dialogContext.tr('cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(dialogContext.tr(button)),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _changeRole(AppUser user, Restaurant local, UserRole role) {
    final config = context.read<AppConfigProvider>();
    final lang = context.langCodeRead;
    return _run(() async {
      await config.updateUserRoleInRestaurant(user.uid, local.id, role);
      await _load();
      return AppStrings.translate(
          lang, 'role_updated_msg', {'role': AppStrings.roleLabel(lang, role)});
    });
  }

  Future<void> _revoke(AppUser user, Restaurant local) async {
    final config = context.read<AppConfigProvider>();
    final lang = context.langCodeRead;
    final confirmed = await _confirm(
      'revoke_access_title',
      'revoke_access_msg',
      'revoke_access_btn',
      args: {'user': _nameOf(user)},
    );
    if (!confirmed || !mounted) return;
    await _run(() async {
      await config.removeUserFromRestaurant(user.uid, local.id);
      await _load();
      return AppStrings.translate(lang, 'access_revoked_msg');
    });
  }

  Future<void> _removeAdmin(AppUser admin, Company company) async {
    final config = context.read<AppConfigProvider>();
    final lang = context.langCodeRead;
    final confirmed = await _confirm(
      'admin_remove_title',
      'admin_remove_msg',
      'revoke_access_btn',
      args: {'user': _nameOf(admin), 'company': company.name},
    );
    if (!confirmed || !mounted) return;
    await _run(() async {
      await config.removeCompanyAdmin(admin.uid, company.id);
      return AppStrings.translate(lang, 'access_revoked_msg');
    });
  }

  Future<void> _invite() async {
    final created =
        await showInviteDialog(context, context.read<AppConfigProvider>());
    if (created) await _load();
  }

  Future<void> _cancelInvite(Invite invite) {
    final firestore = context.read<FirestoreService>();
    final lang = context.langCodeRead;
    return _run(() async {
      await firestore.deleteInvite(invite);
      await _load();
      return AppStrings.translate(lang, 'invite_cancelled');
    });
  }

  String _nameOf(AppUser user) => switch (user.name?.trim()) {
        final name? when name.isNotEmpty => name,
        _ => user.email ?? context.trRead('unnamed_user'),
      };

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfigProvider>();
    final local = config.selectedRestaurant;
    if (local == null) return const SizedBox.shrink();
    final company = config.companyById(local.companyId);
    final team = _users;
    // Quien ya es ADMIN no se repite como parte del equipo.
    final users = team == null
        ? null
        : [
            ...?company?.admins,
            for (final user in team)
              if (!(company?.hasAdmin(user.uid) ?? false)) user,
          ];
    final search = InventoryQuery.fold(_search.trim());
    final visible = [
      for (final user in users ?? const <AppUser>[])
        if (InventoryQuery.fold('${_nameOf(user)} ${user.email ?? ''}')
            .contains(search))
          user,
    ];
    return Column(
      children: [
        if (_invites.isNotEmpty) _buildInvites(),
        Expanded(
          child: WebTablePage(
            toolbar: [
              WebSearchField(
                  hint: 'search',
                  onChanged: (text) => setState(() => _search = text)),
              if (config.invitableVenues.any((venue) => venue.id == local.id))
                WebButton(
                  dense: true,
                  icon: Icons.person_add_alt_1_outlined,
                  label: context.tr('invite_btn'),
                  enabled: !_busy,
                  onPressed: _invite,
                ),
              WebPrintButton(
                enabled: visible.isNotEmpty,
                sheet: () => PrintSheet(
                  title: context.trRead('web_set_tab_staff'),
                  note: printSearch(_search),
                  sections: [_table.printSection()],
                ),
              ),
            ],
            child: _loadError != null
                ? _buildError()
                : users == null
                    ? const WebTableLoading()
                    : visible.isEmpty
                        ? WebTableEmpty(
                            icon: Icons.groups_outlined,
                            title: context.tr(users.isEmpty
                                ? 'no_users_title'
                                : 'no_results_title'),
                            message: users.isEmpty
                                ? context.tr('no_users_msg')
                                : null,
                          )
                        : _buildTable(visible, local, company,
                            myId: config.currentUser?.uid,
                            canEdit: config.canManageStaff(local.id)),
          ),
        ),
      ],
    );
  }

  Widget _buildError() => Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: WebEmptyPanel(
            icon: Icons.cloud_off_rounded,
            title: context.tr('users_load_error', {'error': '$_loadError'}),
            action: WebButton(
              icon: Icons.refresh_rounded,
              label: context.tr('retry'),
              onPressed: _retry,
            ),
          ),
        ),
      );

  Widget _buildInvites() {
    final lang = context.langCode;
    return WebSheetToolbar(
      child: Wrap(
        spacing: 14,
        runSpacing: 5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${context.tr('invites_pending')}:',
            style:
                webSans(context, fontSize: 12, color: WebPalette.ink2(context)),
          ),
          for (final invite in _invites)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    '${invite.email} · ${AppStrings.roleLabel(lang, invite.role)}',
                    overflow: TextOverflow.ellipsis,
                    style: webSans(context,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: WebPalette.title(context)),
                  ),
                ),
                WebRowIconButton(
                  icon: Icons.close_rounded,
                  tooltip: context.tr('invite_cancel'),
                  onPressed: _busy ? null : () => _cancelInvite(invite),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildTable(
    List<AppUser> users,
    Restaurant local,
    Company? company, {
    required String? myId,
    required bool canEdit,
  }) {
    final lang = context.langCode;
    String roleOf(AppUser user) {
      final role = AppStrings.roleLabel(lang, user.role);
      return user.uid == myId
          ? AppStrings.translate(lang, 'role_you_badge', {'role': role})
          : role;
    }

    bool isAdmin(AppUser user) => company?.hasAdmin(user.uid) ?? false;
    // Nadie se cambia a sí mismo ni toca al dueño.
    bool isFixed(AppUser user) =>
        !canEdit || user.uid == myId || user.uid == local.ownerId;

    return WebDataTable<AppUser>(
      controller: _table,
      rows: users,
      idOf: (user) => user.uid,
      initialSort: 0,
      columns: [
        WebColumn(
          label: context.tr('name'),
          flex: 3,
          sortKey: (user) => InventoryQuery.fold(_nameOf(user)),
          text: _nameOf,
          cell: (_, user) =>
              WebCellText(_nameOf(user), strong: true, tooltip: true),
        ),
        WebColumn(
          label: context.tr('email'),
          flex: 3,
          sortKey: (user) => user.email?.toLowerCase(),
          text: (user) => user.email,
          cell: (_, user) => WebCellText(user.email, tooltip: true),
        ),
        WebColumn(
          label: context.tr('web_set_role'),
          width: 190,
          sortKey: roleOf,
          text: roleOf,
          cell: (context, user) => isFixed(user) || isAdmin(user)
              ? WebCellText(roleOf(user))
              : MenuAnchor(
                  menuChildren: [
                    for (final option in inviteRoleOptions.entries)
                      MenuItemButton(
                        onPressed: () => _changeRole(user, local, option.key),
                        child: Text(context.tr(option.value)),
                      ),
                  ],
                  builder: (context, menu, _) => Tooltip(
                    message: context.tr('change_role_tooltip'),
                    child: WebRowButton(
                      label: '${roleOf(user)} ▾',
                      onPressed: _busy
                          ? null
                          : () => menu.isOpen ? menu.close() : menu.open(),
                    ),
                  ),
                ),
        ),
        WebColumn(
          label: '',
          width: 44,
          alignEnd: true,
          cell: (context, user) => isFixed(user)
              ? const SizedBox.shrink()
              : WebRowIconButton(
                  icon: Icons.person_remove_outlined,
                  tooltip: context.tr('revoke_access_btn'),
                  onPressed: _busy
                      ? null
                      : () => company != null && isAdmin(user)
                          ? _removeAdmin(user, company)
                          : _revoke(user, local),
                ),
        ),
      ],
    );
  }
}
