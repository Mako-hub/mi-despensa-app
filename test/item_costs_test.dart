import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/providers/theme_provider.dart';
import 'package:mi_despensa_app/screens/reports/executive_dashboard_screen.dart';
import 'package:mi_despensa_app/screens/reports/reports_screen.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_screen.dart';
import 'package:mi_despensa_app/screens/web/web_operations_count.dart';
import 'package:mi_despensa_app/screens/web/web_purchases_screen.dart';
import 'package:mi_despensa_app/screens/web/web_reports_screen.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/services/firebase_reporting_service.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/utils/item_costs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inventory_query_test.dart' show stockItem;
import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;
import 'web_print_test.dart' show FakePrinter;

InventoryItem priced(String name, {double? cost = 77}) =>
    InventoryItem.fromMap({
      ...stockItem(name).toMap(),
      'quantity': 2.0,
      'minimumStockLevel': 5.0,
      'averageCostPrice': cost,
      'lastPurchasePrice': cost,
      'onShoppingList': true,
      'quantityToBuy': 3.0,
      'expiryDate': Timestamp.now(),
    }, name);

ActivityLogEntry waste(Map<String, dynamic> details) => ActivityLogEntry(
      id: 'w',
      timestamp: Timestamp.now(),
      eventType: 'WASTE_OR_BREAKAGE',
      details: details,
      restaurantId: 'r1',
    );

void main() {
  test('los precios se separan, se quitan y se completan', () {
    final item = priced('Lomo');
    final split = splitCosts(item.toMap(), itemCostFields);
    expect(split.costs, {'averageCostPrice': 77.0, 'lastPurchasePrice': 77.0});
    expect(split.open.keys, isNot(contains('averageCostPrice')));
    final bare = withoutCosts(item);
    expect((bare.averageCostPrice, bare.lastPurchasePrice), (null, null));
    expect(bare.quantity, item.quantity);
    final merged = mergeCosts([
      bare,
      priced('Viejo')
    ], {
      'Lomo': {'averageCostPrice': 5}
    });
    expect(
        (merged[0].averageCostPrice, merged[0].lastPurchasePrice), (5, null));
    expect(merged[1].averageCostPrice, 77, reason: 'todavía sin pasar');
  });

  test('en vivo espera ítems y precios, y sigue los cambios de ambos',
      () async {
    final items = StreamController<List<InventoryItem>>();
    final costs = StreamController<Map<String, Map<String, dynamic>>>();
    final seen = <double?>[];
    final errors = <Object>[];
    final subscription = watchWithCosts(items.stream, costs.stream).listen(
        (list) => seen.add(list.single.averageCostPrice),
        onError: errors.add);
    items.add([priced('Lomo', cost: null)]);
    await pumpEventQueue();
    expect(seen, isEmpty);
    costs.add({
      'Lomo': {'averageCostPrice': 3}
    });
    await pumpEventQueue();
    costs.add({
      'Lomo': {'averageCostPrice': 4}
    });
    await pumpEventQueue();
    expect(seen, [3, 4]);
    costs.addError('sin permiso');
    await pumpEventQueue();
    expect(errors, ['sin permiso']);
    await subscription.cancel();
    expect((items.hasListener, costs.hasListener), (false, false));
  });

  test('la merma usa el costo guardado o, si falta, el actual', () {
    final items = {'Lomo': priced('Lomo', cost: 10)};
    expect(wasteLoss(waste({'itemId': 'Lomo', 'quantity': 2}), {'w': 5}, items),
        5);
    expect(wasteLoss(waste({'estimatedLoss': 8}), {}, items), 8);
    expect(wasteLoss(waste({'itemId': 'Lomo', 'quantity': 2}), {}, items), 20);
    expect(wasteLoss(waste({'itemId': 'otro', 'quantity': 2}), {}, items), 0);
  });

  group('por rol', () {
    late FakeFirestoreService firestore;
    late InventoryManagementProvider inventory;

    Future<AppConfigProvider> enter(UserRole role) async {
      SharedPreferences.setMockInitialValues({'app_language': 'es'});
      await initializeDateFormatting();
      firestore = FakeFirestoreService();
      final me = AppUser(
        uid: 'u',
        name: 'Ana',
        email: 'ana@x.com',
        role: UserRole.viewer,
        assignedRestaurants: ['r1'],
      );
      firestore.users['u'] = me;
      firestore.restaurants['r1'] = Restaurant(
        id: 'r1',
        name: 'R1',
        address: 'Calle 1',
        ownerId: role == UserRole.owner ? 'u' : 'otro',
        assignedUsers: ['u'],
        userRoles: {'u': role.toString()},
        joinCode: 'AAAAAA',
      );
      firestore.inventory['r1'] = {'Lomo': priced('Lomo')};
      final config = AppConfigProvider(FakeAuthService(), firestore);
      await config.syncAfterAuth(me);
      inventory = InventoryManagementProvider(firestore);
      await inventory.loadInventoryItems('r1', withCosts: config.canSeeCosts);
      return config;
    }

    Future<void> pump(
        WidgetTester tester, AppConfigProvider config, Widget home) async {
      tester.view.physicalSize = const Size(1500, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiProvider(
        key: UniqueKey(),
        providers: [
          Provider<AuthService>.value(value: FakeAuthService()),
          Provider<FirestoreService>.value(value: firestore),
          Provider<SharingService>.value(value: FakePrinter()),
          ChangeNotifierProvider.value(value: config),
          ChangeNotifierProvider.value(value: inventory),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(
              create: (_) => ProductCatalogProvider(firestore)),
          ChangeNotifierProvider(
              create: (_) =>
                  ReportingProvider(FirebaseReportingService(firestore))),
        ],
        child: MaterialApp(home: Scaffold(body: home)),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$home');
    }

    final money = find.textContaining(r'$');

    for (final role in UserRole.values.where((role) => const {
          UserRole.owner,
          UserRole.restaurantManager,
          UserRole.employee,
          UserRole.viewer,
        }.contains(role))) {
      final sees = role == UserRole.owner || role == UserRole.restaurantManager;
      testWidgets('$role ${sees ? 've' : 'no ve'} precios', (tester) async {
        final config = await enter(role);
        expect(config.canSeeCosts, sees);
        expect(inventory.inventoryItems.single.averageCostPrice,
            sees ? 77 : isNull);
        for (final screen in const [
          WebInventoryScreen(restaurantId: 'r1'),
          WebPurchasesScreen(restaurantId: 'r1'),
          WebReportsScreen(restaurantId: 'r1'),
          ExecutiveDashboardScreen(restaurantId: 'r1'),
        ]) {
          await pump(tester, config, screen);
          expect(money, sees ? findsWidgets : findsNothing, reason: '$screen');
        }
        await pump(tester, config, const WebReportsScreen(restaurantId: 'r1'));
        await tester.tap(find.text('Vencimientos'));
        await tester.pumpAndSettle();
        expect(money, sees ? findsWidgets : findsNothing);

        await pump(
            tester, config, const WebOperationsCount(restaurantId: 'r1'));
        if (role != UserRole.viewer) {
          await tester.enterText(find.byType(TextField).last, '1');
          await tester.pumpAndSettle();
        }
        expect(money, sees ? findsWidgets : findsNothing);

        await pump(tester, config, const ReportsScreen());
        expect(find.text('Valoración de inventario'),
            sees ? findsOneWidget : findsNothing);
        expect(find.text('Historial de movimientos'), findsOneWidget);
      });
    }

    testWidgets('el empleado recibe mercadería sin cargar precio',
        (tester) async {
      final config = await enter(UserRole.employee);
      await pump(tester, config, const WebPurchasesScreen(restaurantId: 'r1'));
      await tester.tap(find.text('Recibir'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Precio unitario'), findsNothing);
      await tester.tap(find.text('Ingresar stock'));
      await tester.pumpAndSettle();
      final stored = firestore.inventory['r1']!['Lomo']!;
      expect((stored.quantity, stored.averageCostPrice), (5, 77));
    });

    test('la merma de un empleado no lleva costos', () async {
      await enter(UserRole.employee);
      await inventory.recordWasteOrBreakage(
        item: inventory.inventoryItems.single,
        restaurantId: 'r1',
        lostQuantity: 1,
        reason: 'x',
        userEmail: 'ana@x.com',
      );
      final details = firestore.logs.single.details;
      expect(details['itemId'], 'Lomo');
      expect(details.keys.any(logCostFields.contains), isFalse);
    });
  });
}
