import 'package:mi_despensa_app/models/data_models.dart';

abstract class AuthService {
  Future<AppUser?> getCurrentUser();
  Future<AppUser> signInWithEmailAndPassword(String email, String password);
  Future<AppUser> createUserWithEmailAndPassword(String email, String password,
      String name, UserRole role, List<String> assignedRestaurants);
  Future<void> signOut();
  Future<void> sendPasswordResetEmail(String email);
  bool get isCurrentUserEmailVerified;
  Future<void> sendEmailVerification();
  Future<bool> reloadAndCheckEmailVerified();
  Stream<AppUser?> get onAuthStateChanged;
}
