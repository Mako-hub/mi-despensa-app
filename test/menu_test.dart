import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/menu_models.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/menu_provider.dart';
import 'package:mi_despensa_app/services/menu_service.dart';
import 'package:mi_despensa_app/utils/menu_calculator.dart';

import 'services_and_providers_test.dart' show FakeFirestoreService;

class FakeMenuService implements MenuService {
  final recipes = <String, Recipe>{};
  final weeks = <String, Map<MenuSlot, MenuEntry>>{};
  final _changes = StreamController<void>.broadcast(sync: true);

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  @override
  Stream<List<Recipe>> watchRecipes(String restaurantId) =>
      _watch(() => recipes.values.toList());

  @override
  Stream<Map<MenuSlot, MenuEntry>> watchWeek(
          String restaurantId, DateTime weekStart) =>
      _watch(() => {...?weeks[MenuWeek.idOf(weekStart)]});

  @override
  Future<void> saveRecipe(Recipe recipe, String restaurantId) async {
    recipes[recipe.id] = recipe;
    _changes.add(null);
  }

  @override
  Future<void> deleteRecipe(String recipeId, String restaurantId) async {
    recipes.remove(recipeId);
    _changes.add(null);
  }

  @override
  Future<void> saveEntries(String restaurantId, DateTime weekStart,
      Map<MenuSlot, MenuEntry?> changes) async {
    final week = weeks.putIfAbsent(MenuWeek.idOf(weekStart), () => {});
    changes.forEach((slot, entry) {
      entry == null ? week.remove(slot) : week[slot] = entry;
    });
    _changes.add(null);
  }
}

final monday = DateTime(2026, 12, 21);
const monLunch = MenuSlot(0, Meal.lunch);
const monDinner = MenuSlot(0, Meal.dinner);
const thuLunch = MenuSlot(3, Meal.lunch);

InventoryItem item(
  String id, {
  double qty = 10,
  double? factor,
  DateTime? expiry,
  bool is86 = false,
  double? toBuy,
}) =>
    InventoryItem(
      id: id,
      productId: 'p-$id',
      productName: id,
      productUnit: 'kg',
      quantity: qty,
      inventoryUnit: 'kg',
      conversionFactorToProductUnit: factor,
      minimumStockLevel: 0,
      isOutOfService86: is86,
      expiryDate: expiry == null ? null : Timestamp.fromDate(expiry),
      onShoppingList: toBuy != null,
      quantityToBuy: toBuy,
      lastUpdated: Timestamp.now(),
    );

Recipe recipe(String id, Map<String, double> perCover) => Recipe(
      id: id,
      name: id,
      ingredients: [
        for (final e in perCover.entries)
          RecipeIngredient(
              itemId: e.key, name: e.key, quantityPerCover: e.value),
      ],
    );

WeekPlan plan(
  Map<MenuSlot, MenuEntry> entries,
  List<Recipe> recipes,
  List<InventoryItem> items, {
  DateTime? today,
}) =>
    MenuCalculator.plan(
      entries: entries,
      recipes: recipes,
      items: items,
      weekStart: monday,
      today: today ?? monday,
    );

void main() {
  group('MenuCalculator.plan', () {
    final stew = recipe('guiso', {'carne': 0.2});

    test('los cubiertos definen cuánto falta', () {
      WeekPlan withCovers(int covers) => plan(
          {monLunch: MenuEntry(recipeId: 'guiso', covers: covers)},
          [stew],
          [item('carne')]);

      expect(withCovers(50).services[monLunch]!.status, ServiceStatus.ok);
      expect(withCovers(50).shortages, isEmpty);
      expect(withCovers(80).shortages.single.quantity, closeTo(6, 1e-9));
    });

    test('el stock se consume en orden a lo largo de la semana', () {
      final result = plan({
        thuLunch: const MenuEntry(recipeId: 'guiso', covers: 40),
        monLunch: const MenuEntry(recipeId: 'guiso', covers: 40),
      }, [stew], [item('carne')]);

      expect(result.services[monLunch]!.status, ServiceStatus.ok);
      expect(result.services[thuLunch]!.status, ServiceStatus.missing);
      expect(result.shortages.single.quantity, closeTo(6, 1e-9));
    });

    test('los días pasados no consumen ni generan faltantes', () {
      final result = plan({
        monLunch: const MenuEntry(recipeId: 'guiso', covers: 500),
        thuLunch: const MenuEntry(recipeId: 'guiso', covers: 50),
      }, [stew], [item('carne')], today: DateTime(2026, 12, 23, 18));

      expect(result.services[monLunch]!.status, ServiceStatus.past);
      expect(result.services[thuLunch]!.status, ServiceStatus.ok);
      expect(result.shortages, isEmpty);
    });

    test('un ítem en 86 o vencido para esa fecha no cuenta como stock', () {
      final entries = {thuLunch: const MenuEntry(recipeId: 'guiso', covers: 10)};
      for (final unusable in [
        item('carne', is86: true),
        item('carne', expiry: DateTime(2026, 12, 23)),
      ]) {
        final result = plan(entries, [stew], [unusable]);
        expect(result.shortages.single.quantity, closeTo(2, 1e-9));
      }
    });

    test('marca lo que vence pronto y alcanza', () {
      final result = plan(
          {monLunch: const MenuEntry(recipeId: 'guiso', covers: 10)},
          [stew],
          [item('carne', expiry: DateTime(2026, 12, 23))]);
      expect(result.services[monLunch]!.status, ServiceStatus.expiring);
      expect(result.services[monLunch]!.expiringItem, 'carne');
    });

    test('receta o insumo eliminados quedan como faltantes visibles', () {
      final result = plan({
        monLunch: const MenuEntry(recipeId: 'borrada', covers: 10),
        monDinner: const MenuEntry(recipeId: 'guiso', covers: 10),
      }, [stew], []);
      expect(result.services[monLunch]!.status, ServiceStatus.missing);
      expect(result.services[monLunch]!.recipe, isNull);
      expect(result.shortages.single.item, isNull);
      expect(result.shortages.single.name, 'carne');
    });
  });

  group('MenuCalculator.suggest', () {
    test('respeta lo planificado, evita el pasado y alterna recetas', () {
      final suggested = MenuCalculator.suggest(
        entries: {thuLunch: const MenuEntry(recipeId: 'a', covers: 10)},
        recipes: [recipe('a', {'x': 0.01}), recipe('b', {'y': 0.01})],
        items: [item('x'), item('y', expiry: DateTime(2026, 12, 30))],
        weekStart: monday,
        today: DateTime(2026, 12, 24),
        covers: 10,
      );
      expect(suggested.keys, isNot(contains(monLunch)));
      expect(suggested.keys, isNot(contains(thuLunch)));
      expect(suggested, hasLength(7));
      expect(suggested[const MenuSlot(3, Meal.dinner)]!.recipeId, 'b');
    });

    test('deja para el final las recetas sin stock', () {
      final suggested = MenuCalculator.suggest(
        entries: const {},
        recipes: [recipe('sinStock', {'z': 1}), recipe('ok', {'x': 0.001})],
        items: [item('x')],
        weekStart: monday,
        today: monday,
        covers: 10,
      );
      expect(suggested.values.map((e) => e.recipeId).toSet(), {'ok'});
    });
  });

  test('purchaseQuantity convierte a cajas enteras o a dos decimales', () {
    expect(MenuCalculator.purchaseQuantity(item('a', factor: 12), 13), 2);
    expect(MenuCalculator.purchaseQuantity(item('a', factor: 12), 24), 2);
    expect(MenuCalculator.purchaseQuantity(item('a'), 6.0000000001), 6);
    expect(MenuCalculator.purchaseQuantity(item('a'), 1.234), 1.24);
  });

  test('enviar faltantes no duplica el pedido ni toca el stock', () async {
    final firestore = FakeFirestoreService();
    final inventory = InventoryManagementProvider(firestore);
    addTearDown(inventory.dispose);
    for (final i in [item('a', qty: 3), item('b', toBuy: 20)]) {
      await inventory.addInventoryItem(i, 'r1');
    }
    List<IngredientShortage> shortages() => [
          for (final i in inventory.inventoryItems)
            IngredientShortage(
                itemId: i.id, name: i.id, item: i, quantity: 5),
          const IngredientShortage(
              itemId: 'x', name: 'x', item: null, quantity: 1),
        ];

    expect(await inventory.addShortagesToShoppingList('r1', shortages()), 2);
    await inventory.addShortagesToShoppingList('r1', shortages());

    final saved = firestore.inventory['r1']!;
    expect(saved['a']!.quantityToBuy, 5);
    expect(saved['a']!.onShoppingList, isTrue);
    expect(saved['a']!.quantity, 3);
    expect(saved['b']!.quantityToBuy, 20);
  });

  test('recetas y semanas conservan sus datos al serializar', () {
    final original = recipe('guiso', {'carne': 0.2});
    final copy = Recipe.fromMap(original.toMap(), 'guiso');
    expect(copy.name, 'guiso');
    expect(copy.ingredients.single.quantityPerCover, 0.2);
    expect(MenuWeek.idOf(MenuWeek.startOf(DateTime(2027, 1, 3, 23))),
        '2026-12-28');
    expect(MenuSlot.week, hasLength(14));
    for (final slot in MenuSlot.week) {
      expect(MenuSlot.fromKey(slot.key), slot);
    }
    expect(MenuSlot.fromKey('otro'), isNull);
  });

  test('MenuProvider guarda por semana y permite quitar un servicio', () async {
    final service = FakeMenuService();
    final menu = MenuProvider(service, 'r1', now: () => monday);
    addTearDown(menu.dispose);
    await pumpEventQueue();
    await menu.saveRecipe(recipe('a', {'x': 1}));
    await menu.setEntry(monLunch, const MenuEntry(recipeId: 'a', covers: 30));
    expect(menu.entries[monLunch]!.covers, 30);

    menu.moveWeek(1);
    expect(menu.isLoading, isTrue);
    await pumpEventQueue();
    expect(menu.entries, isEmpty);
    expect(menu.isCurrentWeek, isFalse);
    expect(await menu.suggestWeek([item('x', qty: 999)], 10), 14);

    menu.showCurrentWeek();
    await pumpEventQueue();
    expect(menu.entries, hasLength(1));
    await menu.setEntry(monLunch, null);
    expect(menu.entries, isEmpty);
  });
}
