import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mi_despensa_app/models/menu_models.dart';
import 'package:mi_despensa_app/services/menu_service.dart';

class FirebaseMenuService implements MenuService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _collection(
          String restaurantId, String name) =>
      _firestore.collection('restaurants').doc(restaurantId).collection(name);

  @override
  Stream<List<Recipe>> watchRecipes(String restaurantId) =>
      _collection(restaurantId, 'recipes')
          .orderBy('name')
          .snapshots()
          .map((s) => [for (final d in s.docs) Recipe.fromMap(d.data(), d.id)]);

  @override
  Future<void> saveRecipe(Recipe recipe, String restaurantId) =>
      _collection(restaurantId, 'recipes').doc(recipe.id).set(recipe.toMap());

  @override
  Future<void> deleteRecipe(String recipeId, String restaurantId) =>
      _collection(restaurantId, 'recipes').doc(recipeId).delete();

  @override
  Stream<Map<MenuSlot, MenuEntry>> watchWeek(
      String restaurantId, DateTime weekStart) {
    return _collection(restaurantId, 'weeklyMenus')
        .doc(MenuWeek.idOf(weekStart))
        .snapshots()
        .map((doc) {
      final raw = doc.data()?['entries'] as Map? ?? const {};
      return {
        for (final e in raw.entries)
          if (MenuSlot.fromKey(e.key as String) case final slot?)
            slot: MenuEntry.fromMap(Map<String, dynamic>.from(e.value as Map)),
      };
    });
  }

  @override
  Future<void> saveEntries(String restaurantId, DateTime weekStart,
      Map<MenuSlot, MenuEntry?> changes) {
    // merge: dos personas pueden planificar servicios distintos a la vez.
    return _collection(restaurantId, 'weeklyMenus')
        .doc(MenuWeek.idOf(weekStart))
        .set({
      'entries': {
        for (final e in changes.entries)
          e.key.key: e.value?.toMap() ?? FieldValue.delete(),
      },
    }, SetOptions(merge: true));
  }
}
