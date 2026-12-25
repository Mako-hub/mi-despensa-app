import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/screens/inventory/shopping_list_screen.dart';
import 'package:mi_despensa_app/screens/web/web_purchases_screen.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inventory_query_test.dart' show stockItem;
import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

/// Pedido con precio guardado por unidad de inventario.
InventoryItem order(String name,
        {double? buy, double? price, double? factor, String? supplier}) =>
    InventoryItem.fromMap({
      ...stockItem(name, supplier: supplier).toMap(),
      'onShoppingList': true,
      'quantityToBuy': buy,
      'lastPurchasePrice': price,
      'conversionFactorToProductUnit': factor,
    }, name);

void main() {
  final mar =
      Supplier(id: 's1', name: 'Mar SA', phone: '555', restaurantId: 'r1');
  final bodega = Supplier(id: 's2', name: 'bodega', restaurantId: 'r1');

  group('pedidos', () {
    test('el costo y la unidad tienen en cuenta el bulto', () {
      final wine = order('Vino', buy: 3, price: 10, factor: 12);
      expect(purchaseUnit(wine), '× 12 kg');
      expect(purchaseCost(wine), 360);
      expect(purchaseUnit(order('Arroz')), 'kg');
      expect(purchaseCost(order('Arroz', buy: 2)), isNull);
    });

    test('agrupa por proveedor y deja al final lo que no tiene', () {
      final groups = PurchaseGroup.bySupplier([
        order('Sal', buy: 1),
        order('Salmón', buy: 2, price: 5, supplier: 's1'),
        order('Atún', supplier: 's1'),
        order('Vino', buy: 1, supplier: 's2'),
        order('Pan', buy: 1, supplier: 'borrado'),
      ], [
        mar,
        bodega
      ]);
      expect([for (final g in groups) g.supplier?.name],
          ['bodega', 'Mar SA', null]);
      expect([for (final i in groups[1].items) i.id], ['Atún', 'Salmón']);
      expect(groups[1].cost, 10);
      expect(groups[1].hasUnpriced, isFalse);
      expect(groups[1].receivable, hasLength(1));
      expect(groups[2].items, hasLength(2));
      expect(groups[2].hasUnpriced, isTrue);
    });
  });

  group('pantalla', () {
    late FakeFirestoreService firestore;
    late InventoryManagementProvider provider;

    InventoryItem stored(String id) => firestore.inventory['r1']![id]!;
    Finder inRow(String id, Finder finder) =>
        find.descendant(of: find.byKey(ValueKey(id)), matching: finder);

    Future<void> pumpScreen(
      WidgetTester tester, {
      UserRole role = UserRole.restaurantManager,
      Size size = const Size(1300, 900),
      List<InventoryItem>? items,
      Widget home = const WebPurchasesScreen(restaurantId: 'r1'),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final config = AppConfigProvider(FakeAuthService(), firestore);
      final inventory = provider = InventoryManagementProvider(firestore);
      firestore.restaurants['r1'] = Restaurant(
        id: 'r1',
        name: 'R1',
        address: 'A',
        ownerId: 'o',
        assignedUsers: ['o', 'u'],
        userRoles: {'u': role.toString()},
      );
      await config.syncAfterAuth(AppUser(
          uid: 'u', role: UserRole.viewer, assignedRestaurants: ['r1']));
      await inventory.saveSupplier(mar);
      for (final item in items ??
          [
            order('Salmón', buy: 2, price: 5, supplier: 's1'),
            order('Vino', buy: 3, price: 10, factor: 12),
            order('Sal'),
            stockItem('No pedido'),
          ]) {
        await inventory.addInventoryItem(item, 'r1');
      }
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: config),
          ChangeNotifierProvider.value(value: inventory),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ],
        child: MaterialApp(home: home),
      ));
      await tester.pumpAndSettle();
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({'app_language': 'es'});
      await initializeDateFormatting();
      firestore = FakeFirestoreService();
    });

    testWidgets('muestra un pedido por proveedor con su costo', (tester) async {
      await pumpScreen(tester);
      expect(find.text('Mar SA'), findsOneWidget);
      expect(find.text('555'), findsOneWidget);
      expect(find.text('Sin proveedor asignado'), findsOneWidget);
      expect(find.text('3 productos · Estimado: \$370'), findsOneWidget);
      expect(find.text('No pedido'), findsNothing);

      await tester.tap(find.text('Lista única'));
      await tester.pumpAndSettle();
      expect(find.text('Mar SA'), findsNothing);
      expect(find.text('Salmón'), findsOneWidget);
    });

    testWidgets('cambia la cantidad y quita de la lista', (tester) async {
      await pumpScreen(tester);
      await tester.tap(inRow('Salmón', find.byIcon(Icons.add_rounded)));
      await tester.pumpAndSettle();
      expect(stored('Salmón').quantityToBuy, 3);
      expect(stored('Salmón').quantity, 10);

      await tester.tap(inRow('Sal', find.text('0 kg').last));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1,5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(stored('Sal').quantityToBuy, 1.5);

      await tester.tap(inRow('Sal', find.byIcon(Icons.close_rounded)));
      await tester.pumpAndSettle();
      expect(stored('Sal').onShoppingList, isFalse);
      expect(find.text('Sal'), findsNothing);
    });

    testWidgets('recibir por bulto con el precio sugerido no altera el costo',
        (tester) async {
      await pumpScreen(tester);
      await tester.tap(inRow('Vino', find.text('Recibir')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '120'), findsOneWidget);
      await tester.tap(find.text('Ingresar stock'));
      await tester.pumpAndSettle();
      expect(stored('Vino').quantity, 46);
      expect(stored('Vino').lastPurchasePrice, 10);
      expect(stored('Vino').onShoppingList, isFalse);
      expect(find.text('Ingreso registrado para Vino.'), findsOneWidget);
    });

    testWidgets('recibe solo el pedido de un proveedor', (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.text('Recibir sin pedido').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(stored('Salmón').quantity, 12);
      expect(stored('Vino').quantity, 10);
      expect(stored('Vino').onShoppingList, isTrue);
      // La tarjeta ya no está, pero el aviso sale igual.
      expect(find.text('Mar SA'), findsNothing);
      expect(
          find.text('¡Compra registrada y stock actualizado!'), findsOneWidget);
    });

    testWidgets('no suma dos veces lo que otra persona ya recibió',
        (tester) async {
      await pumpScreen(tester);
      Future<void> receivedElsewhere(String id) async {
        await firestore.patchInventoryItem(
            id, 'r1', {'onShoppingList': false, 'quantity': 99.0});
        await provider.loadInventoryItems('r1');
        await tester.pumpAndSettle();
      }

      await tester.tap(inRow('Vino', find.text('Recibir')));
      await tester.pumpAndSettle();
      await receivedElsewhere('Vino');
      await tester.tap(find.text('Ingresar stock'));
      await tester.pumpAndSettle();
      expect(stored('Vino').quantity, 99);
      expect(find.textContaining('Otra persona ya'), findsOneWidget);

      await tester.tap(find.text('Recibir todo'));
      await tester.pumpAndSettle();
      await receivedElsewhere('Salmón');
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(stored('Salmón').quantity, 99);
    });

    testWidgets('recibir todo deja en la lista lo que no tiene cantidad',
        (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.text('Recibir todo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('stock de 2 productos'), findsOneWidget);
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(stored('Vino').quantity, 46);
      expect(stored('Sal').quantity, 10);
      expect(stored('Sal').onShoppingList, isTrue);
    });

    testWidgets('copia el pedido con cantidades por bulto', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      await pumpScreen(tester);
      // Con el pedido por proveedor se copia al hacerlo.
      expect(find.text('Copiar'), findsNothing);
      await tester.tap(find.text('Lista única'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copiar').last);
      await tester.pumpAndSettle();
      expect(copied, contains('• Vino: 3 × 12 kg'));
      expect(copied, isNot(contains('Sal:')));
    });

    testWidgets('un observador ve los pedidos sin poder cambiarlos',
        (tester) async {
      await pumpScreen(tester, role: UserRole.viewer);
      expect(find.text('Salmón'), findsOneWidget);
      expect(find.text('Copiar'), findsWidgets);
      expect(find.text('Recibir'), findsNothing);
      expect(find.text('Recibir todo'), findsNothing);
      expect(find.byIcon(Icons.add_rounded), findsNothing);
    });

    testWidgets('lista vacía', (tester) async {
      await pumpScreen(tester, items: []);
      expect(find.text('Tu lista de compras está vacía'), findsOneWidget);
    });

    testWidgets('sin desbordes en la ventana más angosta', (tester) async {
      await pumpScreen(tester, size: const Size(832, 700), items: [
        order('Un producto con un nombre realmente muy largo',
            buy: 12345.25, price: 999, factor: 24, supplier: 's1'),
      ]);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.textContaining('realmente')).width,
          greaterThan(150));
    });

    testWidgets('la lista de Android sigue recibiendo la compra completa',
        (tester) async {
      await pumpScreen(tester,
          size: const Size(700, 900), home: const ShoppingListScreen());
      await tester.tap(find.text('Registrar compra completa'));
      // El fondo muestra una carga animada: no se puede esperar a que pare.
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(stored('Vino').quantity, 46);
      expect(stored('Salmón').quantity, 12);
    });
  });
}
