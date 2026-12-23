/// Turnos planificables por día.
enum Meal { lunch, dinner }

/// Un servicio de la semana: día (0 = lunes) y turno.
class MenuSlot implements Comparable<MenuSlot> {
  static const int daysPerWeek = 7;

  final int day;
  final Meal meal;

  const MenuSlot(this.day, this.meal);

  static final List<MenuSlot> week = List.unmodifiable([
    for (var day = 0; day < daysPerWeek; day++)
      for (final meal in Meal.values) MenuSlot(day, meal),
  ]);

  String get key => 'd${day}_${meal.name}';

  static MenuSlot? fromKey(String key) {
    for (final slot in week) {
      if (slot.key == key) return slot;
    }
    return null;
  }

  @override
  int compareTo(MenuSlot other) =>
      day != other.day ? day - other.day : meal.index - other.meal.index;

  @override
  bool operator ==(Object other) =>
      other is MenuSlot && other.day == day && other.meal == meal;

  @override
  int get hashCode => Object.hash(day, meal);
}

class RecipeIngredient {
  final String itemId;

  /// Copia del nombre, para mostrarlo si el insumo se borra del inventario.
  final String name;

  /// En la unidad de inventario del insumo.
  final double quantityPerCover;

  const RecipeIngredient({
    required this.itemId,
    required this.name,
    required this.quantityPerCover,
  });

  Map<String, dynamic> toMap() => {
        'itemId': itemId,
        'name': name,
        'quantityPerCover': quantityPerCover,
      };

  static RecipeIngredient fromMap(Map<String, dynamic> map) => RecipeIngredient(
        itemId: map['itemId'] ?? '',
        name: map['name'] ?? '',
        quantityPerCover: (map['quantityPerCover'] as num?)?.toDouble() ?? 0,
      );
}

class Recipe {
  final String id;
  final String name;
  final List<RecipeIngredient> ingredients;

  const Recipe({
    required this.id,
    required this.name,
    required this.ingredients,
  });

  Map<String, dynamic> toMap() => {
        'name': name,
        'ingredients': [for (final i in ingredients) i.toMap()],
      };

  static Recipe fromMap(Map<String, dynamic> map, String id) => Recipe(
        id: id,
        name: map['name'] ?? '',
        ingredients: [
          for (final raw in (map['ingredients'] as List? ?? const []))
            RecipeIngredient.fromMap(Map<String, dynamic>.from(raw as Map)),
        ],
      );
}

class MenuEntry {
  final String recipeId;
  final int covers;

  const MenuEntry({required this.recipeId, required this.covers});

  Map<String, dynamic> toMap() => {'recipeId': recipeId, 'covers': covers};

  static MenuEntry fromMap(Map<String, dynamic> map) => MenuEntry(
        recipeId: map['recipeId'] ?? '',
        covers: (map['covers'] as num?)?.toInt() ?? 0,
      );
}

/// Fechas de la semana. Se opera con día calendario para que los cambios de
/// horario no corran la fecha.
class MenuWeek {
  const MenuWeek._();

  static DateTime startOf(DateTime date) =>
      DateTime(date.year, date.month, date.day - (date.weekday - 1));

  static DateTime addDays(DateTime date, int days) =>
      DateTime(date.year, date.month, date.day + days);

  static String idOf(DateTime weekStart) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${weekStart.year}-${two(weekStart.month)}-${two(weekStart.day)}';
  }
}
