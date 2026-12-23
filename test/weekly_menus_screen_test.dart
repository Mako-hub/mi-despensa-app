import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/menu_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/screens/menus/weekly_menus_screen.dart';
import 'package:mi_despensa_app/services/menu_service.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'menu_test.dart' show FakeMenuService, item, monday, recipe;
import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

void main() {
  late FakeFirestoreService firestore;
  late FakeMenuService menus;

  Future<void> pumpScreen(WidgetTester tester,
      {UserRole role = UserRole.restaurantManager,
      Size size = const Size(1300, 1200)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = FakeAuthService();
    final config = AppConfigProvider(auth, firestore);
    final inventory = InventoryManagementProvider(firestore);
    firestore.restaurants['r1'] = Restaurant(
      id: 'r1',
      name: 'R1',
      address: 'A',
      ownerId: 'o',
      assignedUsers: ['o', 'u'],
      userRoles: {'u': role.toString()},
      joinCode: 'AAAA1111',
    );
    await config.syncAfterAuth(
        AppUser(uid: 'u', role: UserRole.viewer, assignedRestaurants: ['r1']));
    await inventory.addInventoryItem(item('Lomo', qty: 2), 'r1');

    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<MenuService>.value(value: menus),
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider.value(value: inventory),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ],
      child: MaterialApp(home: WeeklyMenusScreen(now: () => monday)),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_language': 'es'});
    await initializeDateFormatting();
    firestore = FakeFirestoreService();
    menus = FakeMenuService();
  });

  testWidgets('crea una receta desde la pantalla vacía', (tester) async {
    await pumpScreen(tester);
    expect(find.text('Todavía no hay recetas'), findsOneWidget);

    await tester.tap(find.text('Nueva receta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(find.textContaining('Completa el nombre'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Lomo al horno');
    await tester.tap(find.byType(DropdownMenu<InventoryItem>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lomo').last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'kg por cubierto'), '0,2');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    final saved = menus.recipes.values.single;
    expect(saved.name, 'Lomo al horno');
    expect(saved.ingredients.single.quantityPerCover, 0.2);
  });

  testWidgets('planifica un servicio y envía el faltante real a Compras',
      (tester) async {
    menus.recipes['Asado'] = recipe('Asado', {'Lomo': 0.2});
    await pumpScreen(tester);

    await tester.tap(find.byKey(const ValueKey('d0_lunch')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '50');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Faltan: Lomo 8 kg'), findsOneWidget);

    await tester.tap(find.text('Enviar faltantes a Compras'));
    await tester.pumpAndSettle();

    final lomo = firestore.inventory['r1']!['Lomo']!;
    expect(lomo.onShoppingList, isTrue);
    expect(lomo.quantityToBuy, 8);
    expect(lomo.quantity, 2);
    expect(find.text('1 producto agregado a Compras.'), findsOneWidget);
  });

  testWidgets('un observador ve el plan pero no puede cambiarlo',
      (tester) async {
    menus.recipes['Asado'] = recipe('Asado', {'Lomo': 0.2});
    menus.weeks['2026-12-21'] = {
      const MenuSlot(0, Meal.lunch):
          const MenuEntry(recipeId: 'Asado', covers: 50),
    };
    await pumpScreen(tester, role: UserRole.viewer);

    expect(find.text('Asado'), findsOneWidget);
    expect(find.text('Recetas'), findsNothing);
    expect(find.text('Sugerir semana'), findsNothing);
    expect(find.text('Enviar faltantes a Compras'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('d0_lunch')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('entra en la ventana de escritorio más angosta sin desbordes', (tester) async {
    menus.recipes['Asado'] = recipe('Asado', {'Lomo': 0.2});
    await pumpScreen(tester, size: const Size(832, 900));
    await tester.tap(find.text('Sugerir semana'));
    await tester.pumpAndSettle();
    expect(find.text('14 servicios completados.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
