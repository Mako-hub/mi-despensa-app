import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/area.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/monthly_closure.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/screens/web/web_monthly_closure_screen.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/monthly_closure.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inventory_query_test.dart' show stockItem;
import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

const _kitchen = Area(id: 'k', name: 'Cocina');
final _march = DateTime(2026, 3);

ActivityLogEntry _log(
  String type,
  Map<String, dynamic> details, {
  DateTime? at,
  String product = 'Arroz',
}) =>
    ActivityLogEntry(
      id: '$type$product$details$at',
      timestamp: Timestamp.fromDate(at ?? DateTime(2026, 3, 10)),
      eventType: type,
      restaurantId: 'r1',
      details: {
        'productId': 'p_$product',
        'productName': product,
        'itemId': product,
        ...details,
      },
    );

ActivityLogEntry _withdrawal(double quantity, {DateTime? at}) => _log(
    'AREA_WITHDRAWAL',
    {
      'quantity': quantity,
      'diff': -quantity,
      'areaId': 'k',
      'area': 'Cocina',
      'unit': 'kg',
    },
    at: at);

/// Un mes con de todo: +20 compra, +4 recibido, −3 enviado, +1 cancelado,
/// −6 retiro, −2 merma, −1 conteo, +2 a mano, +1 al editar la ficha.
List<ActivityLogEntry> get _busyMonth => [
      _log('STOCK_CHANGE', {'diff': 20.0, 'source': 'PURCHASE_RECEIPT'}),
      _log('TRANSFER_RECEIVED', {'diff': 4.0}),
      _log('TRANSFER_SENT', {'diff': -3.0}),
      _log('TRANSFER_CANCELLED', {'diff': 1.0}),
      _withdrawal(6),
      _log('WASTE_OR_BREAKAGE', {'quantity': 2.0, 'diff': -2.0}),
      _log('STOCK_TAKE', {'diff': -1.0}),
      _log('STOCK_CHANGE', {'diff': 2.0}),
      _log('ITEM_EDITED', {'diff': 1.0}),
      _log('ITEM_EDITED', {}),
    ];

InventoryItem _item(String id, double quantity) =>
    stockItem(id, qty: quantity).copyWith(averageCostPrice: 2);

MonthlyClosure _build(
  List<ActivityLogEntry> logs,
  List<InventoryItem> items, {
  bool withCosts = true,
  Map<String, double> recorded = const {},
}) =>
    buildMonthlyClosure(
      month: _march,
      logs: logs,
      items: items,
      areas: const [_kitchen],
      withCosts: withCosts,
      recorded: recorded,
    );

double _sum(ClosureLine line) =>
    line.opening +
    line.purchases +
    line.transfers -
    line.withdrawals -
    line.waste +
    line.adjustments;

void main() {
  group('cuentas', () {
    test('cada movimiento va a su columna y la cuenta cierra', () {
      final line = _build(_busyMonth, [_item('Arroz', 26)]).lines.single;
      expect(line.opening, 10);
      expect(line.purchases, 20);
      expect(line.transfers, 2);
      expect(line.withdrawals, 6);
      expect(line.waste, 2);
      expect(line.adjustments, 2);
      expect(line.closing, 26);
      expect(_sum(line), line.closing);
    });

    test('al stock de hoy le descuenta lo que pasó después del mes', () {
      final line = _build([
        _withdrawal(5, at: DateTime(2026, 3, 31, 23, 59)),
        _withdrawal(7, at: DateTime(2026, 4)),
        _withdrawal(9, at: DateTime(2026, 2, 28, 23, 59)),
      ], [
        _item('Arroz', 1)
      ]).lines.single;
      expect(line.closing, 8);
      expect(line.withdrawals, 5);
      expect(line.opening, 13);
    });

    test('cuenta productos creados y borrados, y no mezcla homónimos', () {
      final closure = _build([
        _log('ITEM_CREATED', {'initialQuantity': 4.0}, product: 'Vino'),
        _log('ITEM_DELETED', {'lastQuantity': 4.0}, product: 'Vino'),
        _log('ITEM_DELETED', {'lastQuantity': 3.0}, product: 'Sal'),
      ], [
        _item('Arroz', 1),
        stockItem('Otro', qty: 5).copyWith(productName: 'Arroz'),
      ]);
      expect({for (final line in closure.lines) line.productId: line.closing},
          {'p_Arroz': 1, 'p_Otro': 5, 'p_Sal': 0});
      final salt = closure.lines.firstWhere((l) => l.productId == 'p_Sal');
      expect((salt.opening, salt.adjustments), (3, -3));
    });

    test('la plata usa el costo guardado, el actual o avisa que falta', () {
      final logs = [
        _withdrawal(6),
        _log('WASTE_OR_BREAKAGE', {'quantity': 2.0, 'diff': -2.0}),
        _log('WASTE_OR_BREAKAGE', {'quantity': 1.0, 'diff': -1.0},
            product: 'Sal'),
      ];
      final items = [_item('Arroz', 1), stockItem('Sal', qty: 1)];
      final costs = _build(logs, items, recorded: {logs[0].id: 30}).costs!;
      expect(costs.areas, {'k': 30});
      expect(costs.waste, 4);
      expect(costs.unpriced, 1);
      expect(_build(logs, items, withCosts: false).costs, isNull);
    });

    test('lo que se guarda para el equipo no trae plata', () {
      final closed = _build(_busyMonth, [_item('Arroz', 26)])
          .close(at: DateTime(2026, 4, 1), by: 'u', byName: 'Ana');
      expect(closed.id, '2026-03');
      expect(closed.toMap().keys,
          {'lines', 'areas', 'closedAt', 'closedBy', 'closedByName'});
      expect(closed.toMap()['areas'], [
        {'id': 'k', 'name': 'Cocina', 'times': 1}
      ]);

      final loaded = MonthlyClosure.fromMap(closed.toMap(), _march,
          costs: closed.costs!.toMap());
      expect(loaded.lines.single.toMap(), closed.lines.single.toMap());
      expect(loaded.costs!.areasTotal, 12);
      expect(loaded.closedAt, DateTime(2026, 4, 1));
      expect(MonthlyClosure.fromMap(closed.toMap(), _march).costs, isNull);
    });

    test('editar la cantidad en la ficha queda en el historial', () async {
      final firestore = FakeFirestoreService();
      final item = _item('Arroz', 5);
      firestore.inventory['r1'] = {'Arroz': item};
      final inventory = InventoryManagementProvider(firestore);
      await inventory.updateInventoryItem(item.copyWith(quantity: 8), 'r1',
          original: item);
      expect(firestore.logs.single.details['diff'], 3);
      await inventory.updateInventoryItem(item.copyWith(productName: 'X'), 'r1',
          original: item);
      expect(firestore.logs.last.details.containsKey('diff'), isFalse);
    });
  });

  group('pantalla', () {
    late FakeFirestoreService firestore;
    late InventoryManagementProvider inventory;

    setUp(() async {
      SharedPreferences.setMockInitialValues({'app_language': 'es'});
      await initializeDateFormatting();
      firestore = FakeFirestoreService()..logs.addAll(_busyMonth);
      inventory = InventoryManagementProvider(firestore);
    });

    Future<void> pump(WidgetTester tester, UserRole role,
        {double width = 1400}) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      firestore.restaurants['r1'] = Restaurant(
        id: 'r1',
        name: 'R1',
        address: '',
        ownerId: 'o',
        assignedUsers: ['u'],
        userRoles: {'u': role.toString()},
      );
      firestore.areas['r1'] = [_kitchen];
      firestore.inventory['r1'] = {'Arroz': _item('Arroz', 26)};
      final config = AppConfigProvider(FakeAuthService(), firestore);
      await config.syncAfterAuth(AppUser(
          uid: 'u',
          email: 'ana@x.com',
          role: UserRole.viewer,
          assignedRestaurants: ['r1']));
      inventory.startWatchingInventory('r1');
      await tester.pumpWidget(MultiProvider(
        providers: [
          Provider<FirestoreService>.value(value: firestore),
          ChangeNotifierProvider.value(value: config),
          ChangeNotifierProvider.value(value: inventory),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ],
        child: MaterialApp(
          home: WebMonthlyClosureScreen(
              restaurantId: 'r1', now: () => DateTime(2026, 4, 2)),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder closeButton(String label) =>
        find.widgetWithText(WebPrimaryButton, label);
    Finder inDialog(String label) => find.descendant(
        of: find.byType(AlertDialog), matching: find.text(label));

    testWidgets('un gerente elige el mes, lo cierra y lo reemplaza',
        (tester) async {
      await pump(tester, UserRole.restaurantManager);
      expect(find.text('Abril 2026'), findsNothing);
      expect(find.textContaining('bril'), findsOneWidget);
      await tap(tester, find.byIcon(Icons.chevron_left_rounded));
      expect(find.textContaining(RegExp('sin cerrar', caseSensitive: false)),
          findsOneWidget);
      expect(find.text('+2'), findsNWidgets(2));
      expect(find.textContaining(r'$12'), findsWidgets);

      await tap(tester, closeButton('Cerrar mes'));
      expect(find.textContaining('todavía no terminó'), findsNothing);
      await tap(tester, inDialog('Cancelar'));
      expect(firestore.closures, isEmpty);
      await tap(tester, closeButton('Cerrar mes'));
      await tap(tester, inDialog('Cerrar mes'));
      expect(firestore.closures.keys, ['r1/2026-03']);
      expect(find.textContaining(RegExp('cerrado el', caseSensitive: false)),
          findsOneWidget);

      await tap(tester, closeButton('Volver a cerrar'));
      expect(find.textContaining('reemplazará al anterior'), findsOneWidget);
      await tap(tester, inDialog('Cancelar'));
      expect(tester.takeException(), isNull);
    });

    for (final lang in ['es', 'en', 'de', 'it', 'fr']) {
      testWidgets('entra en una ventana angosta, en $lang', (tester) async {
        SharedPreferences.setMockInitialValues({'app_language': lang});
        await pump(tester, UserRole.owner, width: 832);
        await tap(tester, find.byIcon(Icons.chevron_left_rounded));
        expect(find.text('Arroz'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('avisa si el mes no terminó y no deja ir al futuro',
        (tester) async {
      await pump(tester, UserRole.owner);
      await tap(tester, find.byIcon(Icons.chevron_right_rounded));
      expect(find.textContaining('bril'), findsOneWidget);
      await tap(tester, closeButton('Cerrar mes'));
      expect(find.textContaining('todavía no terminó'), findsOneWidget);
    });

    testWidgets('un empleado ve el stock, pero ni plata ni el botón',
        (tester) async {
      await pump(tester, UserRole.employee);
      await tap(tester, find.byIcon(Icons.chevron_left_rounded));
      expect(find.text('Arroz'), findsOneWidget);
      expect(find.textContaining(r'$'), findsNothing);
      expect(find.byType(WebPrimaryButton), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
