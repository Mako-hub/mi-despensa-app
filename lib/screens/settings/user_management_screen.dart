import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  bool _isLoading = false;
  List<AppUser> _restaurantUsers = [];

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);
    try {
      final firestore = Provider.of<FirestoreService>(context, listen: false);
      final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
      final restaurant = appConfig.selectedRestaurant;

      if (restaurant != null) {
        final users = await firestore.getRestaurantMembers(restaurant);
        if (!mounted) return;
        setState(() {
          _restaurantUsers = users;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.trRead('users_load_error', {'error': e})),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _revokeUser(AppUser user, AppConfigProvider appConfig) async {
    final resId = appConfig.selectedRestaurant?.id;
    if (resId == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('revoke_access_title')),
        content: Text(
          ctx.tr('revoke_access_msg', {'user': user.name ?? user.email ?? ''}),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('revoke_access_btn')),
          ),
        ],
      ),
    );

    if (confirm == true) {
      if (!mounted) return;
      setState(() => _isLoading = true);
      try {
        await appConfig.removeUserFromRestaurant(user.uid, resId);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.trRead('access_revoked_msg'))),
          );
          _loadUsers();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content:
                    Text(context.trRead('error_with_detail', {'error': e}))),
          );
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _regenerateCode(AppConfigProvider appConfig) async {
    final resId = appConfig.selectedRestaurant?.id;
    if (resId == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('regenerate_code_title')),
        content: Text(ctx.tr('regenerate_code_msg')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('cancel'))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('regenerate_btn')),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    setState(() => _isLoading = true);
    try {
      final newCode = await appConfig.regenerateJoinCode(resId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                context.trRead('new_code_generated_msg', {'code': newCode})),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context.trRead('error_with_detail', {'error': e}))),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteRestaurant(AppConfigProvider appConfig) async {
    final resId = appConfig.selectedRestaurant?.id;
    if (resId == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('delete_venue_title')),
        content: Text(ctx.tr('delete_venue_msg')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('delete')),
          ),
        ],
      ),
    );

    if (confirm == true) {
      if (!mounted) return;
      setState(() => _isLoading = true);
      try {
        await appConfig.deleteSelectedRestaurant();

        if (mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.trRead('venue_deleted_msg'))),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content:
                    Text(context.trRead('error_with_detail', {'error': e}))),
          );
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final restaurant = appConfig.selectedRestaurant;
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('staff_mgmt'))),
      body: restaurant == null
          ? EmptyState(
              icon: Icons.storefront_outlined,
              title: context.tr('select_restaurant_title'),
              message: context.tr('staff_need_restaurant'),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildQRCard(restaurant.joinCode, appConfig),
                  const SizedBox(height: 20),
                  SectionHeader(
                    title: context.tr('linked_users_section'),
                    subtitle: context.trPlural(
                        'linked_users_count', _restaurantUsers.length),
                  ),
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else
                    _buildUsersList(appConfig, restaurant),
                  const SizedBox(height: 24),
                  SectionHeader(title: context.tr('danger_zone_section')),
                  Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: const TintedIcon(
                        icon: Icons.delete_forever_outlined,
                        color: AppColors.danger,
                      ),
                      title: Text(
                        context.tr('delete_venue_title_btn'),
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        context.tr('delete_venue_sub'),
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                      trailing: Icon(Icons.chevron_right_rounded, color: muted),
                      onTap: _isLoading
                          ? null
                          : () => _deleteRestaurant(appConfig),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildQRCard(String code, AppConfigProvider appConfig) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Row(
              children: [
                const TintedIcon(icon: Icons.qr_code_2_rounded, size: 46),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('invite_code_title'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        context.tr('invite_code_sub'),
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: QrImageView(
                data: code,
                version: QrVersions.auto,
                size: 190,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              code,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 4,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: Text(context.tr('copy_code_btn')),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text(context.trRead('code_copied_msg'))),
                    );
                  },
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: Text(context.tr('regenerate_btn')),
                  onPressed:
                      _isLoading ? null : () => _regenerateCode(appConfig),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUsersList(AppConfigProvider appConfig, Restaurant restaurant) {
    if (_restaurantUsers.isEmpty) {
      return Card(
        margin: EdgeInsets.zero,
        child: EmptyState(
          icon: Icons.person_add_alt_1_outlined,
          title: context.tr('no_users_title'),
          message: context.tr('no_users_msg'),
        ),
      );
    }

    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);
    final lang = context.langCode;

    return LayoutBuilder(
      builder: (_, constraints) {
        const gap = 8.0;
        final cols = constraints.maxWidth >= 1100
            ? 3
            : constraints.maxWidth >= 680
                ? 2
                : 1;
        final cardWidth = (constraints.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: _restaurantUsers.map((user) {
            final isMe = user.uid == appConfig.currentUser?.uid;
            final isOwner = user.uid == restaurant.ownerId;
            final effectiveRole = restaurant.roleForUser(user.uid) ?? user.role;
            final roleText = AppStrings.roleLabel(lang, effectiveRole);
            final name = user.name?.trim().isNotEmpty == true
                ? user.name!
                : (user.email ?? context.tr('unnamed_user'));
            final initial =
                name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'U';

            return SizedBox(
              width: cardWidth,
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          initial,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              user.email ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: muted),
                            ),
                            const SizedBox(height: 5),
                            StatusPill(
                              label: isMe
                                  ? context
                                      .tr('role_you_badge', {'role': roleText})
                                  : roleText,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ],
                        ),
                      ),
                      if (!isMe && !isOwner)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PopupMenuButton<UserRole>(
                              icon: Icon(Icons.manage_accounts_outlined,
                                  color: muted, size: 20),
                              tooltip: context.tr('change_role_tooltip'),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              onSelected: (newRole) async {
                                try {
                                  await appConfig.updateUserRoleInRestaurant(
                                      user.uid, restaurant.id, newRole);
                                  if (mounted) {
                                    final newRoleLabel = AppStrings.roleLabel(
                                        context.langCodeRead, newRole);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(context.trRead(
                                            'role_updated_msg',
                                            {'role': newRoleLabel})),
                                      ),
                                    );
                                  }
                                  _loadUsers();
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(context.trRead(
                                            'error_with_detail', {'error': e})),
                                      ),
                                    );
                                  }
                                }
                              },
                              itemBuilder: (menuCtx) => [
                                PopupMenuItem(
                                  value: UserRole.restaurantManager,
                                  child: Text(menuCtx.tr('role_opt_manager')),
                                ),
                                PopupMenuItem(
                                  value: UserRole.employee,
                                  child: Text(menuCtx.tr('role_opt_employee')),
                                ),
                                PopupMenuItem(
                                  value: UserRole.viewer,
                                  child: Text(menuCtx.tr('role_opt_viewer')),
                                ),
                              ],
                            ),
                            IconButton(
                              icon: const Icon(Icons.person_remove_outlined,
                                  color: AppColors.danger, size: 20),
                              tooltip: context.tr('revoke_access_btn'),
                              onPressed: () => _revokeUser(user, appConfig),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
