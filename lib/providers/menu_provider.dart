import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/menu_models.dart';
import 'package:mi_despensa_app/services/menu_service.dart';
import 'package:mi_despensa_app/utils/menu_calculator.dart';

/// Recetas y plan semanal de un local. Vive mientras la pantalla está abierta.
class MenuProvider with ChangeNotifier {
  final MenuService _service;
  final String restaurantId;
  final DateTime Function() _now;

  StreamSubscription<List<Recipe>>? _recipesSubscription;
  StreamSubscription<Map<MenuSlot, MenuEntry>>? _weekSubscription;

  late DateTime _weekStart = MenuWeek.startOf(_now());
  List<Recipe>? _recipes;
  Map<MenuSlot, MenuEntry>? _entries;
  Object? _error;

  MenuProvider(this._service, this.restaurantId,
      {DateTime Function() now = DateTime.now})
      : _now = now {
    _recipesSubscription = _service.watchRecipes(restaurantId).listen(
      (recipes) {
        _recipes = recipes;
        notifyListeners();
      },
      onError: _onError,
    );
    _watchWeek();
  }

  DateTime get weekStart => _weekStart;
  bool get isCurrentWeek => _weekStart == MenuWeek.startOf(_now());
  bool get isLoading => _recipes == null || _entries == null;
  Object? get error => _error;
  List<Recipe> get recipes => List.unmodifiable(_recipes ?? const []);
  Map<MenuSlot, MenuEntry> get entries =>
      Map.unmodifiable(_entries ?? const {});

  bool isPast(MenuSlot slot) {
    final now = _now();
    return MenuWeek.addDays(_weekStart, slot.day)
        .isBefore(DateTime(now.year, now.month, now.day));
  }

  WeekPlan planFor(List<InventoryItem> items) => MenuCalculator.plan(
        entries: entries,
        recipes: recipes,
        items: items,
        weekStart: _weekStart,
        today: _now(),
      );

  /// [offset] en semanas respecto de la que se está viendo.
  void moveWeek(int offset) =>
      _showWeek(MenuWeek.addDays(_weekStart, offset * MenuSlot.daysPerWeek));

  void showCurrentWeek() => _showWeek(MenuWeek.startOf(_now()));

  void _showWeek(DateTime weekStart) {
    if (weekStart == _weekStart) return;
    _weekStart = weekStart;
    _entries = null;
    _watchWeek();
    notifyListeners();
  }

  void _watchWeek() {
    _weekSubscription?.cancel();
    _weekSubscription = _service.watchWeek(restaurantId, _weekStart).listen(
      (entries) {
        _entries = entries;
        notifyListeners();
      },
      onError: _onError,
    );
  }

  void _onError(Object error) {
    _error = error;
    notifyListeners();
  }

  Future<void> saveRecipe(Recipe recipe) =>
      _service.saveRecipe(recipe, restaurantId);

  Future<void> deleteRecipe(String recipeId) =>
      _service.deleteRecipe(recipeId, restaurantId);

  /// Un [entry] null deja el servicio sin planificar.
  Future<void> setEntry(MenuSlot slot, MenuEntry? entry) =>
      _service.saveEntries(restaurantId, _weekStart, {slot: entry});

  /// Devuelve cuántos servicios vacíos completó.
  Future<int> suggestWeek(List<InventoryItem> items, int covers) async {
    final suggested = MenuCalculator.suggest(
      entries: entries,
      recipes: recipes,
      items: items,
      weekStart: _weekStart,
      today: _now(),
      covers: covers,
    );
    if (suggested.isNotEmpty) {
      await _service.saveEntries(restaurantId, _weekStart, suggested);
    }
    return suggested.length;
  }

  @override
  void dispose() {
    _recipesSubscription?.cancel();
    _weekSubscription?.cancel();
    super.dispose();
  }
}
