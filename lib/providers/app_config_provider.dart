import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/currency.dart';
import 'package:uuid/uuid.dart';

typedef _Access = ({
  List<Company> companies,
  List<Restaurant> venues,
  List<Invite> invites,
});

/// La persona invitada ya tiene acceso a [place].
class AlreadyMemberException implements Exception {
  final String place;

  const AlreadyMemberException(this.place);
}

class AppConfigProvider with ChangeNotifier {
  static const String _stationKey = 'preferred_station';
  static const String _areaKey = 'last_area';

  AppUser? _currentUser;
  Restaurant? _venue;

  Restaurant? get _selectedRestaurant => _venue;

  /// Los importes de toda la app usan la moneda del local activo.
  set _selectedRestaurant(Restaurant? venue) {
    _venue = venue;
    ActiveCurrency.code = venue?.currency;
  }

  String? _preferredStation;
  String? _lastAreaId;
  bool _isEmailVerified = true;
  bool _isLoading = false;
  String? _error;

  List<Restaurant> _venues = const [];
  List<Company> _companies = const [];
  List<Invite> _invites = const [];

  /// Locales a los que entra el usuario, por nombre.
  List<Restaurant> get venues => _venues;

  /// Empresas donde el usuario es ADMIN.
  List<Company> get companies => _companies;

  /// Invitaciones que recibió y todavía no respondió.
  List<Invite> get pendingInvites => _invites;

  AppUser? get currentUser => _currentUser;
  Restaurant? get selectedRestaurant => _selectedRestaurant;
  String? get preferredStation => _preferredStation;

  /// Última área para la que se retiró en este equipo.
  String? get lastAreaId => _lastAreaId;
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
      _lastAreaId = prefs.getString(_areaKey);
      final saved = prefs.getString(_stationKey);
      if (saved != null && saved.isNotEmpty) {
        _preferredStation = saved;
        notifyListeners();
      }
    } catch (_) {
      // Ignorable en tests sin binding de SharedPreferences.
    }
  }

  Future<void> setLastArea(String areaId) async {
    _lastAreaId = areaId;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_areaKey, areaId);
    } catch (e) {
      debugPrint('Failed to save the last area: $e');
    }
  }

  Future<void> setPreferredStation(String? station) async {
    _preferredStation =
        (station != null && station.trim().isNotEmpty) ? station.trim() : null;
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
        await _applySession(user);
        _error = null;
      } catch (e) {
        debugPrint("CRITICAL ERROR in auth listener: $e");
        _error = AppStrings.translate(
            AppStrings.currentLocaleCode, 'error_load_user', {'error': '$e'});
      } finally {
        _isLoading = false;
        notifyListeners();
      }
    }, onError: (e) {
      debugPrint("Auth stream error: $e");
      _error = AppStrings.translate(AppStrings.currentLocaleCode,
          'err_error_al_iniciar_sesion', {'error': '$e'});
      _isLoading = false;
      notifyListeners();
    });
  }

  /// Carga los locales reales del usuario. La pertenencia la define el
  /// restaurante (`assignedUsers`); la lista del perfil solo aporta el orden,
  /// porque el dueño no puede editar el perfil de quien revoca.
  Future<void> _applySession(AppUser? user) async {
    _isEmailVerified = user != null && _authService.isCurrentUserEmailVerified;
    if (user == null || !_isEmailVerified) {
      _currentUser = user;
      _clearAccess();
      return;
    }

    try {
      _setAccess(user, await _fetchAccess(user));
    } catch (_) {
      _currentUser = user;
      rethrow;
    }
    _syncAccess(_venues);
    _syncCompanyAccess();
    _syncCompanyVenues();
  }

  /// Vuelve a leer empresas, locales e invitaciones, por si alguien los cambió.
  Future<void> refreshAccess() async {
    final user = _currentUser;
    if (user == null || !_isEmailVerified) return;
    final access = await _fetchAccess(user);
    if (_currentUser?.uid != user.uid) return;
    _setAccess(_currentUser!, access);
    _syncCompanyAccess();
    _syncCompanyVenues();
    notifyListeners();
  }

  Future<_Access> _fetchAccess(AppUser user) async {
    final invites = _fetchInvites(user);
    final companies = await _firestoreService.getCompaniesByAdmin(user.uid);
    final venues = await _firestoreService.getRestaurantsByUser(user.uid,
        companyIds: companies.map((company) => company.id));
    return (companies: companies, venues: venues, invites: await invites);
  }

  /// Sin invitaciones igual se puede trabajar: si fallan, no frena el ingreso.
  Future<List<Invite>> _fetchInvites(AppUser user) async {
    final email = user.email;
    if (email == null) return const [];
    try {
      return await _firestoreService.getInvitesForEmail(email);
    } on Exception catch (e) {
      debugPrint('Non-critical: invites failed: $e');
      return const [];
    }
  }

  void _setAccess(AppUser user, _Access access) {
    final byId = {for (final venue in access.venues) venue.id: venue};
    final orderedIds = [
      ...user.assignedRestaurants.where(byId.containsKey),
      ...byId.keys.where((id) => !user.assignedRestaurants.contains(id)),
    ];
    final previousId = _selectedRestaurant?.id;
    _currentUser = _withRestaurants(user, orderedIds);
    _companies = List.unmodifiable(access.companies);
    _invites = List.unmodifiable(access.invites);
    _venues = List.unmodifiable([...access.venues]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));
    _selectedRestaurant = byId[previousId] ??
        (orderedIds.isEmpty ? null : byId[orderedIds.first]);
  }

  /// Local anotado en cada empresa, para no escribirlo de nuevo.
  final Map<String, String> _companyAccess = {};

  /// Anota en cada empresa el local donde el usuario tiene más permisos. Los
  /// ADMIN no lo necesitan.
  void _syncCompanyAccess() {
    final user = _currentUser;
    if (user == null) return;
    const ranking = [
      UserRole.owner,
      UserRole.restaurantManager,
      UserRole.employee,
    ];
    int rankOf(Restaurant venue) {
      final rank = ranking.indexOf(roleForRestaurant(venue.id) ?? user.role);
      return rank < 0 ? ranking.length : rank;
    }

    final best = <String, Restaurant>{};
    for (final venue in _venues) {
      final companyId = venue.companyId;
      if (companyId == null || isCompanyAdmin(companyId)) continue;
      final current = best[companyId];
      if (current == null || rankOf(venue) < rankOf(current)) {
        best[companyId] = venue;
      }
    }
    for (final MapEntry(key: companyId, value: venue) in best.entries) {
      if (_companyAccess[companyId] == venue.id) continue;
      _companyAccess[companyId] = venue.id;
      unawaited(_firestoreService
          .syncCompanyAccess(user.uid, venue)
          .catchError((Object e) {
        _companyAccess.remove(companyId);
        debugPrint('Non-critical: company access sync failed: $e');
      }));
    }
  }

  /// Tarea de fondo de los ADMIN: deja a mano los nombres de los locales, para
  /// que cada gerente pueda elegir a cuál mandar stock.
  void _syncCompanyVenues() {
    for (final company in _companies) {
      final venues = [
        for (final listed in _venues)
          // El elegido puede tener datos más nuevos que la lista.
          if (_venueById(listed.id) case final venue?
              when venue.companyId == company.id)
            CompanyVenue(
              id: venue.id,
              name: venue.name,
              currency: venue.currency,
              companyName: company.name,
            ),
      ];
      if (venues.isEmpty) continue;
      unawaited(_firestoreService
          .syncCompanyVenues(company.id, venues)
          .catchError((Object e) =>
              debugPrint('Non-critical: company venues sync failed: $e')));
    }
  }

  void _clearAccess() {
    _companyAccess.clear();
    _companies = const [];
    _invites = const [];
    _venues = const [];
    _selectedRestaurant = null;
  }

  AppUser _withRestaurants(AppUser user, List<String> ids) => AppUser(
        uid: user.uid,
        email: user.email,
        name: user.name,
        role: user.role,
        assignedRestaurants: ids,
      );

  /// Tarea de fondo: no debe bloquear el ingreso ni fallar sin conexión.
  void _syncAccess(Iterable<Restaurant> restaurants) {
    final user = _currentUser;
    if (user == null) return;
    for (final restaurant in restaurants) {
      unawaited(_firestoreService
          .syncRestaurantAccess(user, restaurant)
          .catchError((Object e) =>
              debugPrint('Non-critical: access sync failed: $e')));
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> syncAfterAuth(AppUser user) async {
    await _applySession(user);
    _error = null;
    _isLoading = false;
    notifyListeners();
  }

  Future<bool> checkEmailVerified() async {
    final verified = await _authService.reloadAndCheckEmailVerified();
    _isEmailVerified = verified;
    if (verified) await _applySession(_currentUser);
    notifyListeners();
    return verified;
  }

  Future<void> resendVerificationEmail() async {
    await _authService.sendEmailVerification();
  }

  Future<void> setSelectedRestaurant(Restaurant? restaurant) async {
    _selectedRestaurant = restaurant;
    notifyListeners();
    if (restaurant != null) _syncAccess([restaurant]);
  }

  Future<void> updateUserProfile(AppUser updatedUser) async {
    try {
      await _firestoreService.updateUser(updatedUser);
      _currentUser = updatedUser;
      notifyListeners();
    } catch (e) {
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'error_update_profile', {'error': '$e'}));
    }
  }

  /// Devuelve el rol efectivo del usuario actual en [restaurantId],
  /// priorizando roles globales (`admin`/`globalManager`), luego si es ADMIN
  /// de la empresa del local (también `admin`, pero solo ahí), luego el rol
  /// específico registrado en `restaurant.userRoles` / `ownerId`, y por último
  /// el rol global del perfil para compatibilidad con datos previos.
  UserRole? roleForRestaurant(String restaurantId) {
    final user = _currentUser;
    if (user == null) return null;

    if (user.role == UserRole.admin || user.role == UserRole.globalManager) {
      return user.role;
    }

    final venue = _venueById(restaurantId);
    if (isCompanyAdmin(venue?.companyId)) return UserRole.admin;
    return venue?.roleForUser(user.uid) ?? user.role;
  }

  Restaurant? _venueById(String id) {
    if (_selectedRestaurant?.id == id) return _selectedRestaurant;
    return _venues.where((venue) => venue.id == id).firstOrNull;
  }

  bool isCompanyAdmin(String? companyId) =>
      companyId != null && companyById(companyId) != null;

  /// La empresa, si el usuario es ADMIN; el resto no puede leerla.
  Company? companyById(String? id) =>
      _companies.where((company) => company.id == id).firstOrNull;

  /// Quien entra invitado trabaja en esa empresa; la propia es para quien
  /// empieza de cero o ya es dueño de locales sin empresa.
  bool get canCreateCompany =>
      _currentUser != null &&
      _companies.isEmpty &&
      (_venues.isEmpty || venuesWithoutCompany.isNotEmpty);

  /// Locales propios que entran a la empresa al crearla.
  List<Restaurant> get venuesWithoutCompany => [
        for (final venue in _venues)
          if (venue.companyId == null && venue.ownerId == _currentUser?.uid)
            venue,
      ];

  /// Los locales los crean los ADMIN, dentro de su empresa.
  bool get canCreateRestaurant => _companies.isNotEmpty;

  /// Locales a los que el usuario puede invitar gente.
  List<Restaurant> get invitableVenues => [
        for (final venue in _venues)
          if (venue.companyId != null && canManageRestaurant(venue.id)) venue,
      ];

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

  /// Precios, valor del stock y costo de mermas: solo quien administra el
  /// local. Las reglas de Firebase aplican el mismo criterio.
  bool get canSeeCosts => canManageRestaurant(_selectedRestaurant?.id ?? '');

  /// Permiso para cambiar roles, quitar gente, editar el local y eliminarlo.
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
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_no_permission_change_roles'));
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
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_change_role', {'error': '$e'}));
    }
  }

  /// Revoca el acceso de [userId] al local [restaurantId] sin borrar
  /// su cuenta ni su acceso a otros locales.
  Future<void> removeUserFromRestaurant(
      String userId, String restaurantId) async {
    if (!canManageStaff(restaurantId)) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_no_permission_revoke_users'));
    }
    if (_selectedRestaurant?.id == restaurantId &&
        _selectedRestaurant?.ownerId == userId) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_cannot_delete_owner'));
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
      throw Exception(AppStrings.translate(AppStrings.currentLocaleCode,
          'error_remove_user_venue', {'error': '$e'}));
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
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_no_permission_change_roles'));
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
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_change_role', {'error': '$e'}));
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
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_no_permission_delete_users'));
    }
    try {
      await _firestoreService.deleteUser(userId);
      notifyListeners();
    } catch (e) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_delete_user', {'error': '$e'}));
    }
  }

  Future<void> updateRestaurantDetails(Restaurant updated) async {
    if (!canManageStaff(updated.id)) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_no_permission_edit_venue'));
    }
    await _firestoreService.updateRestaurantDetails(updated);
    if (_selectedRestaurant?.id == updated.id) {
      _selectedRestaurant = updated;
      _syncCompanyVenues();
      notifyListeners();
    }
  }

  Future<void> deleteSelectedRestaurant() async {
    final restaurant = _selectedRestaurant;
    final user = _currentUser;
    if (restaurant == null || user == null) return;
    if (!canManageStaff(restaurant.id)) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_no_permission_delete_venue'));
    }

    await _firestoreService.deleteRestaurant(restaurant);

    final remainingIds =
        user.assignedRestaurants.where((id) => id != restaurant.id).toList();
    await _firestoreService.updateUser(_withRestaurants(user, remainingIds));
    _selectedRestaurant = null;
    await _applySession(_withRestaurants(user, remainingIds));
    notifyListeners();
  }

  Future<void> createCompany(String name) async {
    final user = _currentUser;
    if (user == null || !canCreateCompany) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_cannot_create_another_company'));
    }
    final venues = venuesWithoutCompany;
    final company = await _firestoreService.createCompany(name.trim(), user,
        venues: venues);
    _companies = [company];
    notifyListeners();
    if (venues.isNotEmpty) await refreshAccess();
  }

  /// Crea un local en [companyId] y lo deja seleccionado.
  Future<Restaurant> createVenue(
    String companyId, {
    required String name,
    required String address,
    String? phoneNumber,
    String? managerNotes,
  }) async {
    final user = _currentUser;
    if (user == null || !isCompanyAdmin(companyId)) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_no_permission_create_venues'));
    }
    final venue = Restaurant(
      id: const Uuid().v4(),
      name: name.trim(),
      address: address.trim(),
      phoneNumber: phoneNumber,
      managerNotes: managerNotes,
      companyId: companyId,
      ownerId: '',
      assignedUsers: const [],
      userRoles: const {},
      locationsInitialized: true,
    );
    await _firestoreService.createRestaurant(venue);
    _selectedRestaurant = venue;
    _setAccess(user, (
      companies: _companies,
      venues: [..._venues, venue],
      invites: _invites,
    ));
    _syncCompanyVenues();
    notifyListeners();
    return venue;
  }

  /// Invita a [email] a cada local de [roles] con su rol o, si [adminOf] no es
  /// null, a ser ADMIN de esa empresa. Devuelve las invitaciones creadas.
  Future<List<Invite>> invite(
    String email, {
    Map<String, UserRole> roles = const {},
    String? adminOf,
  }) async {
    final user = _currentUser;
    final normalized = Invite.normalizeEmail(email);
    if (user == null || normalized == null) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_invalid_email'));
    }
    Invite build(String companyId, UserRole role, [Restaurant? venue]) =>
        Invite(
          companyId: companyId,
          // Un gerente no puede leer la empresa: su invitación nombra al local.
          companyName: companyById(companyId)?.name ?? '',
          venueId: venue?.id,
          venueName: venue?.name,
          role: role,
          email: normalized,
          invitedBy: user.uid,
        );

    final List<Invite> invites;
    if (adminOf != null) {
      _rejectExisting(
          normalized, companyById(adminOf)?.admins, companyById(adminOf)?.name);
      invites = [build(adminOf, UserRole.admin)];
    } else {
      final venues = [
        for (final venue in invitableVenues)
          if (roles.containsKey(venue.id)) venue,
      ];
      if (venues.isEmpty) {
        throw Exception(AppStrings.translate(
            AppStrings.currentLocaleCode, 'error_missing_venue_choice'));
      }
      final teams =
          await Future.wait(venues.map(_firestoreService.getRestaurantMembers));
      for (final (index, venue) in venues.indexed) {
        _rejectExisting(
            normalized,
            [...teams[index], ...?companyById(venue.companyId)?.admins],
            venue.name);
      }
      invites = [
        for (final venue in venues)
          build(venue.companyId!, roles[venue.id]!, venue),
      ];
    }
    await _firestoreService.createInvites(invites);
    return invites;
  }

  void _rejectExisting(String email, List<AppUser>? people, String? place) {
    if (people?.any((user) => user.email?.toLowerCase() == email) ?? false) {
      throw AlreadyMemberException(place ?? '');
    }
  }

  /// Entra al local o a la empresa de [invite], que queda gastada.
  Future<void> acceptInvite(Invite invite) async {
    final user = _currentUser;
    if (user == null) return;
    final venueId = invite.venueId;
    final alreadyIn = isCompanyAdmin(invite.companyId) ||
        (venueId != null &&
            (_venueById(venueId)?.assignedUsers.contains(user.uid) ?? false));
    if (alreadyIn) {
      await _firestoreService.deleteInvite(invite);
    } else {
      await _firestoreService.acceptInvite(user, invite);
      // Al aceptar quedó anotado el local nuevo.
      _companyAccess.remove(invite.companyId);
    }
    await refreshAccess();
    final venue = venueId == null ? null : _venueById(venueId);
    if (venue != null) await setSelectedRestaurant(venue);
  }

  Future<void> declineInvite(Invite invite) async {
    await _firestoreService.deleteInvite(invite);
    _invites = [
      for (final other in _invites)
        if (other.id != invite.id) other,
    ];
    notifyListeners();
  }

  /// Quita a otro ADMIN de la empresa. Siempre queda al menos quien lo quita.
  Future<void> removeCompanyAdmin(String userId, String companyId) async {
    if (!isCompanyAdmin(companyId) || userId == _currentUser?.uid) {
      throw Exception(AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_no_permission_remove_admin'));
    }
    await _firestoreService.removeCompanyAdmin(userId, companyId);
    _companies = [
      for (final company in _companies)
        company.id != companyId
            ? company
            : Company(
                id: company.id,
                name: company.name,
                admins: [
                  for (final admin in company.admins)
                    if (admin.uid != userId) admin,
                ],
              ),
    ];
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
      _clearAccess();
      _error = null;
      notifyListeners();
    } catch (e) {
      _error = AppStrings.translate(
          AppStrings.currentLocaleCode, 'error_sign_out', {'error': '$e'});
      notifyListeners();
    }
  }
}
