import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/auth_service.dart';

class FirebaseAuthService implements AuthService {
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<AppUser?> _loadOrRecoverUserDoc(User user,
      {bool retryIfMissing = false}) async {
    final userRef = _firestore.collection('users').doc(user.uid);
    DocumentSnapshot userDoc = await userRef.get();

    // Evita condición de carrera cuando createUserWithEmailAndPassword dispara
    // authStateChanges() milisegundos antes de terminar el set() en Firestore.
    if (!userDoc.exists && retryIfMissing) {
      for (var attempt = 0; attempt < 5 && !userDoc.exists; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        userDoc = await userRef.get();
      }
    }

    if (userDoc.exists) {
      return AppUser.fromMap(
          userDoc.data() as Map<String, dynamic>, user.uid);
    }

    // Si existe la cuenta en Auth pero su perfil en Firestore fue borrado o
    // falló la creación previa, reconstruimos un perfil base seguro.
    final recovered = AppUser(
      uid: user.uid,
      email: user.email,
      name: user.displayName,
      role: UserRole.viewer,
      assignedRestaurants: [],
    );
    try {
      await userRef.set(recovered.toMap());
    } catch (e) {
      debugPrint('Could not auto-create user doc: $e');
    }
    return recovered;
  }

  @override
  Future<AppUser?> getCurrentUser() async {
    final User? user = _firebaseAuth.currentUser;
    if (user == null) return null;
    return _loadOrRecoverUserDoc(user);
  }

  @override
  Future<AppUser> signInWithEmailAndPassword(
      String email, String password) async {
    try {
      final UserCredential result =
          await _firebaseAuth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      await result.user!.reload();
      final refreshed = _firebaseAuth.currentUser ?? result.user!;
      final appUser = await _loadOrRecoverUserDoc(refreshed);
      if (appUser == null) {
        throw Exception('No se pudo cargar el perfil de usuario.');
      }
      return appUser;
    } on FirebaseAuthException {
      rethrow;
    } catch (e) {
      throw Exception('Error al iniciar sesión: $e');
    }
  }

  @override
  Future<AppUser> createUserWithEmailAndPassword(String email, String password,
      String name, UserRole role, List<String> assignedRestaurants) async {
    try {
      final UserCredential result =
          await _firebaseAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      final firebaseUser = result.user!;
      if (name.trim().isNotEmpty) {
        await firebaseUser.updateDisplayName(name.trim());
      }

      final AppUser newUser = AppUser(
        uid: firebaseUser.uid,
        email: email,
        name: name.trim(),
        role: role,
        assignedRestaurants: assignedRestaurants,
      );

      await _firestore
          .collection('users')
          .doc(firebaseUser.uid)
          .set(newUser.toMap());

      try {
        await firebaseUser.sendEmailVerification();
      } catch (e) {
        debugPrint('Non-critical: failed to send verification email: $e');
      }

      return newUser;
    } on FirebaseAuthException {
      rethrow;
    } catch (e) {
      throw Exception('No se pudo crear la cuenta: $e');
    }
  }

  @override
  bool get isCurrentUserEmailVerified =>
      _firebaseAuth.currentUser?.emailVerified ?? false;

  @override
  Future<void> sendEmailVerification() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw Exception('No hay una sesión activa.');
    }
    await user.sendEmailVerification();
  }

  @override
  Future<bool> reloadAndCheckEmailVerified() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return false;
    await user.reload();
    return _firebaseAuth.currentUser?.emailVerified ?? false;
  }

  @override
  Future<void> signOut() async {
    await _firebaseAuth.signOut();
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _firebaseAuth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException {
      rethrow;
    }
  }

  @override
  Stream<AppUser?> get onAuthStateChanged {
    return _firebaseAuth.authStateChanges().asyncMap((User? user) async {
      if (user == null) return null;
      return _loadOrRecoverUserDoc(user, retryIfMissing: true);
    });
  }
}
