import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Personal: quién entra al local, con qué rol, y el código para sumarse.
class WebSettingsStaff extends StatefulWidget {
  const WebSettingsStaff({super.key});

  @override
  State<WebSettingsStaff> createState() => _WebSettingsStaffState();
}

class _WebSettingsStaffState extends State<WebSettingsStaff> {
  static const _roleOptions = {
    UserRole.restaurantManager: 'role_opt_manager',
    UserRole.employee: 'role_opt_employee',
    UserRole.viewer: 'role_opt_viewer',
  };

  final _table = WebTableController<AppUser>();
  List<AppUser>? _users;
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
    final restaurant = context.read<AppConfigProvider>().selectedRestaurant;
    if (restaurant == null) return;
    try {
      final users = await context
          .read<FirestoreService>()
          .getRestaurantMembers(restaurant);
      if (!mounted) return;
      setState(() {
        _users = users;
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

  Future<void> _regenerate(Restaurant local) async {
    final config = context.read<AppConfigProvider>();
    final lang = context.langCodeRead;
    final confirmed = await _confirm(
        'regenerate_code_title', 'regenerate_code_msg', 'regenerate_btn');
    if (!confirmed || !mounted) return;
    await _run(() async => AppStrings.translate(lang, 'new_code_generated_msg',
        {'code': await config.regenerateJoinCode(local.id)}));
  }

  Future<void> _copy(String code) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = context.trRead('code_copied_msg');
    await Clipboard.setData(ClipboardData(text: code));
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  void _showQr(String code) => showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(dialogContext.tr('invite_code_title')),
          content: SizedBox(
            width: 280,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(dialogContext.tr('invite_code_sub')),
                const SizedBox(height: 14),
                // Blanco también de noche: si no, no se puede escanear.
                ColoredBox(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: QrImageView(data: code, size: 220),
                  ),
                ),
                const SizedBox(height: 10),
                SelectableText(
                  code,
                  style: webMono(dialogContext,
                      fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(dialogContext.tr('close')),
            ),
          ],
        ),
      );

  String _nameOf(AppUser user) => switch (user.name?.trim()) {
        final name? when name.isNotEmpty => name,
        _ => user.email ?? context.trRead('unnamed_user'),
      };

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfigProvider>();
    final local = config.selectedRestaurant;
    if (local == null) return const SizedBox.shrink();
    final users = _users;
    final search = InventoryQuery.fold(_search.trim());
    final visible = [
      for (final user in users ?? const <AppUser>[])
        if (InventoryQuery.fold('${_nameOf(user)} ${user.email ?? ''}')
            .contains(search))
          user,
    ];
    return Column(
      children: [
        _buildInvite(local),
        Expanded(
          child: WebTablePage(
            toolbar: [
              WebSearchField(
                  hint: 'search',
                  onChanged: (text) => setState(() => _search = text)),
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
                        : _buildTable(visible, local, config.currentUser?.uid),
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

  Widget _buildInvite(Restaurant local) => WebSheetToolbar(
        child: Wrap(
          spacing: 6,
          runSpacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${context.tr('invite_code_title')}:',
              style: webSans(context,
                  fontSize: 12, color: WebPalette.ink2(context)),
            ),
            SelectableText(
              local.joinCode,
              style: webMono(
                context,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: WebPalette.title(context),
                letterSpacing: 2,
              ),
            ),
            WebButton(
              dense: true,
              icon: Icons.copy_rounded,
              label: context.tr('copy_code_btn'),
              onPressed: () => _copy(local.joinCode),
            ),
            WebButton(
              dense: true,
              icon: Icons.qr_code_2_rounded,
              label: 'QR',
              onPressed: () => _showQr(local.joinCode),
            ),
            WebButton(
              dense: true,
              icon: Icons.refresh_rounded,
              label: context.tr('regenerate_btn'),
              enabled: !_busy,
              onPressed: () => _regenerate(local),
            ),
          ],
        ),
      );

  Widget _buildTable(List<AppUser> users, Restaurant local, String? myId) {
    final lang = context.langCode;
    String roleOf(AppUser user) {
      final role =
          AppStrings.roleLabel(lang, local.roleForUser(user.uid) ?? user.role);
      return user.uid == myId
          ? AppStrings.translate(lang, 'role_you_badge', {'role': role})
          : role;
    }

    // Nadie se cambia a sí mismo ni toca al dueño.
    bool isFixed(AppUser user) => user.uid == myId || user.uid == local.ownerId;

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
          cell: (context, user) => isFixed(user)
              ? WebCellText(roleOf(user))
              : MenuAnchor(
                  menuChildren: [
                    for (final option in _roleOptions.entries)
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
                  onPressed: _busy ? null : () => _revoke(user, local),
                ),
        ),
      ],
    );
  }
}
