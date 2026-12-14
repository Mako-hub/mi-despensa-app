import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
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
      final resId = appConfig.selectedRestaurant?.id;

      if (resId != null) {
        final users = await firestore.getUsersByRestaurant(resId);
        if (!mounted) return;
        setState(() {
          _restaurantUsers = users;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar usuarios: $e')),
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
        title: const Text('¿Quitar acceso al establecimiento?'),
        content: Text(
          'Se revocará el acceso de ${user.name ?? user.email} a este establecimiento. Su cuenta seguirá activa para otros locales.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Quitar acceso'),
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
              const SnackBar(content: Text('Acceso revocado correctamente.')));
          _loadUsers();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Error: $e')));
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
        title: const Text('¿Regenerar código de invitación?'),
        content: const Text(
          'El código y QR anteriores dejarán de funcionar. Los miembros actuales mantendrán su acceso.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Regenerar'),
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
          SnackBar(content: Text('Nuevo código generado: $newCode')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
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
        title: const Text('¿Eliminar establecimiento?'),
        content: const Text(
            'Esta acción es irreversible y borrará el restaurante, su inventario, ubicaciones y categorías para todos los usuarios.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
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
              const SnackBar(content: Text('Establecimiento eliminado.')));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Error: $e')));
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  String _roleLabel(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return 'Administrador';
      case UserRole.owner:
        return 'Propietario';
      case UserRole.globalManager:
        return 'Gerente general';
      case UserRole.restaurantManager:
        return 'Gerente';
      case UserRole.employee:
        return 'Empleado';
      case UserRole.viewer:
        return 'Observador';
    }
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final restaurant = appConfig.selectedRestaurant;
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

    return Scaffold(
      appBar: AppBar(title: const Text('Gestión de personal')),
      body: restaurant == null
          ? const EmptyState(
              icon: Icons.storefront_outlined,
              title: 'Selecciona un establecimiento',
              message:
                  'Necesitas elegir un establecimiento para gestionar su personal.',
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildQRCard(restaurant.joinCode, appConfig),
                  const SizedBox(height: 20),
                  SectionHeader(
                    title: 'Usuarios vinculados',
                    subtitle:
                        '${_restaurantUsers.length} ${_restaurantUsers.length == 1 ? 'persona con acceso' : 'personas con acceso'}',
                  ),
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else
                    _buildUsersList(appConfig, restaurant),
                  const SizedBox(height: 24),
                  const SectionHeader(title: 'Zona de riesgo'),
                  Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: const TintedIcon(
                        icon: Icons.delete_forever_outlined,
                        color: AppColors.danger,
                      ),
                      title: const Text(
                        'Eliminar establecimiento',
                        style: TextStyle(
                          color: AppColors.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        'Borra el establecimiento y todos sus datos para el equipo.',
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
                      const Text(
                        'Código de invitación',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Muéstrale este QR a tu equipo para que se una.',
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
                  label: const Text('Copiar código'),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Código copiado al portapapeles')),
                    );
                  },
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('Regenerar'),
                  onPressed: _isLoading
                      ? null
                      : () => _regenerateCode(appConfig),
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
      return const Card(
        margin: EdgeInsets.zero,
        child: EmptyState(
          icon: Icons.person_add_alt_1_outlined,
          title: 'Aún no hay usuarios',
          message: 'Comparte el código de invitación para añadir personal.',
        ),
      );
    }

    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

    return Column(
      children: _restaurantUsers.map((user) {
        final isMe = user.uid == appConfig.currentUser?.uid;
        final isOwner = user.uid == restaurant.ownerId;
        final effectiveRole = restaurant.roleForUser(user.uid) ?? user.role;
        final name = user.name?.trim().isNotEmpty == true
            ? user.name!
            : (user.email ?? 'Sin nombre');
        final initial =
            name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'U';

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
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
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user.email ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: muted),
                      ),
                      const SizedBox(height: 6),
                      StatusPill(
                        label: isMe
                            ? '${_roleLabel(effectiveRole)} · Tú'
                            : _roleLabel(effectiveRole),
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
                            color: muted, size: 21),
                        tooltip: 'Cambiar rol',
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        onSelected: (newRole) async {
                          try {
                            await appConfig.updateUserRoleInRestaurant(
                                user.uid, restaurant.id, newRole);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      'Rol actualizado a ${_roleLabel(newRole)}.'),
                                ),
                              );
                            }
                            _loadUsers();
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Error: $e')),
                              );
                            }
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: UserRole.restaurantManager,
                            child: Text('Gerente (productos y zonas)'),
                          ),
                          PopupMenuItem(
                            value: UserRole.employee,
                            child: Text('Empleado (ajustar stock y compras)'),
                          ),
                          PopupMenuItem(
                            value: UserRole.viewer,
                            child: Text('Observador (solo lectura)'),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.person_remove_outlined,
                            color: AppColors.danger, size: 21),
                        tooltip: 'Quitar acceso',
                        onPressed: () => _revokeUser(user, appConfig),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
