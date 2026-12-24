import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/menu_models.dart';

enum ServiceStatus { past, ok, expiring, missing }

class IngredientShortage {
  final String itemId;
  final String name;

  /// Null si el insumo ya no existe en el inventario.
  final InventoryItem? item;

  /// Faltante en unidad de inventario.
  final double quantity;

  const IngredientShortage({
    required this.itemId,
    required this.name,
    required this.item,
    required this.quantity,
  });
}

class ServicePlan {
  final MenuEntry entry;

  /// Null si la receta fue eliminada.
  final Recipe? recipe;
  final ServiceStatus status;
  final List<IngredientShortage> shortages;
  final String? expiringItem;

  const ServicePlan({
    required this.entry,
    required this.recipe,
    required this.status,
    this.shortages = const [],
    this.expiringItem,
  });
}

class WeekPlan {
  final Map<MenuSlot, ServicePlan> services;

  /// Faltante total de la semana, sumado por insumo.
  final List<IngredientShortage> shortages;

  const WeekPlan({required this.services, required this.shortages});
}

class MenuCalculator {
  const MenuCalculator._();

  static const int expiringSoonDays = 5;
  static const double _epsilon = 1e-6;

  /// Descuenta el stock servicio por servicio, en orden, para saber en cuál
  /// deja de alcanzar. Los días pasados no consumen: ese stock ya se usó.
  static WeekPlan plan({
    required Map<MenuSlot, MenuEntry> entries,
    required List<Recipe> recipes,
    required List<InventoryItem> items,
    required DateTime weekStart,
    required DateTime today,
  }) {
    final recipesById = {for (final r in recipes) r.id: r};
    final itemsById = {for (final i in items) i.id: i};
    final remaining = {
      for (final i in items) i.id: i.isOutOfService86 ? 0.0 : i.quantity,
    };
    final totals = <String, IngredientShortage>{};
    final services = <MenuSlot, ServicePlan>{};

    for (final slot in entries.keys.toList()..sort()) {
      final entry = entries[slot]!;
      final recipe = recipesById[entry.recipeId];
      final date = MenuWeek.addDays(weekStart, slot.day);
      if (_dayNumber(date) < _dayNumber(today)) {
        services[slot] = ServicePlan(
            entry: entry, recipe: recipe, status: ServiceStatus.past);
        continue;
      }

      final shortages = <IngredientShortage>[];
      String? expiringItem;
      for (final ingredient in recipe?.ingredients ?? const []) {
        final item = itemsById[ingredient.itemId];
        final needed = ingredient.quantityPerCover * entry.covers;
        final expiry = item?.expiryDate?.toDate();
        final usable = expiry == null || _dayNumber(expiry) >= _dayNumber(date);
        final available = usable ? (remaining[ingredient.itemId] ?? 0.0) : 0.0;
        final used = needed < available ? needed : available;
        if (used > 0) {
          remaining[ingredient.itemId] = available - used;
          if (expiry != null &&
              _dayNumber(expiry) - _dayNumber(today) <= expiringSoonDays) {
            expiringItem ??= item!.productName;
          }
        }

        final missing = needed - used;
        if (missing <= _epsilon) continue;
        final name = item?.productName ?? ingredient.name;
        IngredientShortage shortage(double quantity) => IngredientShortage(
            itemId: ingredient.itemId,
            name: name,
            item: item,
            quantity: quantity);
        shortages.add(shortage(missing));
        totals[ingredient.itemId] =
            shortage((totals[ingredient.itemId]?.quantity ?? 0) + missing);
      }

      services[slot] = ServicePlan(
        entry: entry,
        recipe: recipe,
        status: recipe == null || shortages.isNotEmpty
            ? ServiceStatus.missing
            : expiringItem != null
                ? ServiceStatus.expiring
                : ServiceStatus.ok,
        shortages: shortages,
        expiringItem: expiringItem,
      );
    }

    return WeekPlan(services: services, shortages: totals.values.toList());
  }

  /// Completa los servicios vacíos que quedan de la semana. Prefiere recetas
  /// con stock, luego las menos repetidas y luego las que aprovechan insumos
  /// por vencer.
  static Map<MenuSlot, MenuEntry> suggest({
    required Map<MenuSlot, MenuEntry> entries,
    required List<Recipe> recipes,
    required List<InventoryItem> items,
    required DateTime weekStart,
    required DateTime today,
    required int covers,
  }) {
    if (recipes.isEmpty) return const {};
    final suggested = <MenuSlot, MenuEntry>{};

    for (final slot in MenuSlot.week) {
      final date = MenuWeek.addDays(weekStart, slot.day);
      if (entries.containsKey(slot) || _dayNumber(date) < _dayNumber(today)) {
        continue;
      }
      final current = {...entries, ...suggested};
      List<int> rank(Recipe recipe) {
        final status = plan(
          entries: {
            ...current,
            slot: MenuEntry(recipeId: recipe.id, covers: covers),
          },
          recipes: recipes,
          items: items,
          weekStart: weekStart,
          today: today,
        ).services[slot]!.status;
        return [
          status == ServiceStatus.missing ? 1 : 0,
          current.values.where((e) => e.recipeId == recipe.id).length,
          status == ServiceStatus.expiring ? 0 : 1,
        ];
      }

      var best = recipes.first;
      var bestRank = rank(best);
      for (final recipe in recipes.skip(1)) {
        final candidate = rank(recipe);
        if (_isLower(candidate, bestRank)) {
          best = recipe;
          bestRank = candidate;
        }
      }
      suggested[slot] = MenuEntry(recipeId: best.id, covers: covers);
    }
    return suggested;
  }

  /// Convierte un faltante a la unidad en que se compra. Las cajas o bultos se
  /// piden enteros; el resto se redondea hacia arriba a dos decimales.
  static double purchaseQuantity(InventoryItem item, double missing) {
    final factor = item.conversionFactorToProductUnit ?? 1;
    if (factor > 1) return (missing / factor - _epsilon).ceilToDouble();
    final units = factor > 0 ? missing / factor : missing;
    return ((units - _epsilon) * 100).ceilToDouble() / 100;
  }

  static bool _isLower(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return a[i] < b[i];
    }
    return false;
  }

  static int _dayNumber(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
}
