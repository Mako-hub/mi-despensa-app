import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/operations/operations_hub_screen.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_panel.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_screen.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inventory_query_test.dart' show now, stockItem;
import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

void main() {
  late FakeFirestoreService firestore;

  Future<void> pumpScreen(
    WidgetTester tester, {
    UserRole role = UserRole.restaurantManager,
    Size size = const Size(1400, 900),
    List<InventoryItem>? items,
    Widget? home,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final config = AppConfigProvider(FakeAuthService(), firestore);
    final inventory = InventoryManagementProvider(firestore);
    firestore.restaurants['r1'] = Restaurant(
      id: 'r1',
      name: 'R1',
      address: 'A',
      ownerId: 'o',
      assignedUsers: ['o', 'u'],
      userRoles: {'u': role.toString()},
    );
    await config.syncAfterAuth(
        AppUser(uid: 'u', role: UserRole.viewer, assignedRestaurants: ['r1']));
    for (final item in items ??
        [
          stockItem('Arroz', qty: 20, cost: 2),
          stockItem('Lomo', qty: 5, min: 8, cost: 10),
          stockItem('Salmón', qty: 3, expiry: DateTime(2026, 12, 24)),
        ]) {
      await inventory.addInventoryItem(item, 'r1');
    }

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider.value(value: inventory),
        ChangeNotifierProvider(
            create: (_) => ProductCatalogProvider(firestore)),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ],
      child: MaterialApp(
        home: home ?? WebInventoryScreen(restaurantId: 'r1', now: () => now),
      ),
    ));
    await tester.pumpAndSettle();
  }

  InventoryItem stored(String id) => firestore.inventory['r1']![id]!;
  Finder inRow(String id, Finder finder) =>
      find.descendant(of: find.byKey(ValueKey(id)), matching: finder);
  double top(WidgetTester tester, String id) =>
      tester.getTopLeft(find.byKey(ValueKey(id))).dy;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_language': 'es'});
    await initializeDateFormatting();
    firestore = FakeFirestoreService();
  });

  test('las cantidades se muestran sin redondear cuartos', () {
    expect([0.25, 0.5, 10.0, 100.004].map(InventoryItemActions.formatQuantity),
        ['0.25', '0.5', '10', '100']);
  });

  testWidgets('busca, filtra y limpia', (tester) async {
    await pumpScreen(tester);
    expect(find.text('3 artículos'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'salmon');
    await tester.pumpAndSettle();
    expect(find.text('1 artículo'), findsOneWidget);
    expect(find.text('Lomo'), findsNothing);

    await tester.tap(find.text('AGOTADOS / 86'));
    await tester.pumpAndSettle();
    expect(find.text('Sin resultados'), findsOneWidget);

    await tester.tap(find.text('Limpiar filtros').first);
    await tester.pumpAndSettle();
    expect(find.text('3 artículos'), findsOneWidget);

    await tester.tap(find.text('Tipo'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'Equipamiento'));
    await tester.pumpAndSettle();
    expect(find.text('Sin resultados'), findsOneWidget);
  });

  testWidgets('ordena al tocar el título de la columna', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('STOCK'));
    await tester.pumpAndSettle();
    expect(top(tester, 'Salmón'), lessThan(top(tester, 'Arroz')));
    await tester.tap(find.text('STOCK'));
    await tester.pumpAndSettle();
    expect(top(tester, 'Arroz'), lessThan(top(tester, 'Salmón')));
  });

  testWidgets('los casilleros cuentan y filtran', (tester) async {
    await pumpScreen(tester, items: [
      stockItem('Arroz'),
      stockItem('Lomo', qty: 1),
      stockItem('Papa', qty: 1),
      stockItem('Salmón', qty: 0, expiry: DateTime(2026, 12, 24)),
      stockItem('Vino', is86: true),
    ]);
    Finder tile(String label, String count) => find.descendant(
          of: find.ancestor(
              of: find.descendant(
                  of: find.byType(WebSheetTiles), matching: find.text(label)),
              matching: find.byType(InkWell)),
          matching: find.text(count),
        );
    expect(tile('TOTAL', '5'), findsOneWidget);
    expect(tile('STOCK BAJO', '2'), findsOneWidget);
    expect(tile('AGOTADOS / 86', '2'), findsOneWidget);
    expect(tile('POR VENCER', '1'), findsOneWidget);

    await tester.tap(tile('AGOTADOS / 86', '2'));
    await tester.pumpAndSettle();
    expect(find.text('2 artículos'), findsOneWidget);
    expect(inRow('Salmón', find.text('AGOTADO')), findsOneWidget);
    expect(inRow('Vino', find.text('86')), findsOneWidget);

    await tester.tap(tile('TOTAL', '5'));
    await tester.pumpAndSettle();
    expect(inRow('Arroz', find.text('OK')), findsOneWidget);

    await tester.tap(find.text('ESTADO'));
    await tester.pumpAndSettle();
    expect(top(tester, 'Salmón'), lessThan(top(tester, 'Vino')));
    expect(top(tester, 'Vino'), lessThan(top(tester, 'Lomo')));
    expect(top(tester, 'Papa'), lessThan(top(tester, 'Arroz')));
  });

  testWidgets('ajusta el stock desde la fila', (tester) async {
    await pumpScreen(tester);
    await tester.tap(inRow('Lomo', find.byIcon(Icons.add_rounded)));
    await tester.pumpAndSettle();
    expect(stored('Lomo').quantity, 6);
    expect(firestore.logs.last.userId, 'u');

    await tester.tap(inRow('Lomo', find.text('6 kg')));
    await tester.pumpAndSettle();
    await tester.enterText(inRow('Lomo', find.byType(TextField)), '2,5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(stored('Lomo').quantity, 2.5);
    expect(find.text('2.5 kg'), findsOneWidget);
    // Editar en la fila no abre el detalle.
    expect(find.byType(WebInventoryPanel), findsNothing);
  });

  testWidgets('confirmar sin cambios no pisa el stock de otra persona',
      (tester) async {
    await pumpScreen(tester);
    await tester.tap(inRow('Lomo', find.text('5 kg')));
    await tester.pumpAndSettle();
    await firestore.patchInventoryItem('Lomo', 'r1', {'quantity': 3.0});
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(stored('Lomo').quantity, 3);
  });

  testWidgets('el conteo físico guarda solo lo que se escribió',
      (tester) async {
    await pumpScreen(tester, home: const OperationsHubScreen(initialTab: 1));
    await firestore.patchInventoryItem('Arroz', 'r1', {'quantity': 25.0});
    expect(find.text('Guardar conteo (0 ítems)'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), '4');
    await tester.pumpAndSettle();
    expect(find.text('Guardar conteo (1 ítems)'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.check_circle_outline_rounded));
    await tester.pumpAndSettle();
    expect(stored('Lomo').quantity, 4);
    expect(stored('Arroz').quantity, 25);
    expect(stored('Lomo').lastStockTakeDate, isNotNull);
    // Lo que nadie contó no figura como contado.
    expect(stored('Arroz').lastStockTakeDate, isNull);
    expect(find.widgetWithText(TextField, '4'), findsOneWidget); // la guía
    expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).controller?.text,
        isEmpty);
  });

  testWidgets('envía varios productos juntos a Compras', (tester) async {
    await pumpScreen(tester);
    await tester.tap(inRow('Lomo', find.byType(Checkbox)));
    await tester.tap(inRow('Arroz', find.byType(Checkbox)));
    await tester.pumpAndSettle();
    expect(find.text('2 seleccionados'), findsOneWidget);

    await tester.tap(find.text('Enviar a Compras'));
    await tester.pumpAndSettle();
    expect(stored('Lomo').quantityToBuy, 3);
    expect(stored('Arroz').quantityToBuy, 1);
    expect(stored('Salmón').onShoppingList, isFalse);
    expect(find.text('2 productos agregados a Compras.'), findsOneWidget);
    expect(find.text('3 artículos'), findsOneWidget);
  });

  testWidgets('no manda a Compras lo marcado que un filtro oculta',
      (tester) async {
    await pumpScreen(tester);
    await tester.tap(inRow('Arroz', find.byType(Checkbox)));
    await tester.tap(inRow('Lomo', find.byType(Checkbox)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('STOCK BAJO').first);
    await tester.pumpAndSettle();
    expect(find.text('1 seleccionado'), findsOneWidget);

    await tester.tap(find.text('Enviar a Compras'));
    await tester.pumpAndSettle();
    expect(stored('Lomo').onShoppingList, isTrue);
    expect(stored('Arroz').onShoppingList, isFalse);

    // Al sacar el filtro, lo que faltaba mandar sigue marcado.
    await tester.tap(find.text('TOTAL'));
    await tester.pumpAndSettle();
    expect(find.text('1 seleccionado'), findsOneWidget);
    expect(tester.widget<Checkbox>(inRow('Arroz', find.byType(Checkbox))).value,
        isTrue);
  });

  testWidgets('se marca tocando el borde de la celda, sin abrir el detalle',
      (tester) async {
    await pumpScreen(tester);
    await tester.tapAt(tester.getTopLeft(find.byKey(const ValueKey('Lomo'))) +
        const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(find.text('1 seleccionado'), findsOneWidget);
    expect(find.byType(WebInventoryPanel), findsNothing);
    await tester.tap(inRow('Lomo', find.byType(Checkbox)));
    await tester.pumpAndSettle();
    expect(find.text('1 seleccionado'), findsNothing);
  });

  testWidgets('marcar todo selecciona solo lo que se ve', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('STOCK BAJO').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.text('1 seleccionado'), findsOneWidget);
    await tester.tap(find.text('Quitar selección'));
    await tester.pumpAndSettle();
    expect(find.text('1 artículo'), findsOneWidget);
  });

  testWidgets('el panel muestra el detalle y registra una merma',
      (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('Lomo'));
    await tester.pumpAndSettle();
    final panel = find.byType(WebInventoryPanel);
    expect(find.descendant(of: panel, matching: find.text('\$50')),
        findsOneWidget);

    await tester.tap(find.descendant(of: panel, matching: find.text('Merma')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Cantidad perdida (kg)'), '99');
    await tester.tap(find.text('Registrar baja'));
    await tester.pumpAndSettle();
    expect(stored('Lomo').quantity, 0);
    expect(firestore.logs.last.details['estimatedLoss'], 50);

    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
  });

  testWidgets('elimina desde el menú de la fila y avisa', (tester) async {
    await pumpScreen(tester);
    await tester.tap(inRow('Arroz', find.byTooltip('Más acciones')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar artículo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(firestore.inventory['r1'], isNot(contains('Arroz')));
    expect(find.text('Producto "Arroz" eliminado.'), findsOneWidget);
  });

  testWidgets('un observador solo puede mirar', (tester) async {
    await pumpScreen(tester, role: UserRole.viewer);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.byIcon(Icons.add_rounded), findsNothing);
    await tester.tap(find.text('Lomo'));
    await tester.pumpAndSettle();
    expect(find.byType(WebInventoryPanel), findsOneWidget);
    expect(find.text('Merma'), findsNothing);
    expect(find.text('Editar'), findsNothing);
  });

  testWidgets('inventario vacío', (tester) async {
    await pumpScreen(tester, items: []);
    expect(find.text('Tu inventario está vacío'), findsOneWidget);
    expect(find.text('Cargar artículos de ejemplo'), findsOneWidget);
  });

  testWidgets('sin desbordes en la ventana más angosta y con el panel abierto',
      (tester) async {
    await pumpScreen(tester, size: const Size(832, 700), items: [
      stockItem('Producto con un nombre larguísimo que no entra en la fila',
          qty: 12345.5, min: 99999, cost: 99, is86: true),
    ]);
    expect(find.text('Proveedor'), findsOneWidget); // solo el filtro
    await tester.tap(find.textContaining('larguísimo'));
    await tester.pumpAndSettle();
    expect(find.byType(WebInventoryPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
