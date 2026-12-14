import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';

class AppConfigProvider with ChangeNotifier {
  static const String _stationKey = 'preferred_station';

  AppUser? _currentUser;
  Restaurant? _selectedRestaurant;
  String? _preferredStation;
  bool _isEmailVerified = true;
  bool _isLoading = false;
  String? _error;

  AppUser? get currentUser => _currentUser;
  Restaurant? get selectedRestaurant => _selectedRestaurant;
  String? get preferredStation => _preferredStation;
  bool get isEmailVerified => _isEmailVerified;
  bool get isLoading => _isLoading;
  String? get error => _error;

  final AuthService _authService;
  final FirestoreService _firestoreService;

  StreamSubscription<AppUser?>? _authSubscription;

  AppConfigProvider(this._authService, this._firestoreService) {
    _loadPreferredStation();
    _initAuthListener();
  }

  Future<void> _loadPreferredStation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_stationKey);
      if (saved != null && saved.isNotEmpty) {
        _preferredStation = saved;
        notifyListeners();
      }
    } catch (_) {
      // Ignorable en tests sin binding de SharedPreferences.
    }
  }

  Future<void> setPreferredStation(String? station) async {
    _preferredStation = (station != null && station.trim().isNotEmpty)
        ? station.trim()
        : null;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_preferredStation == null) {
        await prefs.remove(_stationKey);
      } else {
        await prefs.setString(_stationKey, _preferredStation!);
      }
    } catch (_) {}
  }

  void _initAuthListener() {
    _authSubscription =
        _authService.onAuthStateChanged.listen((AppUser? user) async {
      _isLoading = true;
      notifyListeners();

      try {
        _currentUser = user;
        _isEmailVerified =
            user == null ? false : _authService.isCurrentUserEmailVerified;
        if (_currentUser != null &&
            _currentUser!.assignedRestaurants.isNotEmpty) {
          if (_selectedRestaurant == null ||
              !_currentUser!.assignedRestaurants
                  .contains(_selectedRestaurant!.id)) {
            _selectedRestaurant = await _loadFirstAvailableRestaurant(
                _currentUser!.assignedRestaurants);
          }
        } else {
          _selectedRestaurant = null;
        }
        _error = null;
      } catch (e) {
        debugPrint("CRITICAL ERROR in auth listener: $e");
        _error = "Error al cargar datos de usuario: $e";
      } finally {
        _isLoading = false;
        notifyListeners();
      }
    }, onError: (e) {
      debugPrint("Auth stream error: $e");
      _error = "Authentication error: $e";
      _isLoading = false;
      notifyListeners();
    });
  }

  Future<Restaurant?> _loadFirstAvailableRestaurant(
      List<String> restaurantIds) async {
    for (final id in restaurantIds) {
      try {
        return await _firestoreService.getRestaurant(id);
      } catch (_) {
        // Si un restaurante fue borrado, intentamos con el siguiente.
      }
    }
    return null;
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> syncAfterAuth(AppUser user) async {
    _currentUser = user;
    _isEmailVerified = _authService.isCurrentUserEmailVerified;
    if (user.assignedRestaurants.isNotEmpty) {
      _selectedRestaurant =
          await _loadFirstAvailableRestaurant(user.assignedRestaurants);
    } else {
      _selectedRestaurant = null;
    }
    _error = null;
    _isLoading = false;
    notifyListeners();
  }

  Future<bool> checkEmailVerified() async {
    final verified = await _authService.reloadAndCheckEmailVerified();
    _isEmailVerified = verified;
    notifyListeners();
    return verified;
  }

  Future<void> resendVerificationEmail() async {
    await _authService.sendEmailVerification();
  }

  Future<void> setSelectedRestaurant(Restaurant? restaurant) async {
    _selectedRestaurant = restaurant;
    notifyListeners();
  }

  Future<void> updateUserProfile(AppUser updatedUser) async {
    try {
      await _firestoreService.updateUser(updatedUser);
      _currentUser = updatedUser;
      notifyListeners();
    } catch (e) {
      throw Exception('Failed to update user profile: $e');
    }
  }

  /// Devuelve el rol efectivo del usuario actual en [restaurantId],
  /// priorizando roles globales (`admin`/`globalManager`), luego el rol
  /// específico registrado en `restaurant.userRoles` / `ownerId`, y por último
  /// el rol global del perfil para compatibilidad con datos previos.
  UserRole? roleForRestaurant(String restaurantId) {
    final user = _currentUser;
    if (user == null) return null;

    if (user.role == UserRole.admin || user.role == UserRole.globalManager) {
      return user.role;
    }

    if (_selectedRestaurant?.id == restaurantId) {
      final specific = _selectedRestaurant!.roleForUser(user.uid);
      if (specific != null) return specific;
    }

    return user.role;
  }

  /// Cualquier usuario autenticado puede declarar su propio establecimiento.
  bool get canCreateRestaurant => _currentUser != null;

  /// Permiso para acciones operativas rápidas de cocina (sumar/restar stock,
  /// marcar productos para comprar, registrar compra).
  bool canAdjustStock(String restaurantId) {
    final user = _currentUser;
    if (user == null || restaurantId.isEmpty) return false;

    final role = roleForRestaurant(restaurantId);
    if (role == UserRole.admin || role == UserRole.globalManager) return true;
    if (role == UserRole.viewer || role == null) return false;

    if (_selectedRestaurant?.id == restaurantId &&
        _selectedRestaurant?.ownerId == user.uid) {
      return true;
    }

    return user.assignedRestaurants.contains(restaurantId) &&
        (role == UserRole.owner ||
            role == UserRole.restaurantManager ||
            role == UserRole.employee);
  }

  /// Permiso para administrar productos, categorías y ubicaciones.
  bool canManageRestaurant(String restaurantId) {
    final user = _currentUser;
    if (user == null || restaurantId.isEmpty) return false;

    final role = roleForRestaurant(restaurantId);
    if (role == UserRole.admin || role == UserRole.globalManager) return true;
    if (role == UserRole.viewer || role == UserRole.employee || role == null) {
      return false;
    }

    if (_selectedRestaurant?.id == restaurantId &&
        _selectedRestaurant?.ownerId == user.uid) {
      return true;
    }

    return user.assignedRestaurants.contains(restaurantId) &&
        (role == UserRole.restaurantManager || role == UserRole.owner);
  }

  /// Permiso para gestionar personal, código QR, datos del local y eliminación.
  bool canManageStaff(String restaurantId) {
    final user = _currentUser;
    if (user == null || restaurantId.isEmpty) return false;

    final role = roleForRestaurant(restaurantId);
    return role == UserRole.admin ||
        role == UserRole.owner ||
        (_selectedRestaurant?.id == restaurantId &&
            _selectedRestaurant?.ownerId == user.uid);
  }

  Future<void> updateUserRoleInRestaurant(
      String userId, String restaurantId, UserRole newRole) async {
    if (!canManageStaff(restaurantId)) {
      throw Exception('No tienes permisos para cambiar roles');
    }
    try {
      await _firestoreService.updateUserRoleInRestaurant(
          userId, restaurantId, newRole);
      if (_selectedRestaurant?.id == restaurantId) {
        final updatedRoles =
            Map<String, String>.from(_selectedRestaurant!.userRoles);
        updatedRoles[userId] = newRole.toString();
        _selectedRestaurant =
            _selectedRestaurant!.copyWith(userRoles: updatedRoles);
        notifyListeners();
      }
    } catch (e) {
      throw Exception('Error al cambiar rol: $e');
    }
  }

  /// Revoca el acceso de [userId] al establecimiento [restaurantId] sin borrar
  /// su cuenta ni su acceso a otros establecimientos.
  Future<void> removeUserFromRestaurant(
      String userId, String restaurantId) async {
    if (!canManageStaff(restaurantId)) {
      throw Exception('No tienes permisos para revocar usuarios');
    }
    if (_selectedRestaurant?.id == restaurantId &&
        _selectedRestaurant?.ownerId == userId) {
      throw Exception('No puedes eliminar al propietario del establecimiento');
    }
    try {
      await _firestoreService.removeUserFromRestaurant(userId, restaurantId);
      if (_selectedRestaurant?.id == restaurantId) {
        final updatedUsers =
            List<String>.from(_selectedRestaurant!.assignedUsers)
              ..remove(userId);
        final updatedRoles =
            Map<String, String>.from(_selectedRestaurant!.userRoles)
              ..remove(userId);
        _selectedRestaurant = _selectedRestaurant!.copyWith(
          assignedUsers: updatedUsers,
          userRoles: updatedRoles,
        );
        notifyListeners();
      }
    } catch (e) {
      throw Exception('Error al quitar usuario del establecimiento: $e');
    }
  }

  Future<void> changeUserRole(String userId, UserRole newRole) async {
    final resId = _selectedRestaurant?.id;
    if (resId != null) {
      await updateUserRoleInRestaurant(userId, resId, newRole);
      return;
    }
    if (_currentUser?.role != UserRole.admin &&
        _currentUser?.role != UserRole.owner) {
      throw Exception('No tienes permisos para cambiar roles');
    }
    try {
      final userToUpdate = await _firestoreService.getUser(userId);
      final updatedUser = AppUser(
        uid: userToUpdate.uid,
        email: userToUpdate.email,
        name: userToUpdate.name,
        role: newRole,
        assignedRestaurants: userToUpdate.assignedRestaurants,
      );
      await _firestoreService.updateUser(updatedUser);
    } catch (e) {
      throw Exception('Error al cambiar rol: $e');
    }
  }

  Future<void> deleteUser(String userId) async {
    final resId = _selectedRestaurant?.id;
    if (resId != null) {
      await removeUserFromRestaurant(userId, resId);
      return;
    }
    if (_currentUser?.role != UserRole.admin &&
        _currentUser?.role != UserRole.owner) {
      throw Exception('No tienes permisos para eliminar usuarios');
    }
    try {
      await _firestoreService.deleteUser(userId);
      notifyListeners();
    } catch (e) {
      throw Exception('Error al eliminar usuario: $e');
    }
  }

  Future<void> updateRestaurantDetails(Restaurant updated) async {
    if (!canManageStaff(updated.id)) {
      throw Exception('No tienes permisos para editar el establecimiento');
    }
    await _firestoreService.updateRestaurant(updated);
    if (_selectedRestaurant?.id == updated.id) {
      _selectedRestaurant = updated;
      notifyListeners();
    }
  }

  Future<String> regenerateJoinCode(String restaurantId) async {
    if (!canManageStaff(restaurantId)) {
      throw Exception('No tienes permisos para regenerar el código');
    }
    final current = _selectedRestaurant?.id == restaurantId
        ? _selectedRestaurant!
        : await _firestoreService.getRestaurant(restaurantId);
    final newCode = await generateGlobalUniqueToken();
    final updated = current.copyWith(joinCode: newCode);
    await _firestoreService.updateRestaurant(updated);
    if (_selectedRestaurant?.id == restaurantId) {
      _selectedRestaurant = updated;
      notifyListeners();
    }
    return newCode;
  }

  Future<void> deleteSelectedRestaurant() async {
    final restaurant = _selectedRestaurant;
    final user = _currentUser;
    if (restaurant == null || user == null) return;
    if (!canManageStaff(restaurant.id)) {
      throw Exception('No tienes permisos para eliminar el establecimiento');
    }

    await _firestoreService.deleteRestaurant(restaurant.id);

    final remainingIds =
        user.assignedRestaurants.where((id) => id != restaurant.id).toList();
    _currentUser = AppUser(
      uid: user.uid,
      email: user.email,
      name: user.name,
      role: user.role,
      assignedRestaurants: remainingIds,
    );
    _selectedRestaurant = remainingIds.isNotEmpty
        ? await _loadFirstAvailableRestaurant(remainingIds)
        : null;
    notifyListeners();
  }

  Future<void> joinRestaurantByCode(String code) async {
    if (_currentUser == null) return;
    _setLoading(true);
    try {
      final normalized = code.trim().toUpperCase();
      final restaurant =
          await _firestoreService.getRestaurantByJoinCode(normalized);
      if (restaurant == null) {
        throw Exception('Código inválido o establecimiento no encontrado.');
      }

      if (_currentUser!.assignedRestaurants.contains(restaurant.id)) {
        throw Exception('Ya eres miembro de este establecimiento.');
      }

      final updatedRestaurants =
          List<String>.from(_currentUser!.assignedRestaurants)
            ..add(restaurant.id);
      final updatedUser = AppUser(
        uid: _currentUser!.uid,
        email: _currentUser!.email,
        name: _currentUser!.name,
        role: _currentUser!.role,
        assignedRestaurants: updatedRestaurants,
      );
      await _firestoreService.updateUser(updatedUser);
      _currentUser = updatedUser;

      final updatedUsers = List<String>.from(restaurant.assignedUsers);
      if (!updatedUsers.contains(_currentUser!.uid)) {
        updatedUsers.add(_currentUser!.uid);
      }
      final updatedRoles = Map<String, String>.from(restaurant.userRoles);
      // Al unirse por código, ingresa como observador hasta que el dueño asigne rol.
      updatedRoles[_currentUser!.uid] =
          (_currentUser!.role == UserRole.admin
                  ? UserRole.admin
                  : UserRole.viewer)
              .toString();

      final updatedRestaurant = restaurant.copyWith(
        assignedUsers: updatedUsers,
        userRoles: updatedRoles,
      );
      await _firestoreService.updateRestaurant(updatedRestaurant);

      _selectedRestaurant = updatedRestaurant;
      notifyListeners();
    } finally {
      _setLoading(false);
    }
  }

  Future<String> generateGlobalUniqueToken() async {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rnd = Random();
    String code;
    bool exists = true;
    do {
      code = String.fromCharCodes(Iterable.generate(
          6, (_) => chars.codeUnitAt(rnd.nextInt(chars.length))));
      final existing = await _firestoreService.getRestaurantByJoinCode(code);
      exists = existing != null;
    } while (exists);
    return code;
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  Restaurant? getRestaurantById(String restaurantId) {
    if (_currentUser != null &&
        _currentUser!.assignedRestaurants.contains(restaurantId)) {
      return _selectedRestaurant?.id == restaurantId
          ? _selectedRestaurant
          : null;
    }
    return null;
  }

  Future<void> logout() async {
    try {
      await _authService.signOut();
      _currentUser = null;
      _selectedRestaurant = null;
      _error = null;
      notifyListeners();
    } catch (e) {
      _error = 'Error during logout: $e';
      notifyListeners();
    }
  }
}
