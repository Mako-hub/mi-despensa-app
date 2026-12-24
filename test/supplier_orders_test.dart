import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/supplier_order.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/screens/inventory/shopping_list_screen.dart';
import 'package:mi_despensa_app/screens/web/web_print.dart';
import 'package:mi_despensa_app/screens/web/web_purchases_screen.dart';
import 'package:mi_despensa_app/utils/purchase_order.dart';
import 'package:mi_despensa_app/widgets/order_actions.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;
import 'web_purchases_screen_test.dart' as list show order;

OrderLine _line(String id,
        {double ordered = 10,
        double received = 0,
        bool closed = false,
        double factor = 1,
        double? expected,
        double? price,
        double paid = 0,
        double priced = 0}) =>
    OrderLine(
      itemId: id,
      productId: id,
      productName: id,
      unit: 'kg',
      factor: factor,
      ordered: ordered,
      received: received,
      closed: closed,
      expectedPrice: expected,
      price: price,
      paid: paid,
      pricedQuantity: priced,
    );

SupplierOrder _order(List<OrderLine> lines,
        {OrderStatus status = OrderStatus.sent, DateTime? expected}) =>
    SupplierOrder(
      id: 'o',
      number: 1,
      supplierName: 'Mar SA',
      status: status,
      lines: lines,
      createdAt: Timestamp.fromDate(DateTime(2026, 5, 1)),
      createdBy: 'u',
      createdByName: 'Eva',
      expectedAt: expected == null ? null : Timestamp.fromDate(expected),
    );

void main() {
  setUpAll(initializeDateFormatting);

  group('cuentas', () {
    test('lo que falta puede llegar o darse por perdido', () {
      final open = _line('a', received: 4);
      expect((open.remaining, open.missing, open.isSettled), (6, 0, false));
      final closed = _line('a', received: 4, closed: true);
      expect(
          (closed.remaining, closed.missing, closed.isSettled), (0, 6, true));
      // Llegó de más.
      expect(_line('a', received: 12).remaining, 0);
    });

    test('lo pagado cuenta al precio esperado lo que se recibió sin precio',
        () {
      final line =
          _line('a', received: 10, expected: 2, price: 3, paid: 12, priced: 4);
      expect(line.receivedCost, 24);
      expect(line.priceChange, closeTo(0.5, 0.0001));
      expect(_line('a', received: 1).receivedCost, isNull);

      final done =
          _order([line, _line('b', received: 1)], status: OrderStatus.received);
      expect(done.total, 24);
      expect(done.hasUnpriced, isTrue);
      expect(done.biggestRise, closeTo(0.5, 0.0001));
      expect(_order([_line('a', expected: 2)]).total, 20);
    });

    test('atrasado es desde el día siguiente al de entrega', () {
      final order = _order([_line('a')], expected: DateTime(2026, 5, 3));
      expect(order.isLate(DateTime(2026, 5, 3, 23)), isFalse);
      expect(order.isLate(DateTime(2026, 5, 4)), isTrue);
      expect(_order([_line('a')]).isLate(DateTime(2030)), isFalse);
      String label(DateTime now) => orderStatusLabel(order, 'es', now);
      expect(label(DateTime(2026, 5, 2)), 'En camino');
      expect(label(DateTime(2026, 5, 3)), 'Llega hoy');
      expect(label(DateTime(2026, 5, 4)), 'Atrasado');
    });

    test('suma lo que está en camino en la unidad de inventario', () {
      expect(
        pendingByItem([
          _order([_line('a', ordered: 2, factor: 12), _line('b')]),
          _order([_line('a', ordered: 3, received: 1)]),
          _order([_line('a')], status: OrderStatus.received),
        ]),
        {'a': 26, 'b': 10},
      );
    });

    test('la hoja impresa deja lugar para anotar y no muestra precios de más',
        () {
      final sheet = orderPrintSheet(
          order: _order([_line('a', expected: 2)]),
          lang: 'es',
          showCosts: false);
      expect(sheet.sections.single.rows.single, ['a', 'Pedido: 10 kg']);
      expect(sheet.sections.single.columns.last.blank, isTrue);
      expect(sheet.sections.single.total, isNull);
    });
  });

  group('pantallas', () {
    late FakeFirestoreService firestore;
    late InventoryManagementProvider provider;
    final mar = Supplier(id: 's1', name: 'Mar SA', restaurantId: 'r1');

    InventoryItem stored(String id) => firestore.inventory['r1']![id]!;
    SupplierOrder saved() => firestore.ordersOf('r1').first;

    Future<void> pump(
      WidgetTester tester, {
      UserRole role = UserRole.restaurantManager,
      Size size = const Size(1300, 900),
      Widget home = const WebPurchasesScreen(restaurantId: 'r1'),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final config = AppConfigProvider(FakeAuthService(), firestore);
      provider = InventoryManagementProvider(firestore);
      firestore.restaurants['r1'] = Restaurant(
        id: 'r1',
        name: 'R1',
        address: 'A',
        ownerId: 'o',
        assignedUsers: ['o', 'u'],
        userRoles: {'u': role.toString()},
      );
      await config.syncAfterAuth(AppUser(
          uid: 'u',
          name: 'Eva',
          role: UserRole.viewer,
          assignedRestaurants: ['r1']));
      await firestore.saveSupplier(mar);
      await provider.loadSuppliers('r1');
      provider.startWatchingInventory('r1', withCosts: config.canSeeCosts);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: config),
          ChangeNotifierProvider.value(value: provider),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ],
        child: MaterialApp(home: home),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder field(String item, String label) => find.descendant(
        of: find.byKey(ValueKey(item)),
        matching: find.widgetWithText(TextField, label));

    /// Vino por cajas de 12 a 120 la caja, y salmón a 5.
    Future<void> place({DateTime? expected}) => firestore.createOrder(
        'r1',
        SupplierOrder(
          id: 'o1',
          number: 7,
          supplierId: 's1',
          supplierName: 'Mar SA',
          lines: [
            _line('Vino', ordered: 3, factor: 12, expected: 120),
            _line('Salmón', ordered: 2, expected: 5),
          ],
          createdAt: Timestamp.now(),
          createdBy: 'u',
          createdByName: 'Eva',
          expectedAt: expected == null ? null : Timestamp.fromDate(expected),
        ));

    setUp(() async {
      SharedPreferences.setMockInitialValues({'app_language': 'es'});
      await initializeDateFormatting();
      firestore = FakeFirestoreService();
      firestore.inventory['r1'] = {
        for (final item in [
          list.order('Salmón', buy: 2, price: 5, supplier: 's1'),
          list.order('Vino', buy: 3, price: 10, factor: 12, supplier: 's1'),
          list.order('Atún', supplier: 's1'),
        ])
          item.id: item,
      };
    });

    testWidgets('hacer el pedido lo copia, lo guarda y no toca el stock',
        (tester) async {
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
      await pump(tester);
      await tap(tester, find.text('Hacer pedido'));
      expect(find.text('Pedido · Mar SA'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Entrar por atrás');
      await tap(tester, find.text('Compartir (WhatsApp, correo…)'));
      await tap(tester, find.text('Copiar el texto').last);
      await tap(tester, find.widgetWithText(ElevatedButton, 'Hacer pedido'));

      expect(copied, contains('• Vino: 3 × 12 kg'));
      expect(copied, contains('Nota: Entrar por atrás'));
      expect(copied, isNot(contains('Atún')));
      final order = saved();
      expect((order.number, order.supplierId, order.createdByName),
          (1, 's1', 'Eva'));
      expect([for (final line in order.lines) line.itemId], ['Salmón', 'Vino']);
      expect(order.total, 370);
      expect(stored('Vino').quantity, 10);
      expect(stored('Vino').onShoppingList, isFalse);
      // Sin cantidad no se pidió: sigue en la lista.
      expect(stored('Atún').onShoppingList, isTrue);
      expect(find.text('En camino (1)'), findsOneWidget);
      expect(provider.onTheWay('Vino'), 36);
    });

    testWidgets('recibe una parte y después el resto', (tester) async {
      await place(expected: DateTime(2020));
      await pump(tester);
      await tap(tester, find.text('En camino (1)'));
      expect(find.text('ATRASADO'), findsOneWidget);

      await tap(tester, find.text('Recibir'));
      await tester.enterText(field('Vino', 'Llegó'), '2');
      await tester.enterText(field('Vino', 'Precio'), '132');
      await tester.pumpAndSettle();
      expect(find.text('Faltan 1 × 12 kg'), findsOneWidget);
      await tap(tester, find.text('Ingresar stock'));
      expect(stored('Vino').quantity, 34);
      expect(stored('Vino').lastPurchasePrice, 11);
      expect(stored('Salmón').quantity, 12);
      expect(saved().isPartial, isTrue);
      expect(provider.onTheWay('Vino'), 12);

      // Lo que ya llegó no se vuelve a ofrecer.
      await tap(tester, find.text('Recibir'));
      expect(field('Salmón', 'Llegó'), findsNothing);
      await tester.enterText(field('Vino', 'Llegó'), '0');
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<ElevatedButton>(
                  find.widgetWithText(ElevatedButton, 'Ingresar stock'))
              .onPressed,
          isNull);
      await tap(tester, find.text('No llega'));
      await tap(tester, find.text('Ingresar stock'));
      expect(stored('Vino').quantity, 34);
      expect(saved().status, OrderStatus.received);
      expect(saved().hasMissing, isTrue);
      expect(saved().total, 274);
      expect(find.text('No hay nada en camino'), findsOneWidget);

      await tap(tester, find.text('Recibidos'));
      expect(find.text('+10 %'), findsOneWidget);
      await tap(tester, find.text('Mar SA'));
      expect(find.textContaining('No llegó: 1 × 12 kg'), findsOneWidget);
      expect(firestore.logs, hasLength(2));
      expect(firestore.logs.first.details['orderNumber'], 7);
    });

    testWidgets('no suma dos veces lo que otra persona ya recibió',
        (tester) async {
      await place();
      await pump(tester);
      await tap(tester, find.text('En camino (1)'));
      await tap(tester, find.text('Recibir'));
      final order = saved();
      await provider.receiveOrder(
        order: order,
        restaurantId: 'r1',
        receipts: [LineReceipt(line: order.lines.first, quantity: 1)],
        user: AppUser(uid: 'x', role: UserRole.viewer, assignedRestaurants: []),
        userName: 'X',
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Ingresar stock'));
      expect(stored('Salmón').quantity, 11);
      expect(stored('Vino').quantity, 10);
      expect(find.textContaining('Otra persona acaba'), findsOneWidget);
    });

    testWidgets('cancelar devuelve los productos a la lista', (tester) async {
      await place();
      await pump(tester);
      await tap(tester, find.text('En camino (1)'));
      await tap(tester, find.text('Mar SA'));
      await tap(tester, find.text('Cancelar pedido'));
      await tap(tester, find.widgetWithText(ElevatedButton, 'Cancelar pedido'));
      expect(saved().status, OrderStatus.cancelled);
      expect(stored('Vino').onShoppingList, isTrue);
      expect(stored('Vino').quantityToBuy, 3);
      expect(stored('Vino').quantity, 10);
    });

    testWidgets('un empleado recibe sin ver precios y no pide ni cancela',
        (tester) async {
      await place();
      await pump(tester, role: UserRole.employee);
      expect(find.text('Hacer pedido'), findsNothing);
      await tap(tester, find.text('En camino (1)'));
      expect(find.textContaining(r'$'), findsNothing);
      await tap(tester, find.text('Mar SA'));
      expect(find.text('Cancelar pedido'), findsNothing);
      expect(find.textContaining(r'$'), findsNothing);
      await tap(tester, find.text('Recibir').first);
      expect(find.text('Precio'), findsNothing);
      await tap(tester, find.text('Ingresar stock'));
      expect(stored('Vino').quantity, 46);
      expect(stored('Vino').lastPurchasePrice, 10);
      expect(firestore.logs.first.details, isNot(contains('purchasePrice')));
      // Quien ve precios lo cuenta al precio esperado.
      expect(saved().total, 370);
    });

    testWidgets('en Android se pide, se recibe y queda en el historial',
        (tester) async {
      await pump(tester,
          size: const Size(620, 850), home: const ShoppingListScreen());
      await tap(tester, find.text('Hacer pedido'));
      await tap(tester, find.text('Compartir (WhatsApp, correo…)'));
      await tap(tester, find.text('Ya le avisé').last);
      await tap(tester, find.widgetWithText(ElevatedButton, 'Hacer pedido'));
      await tap(tester, find.text('En camino (1)'));
      await tap(tester, find.text('Mar SA'));
      expect(find.text('Pedido: 3 × 12 kg'), findsOneWidget);
      await tap(tester, find.text('Recibir'));
      await tap(tester, find.text('Ingresar stock'));
      expect(stored('Vino').quantity, 46);
      await tap(tester, find.text('Recibidos'));
      expect(find.text('Completo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin desbordes en la ventana más angosta', (tester) async {
      await place(expected: DateTime(2020));
      await pump(tester, size: const Size(832, 700));
      await tap(tester, find.text('En camino (1)'));
      await tap(tester, find.text('Mar SA'));
      await tap(tester, find.text('Recibir').last);
      expect(tester.takeException(), isNull);
    });
  });
}
