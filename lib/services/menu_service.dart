import 'package:mi_despensa_app/models/menu_models.dart';

abstract class MenuService {
  Stream<List<Recipe>> watchRecipes(String restaurantId);
  Future<void> saveRecipe(Recipe recipe, String restaurantId);
  Future<void> deleteRecipe(String recipeId, String restaurantId);

  Stream<Map<MenuSlot, MenuEntry>> watchWeek(
      String restaurantId, DateTime weekStart);

  /// Guarda solo los servicios indicados; un valor null quita el servicio.
  Future<void> saveEntries(String restaurantId, DateTime weekStart,
      Map<MenuSlot, MenuEntry?> changes);
}
