import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/area.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/inventory/inventory_list_screen.dart';
import 'package:mi_despensa_app/screens/reports/area_usage_report_screen.dart';
import 'package:mi_despensa_app/screens/settings/areas_screen.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_screen.dart';
import 'package:mi_despensa_app/screens/web/web_reports_screen.dart';
import 'package:mi_despensa_app/screens/web/web_settings_form.dart';
import 'package:mi_despensa_app/screens/web/web_settings_screen.dart';
import 'package:mi_despensa_app/screens/web/web_venue_menu.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/area_usage.dart';
import 'package:mi_despensa_app/utils/movement.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inventory_query_test.dart' show stockItem;
import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

const _kitchen = Area(id: 'k', name: 'Cocina');
const _bar = Area(id: 'b', name: 'Bar');

ActivityLogEntry _log(
  String id,
  double quantity, {
  Area area = _kitchen,
  String product = 'Arroz',
  String type = 'AREA_WITHDRAWAL',
}) =>
    ActivityLogEntry(
      id: id,
      timestamp: Timestamp.now(),
      eventType: type,
      restaurantId: 'r1',
      details: {
        'itemId': product,
        'productName': product,
        'quantity': quantity,
        'unit': 'kg',
        'areaId': area.id,
        'area': area.name,
      },
    );

void main() {
  late FakeFirestoreService firestore;
  late InventoryManagementProvider inventory;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_language': 'es'});
    await initializeDateFormatting();
    firestore = FakeFirestoreService();
    inventory = InventoryManagementProvider(firestore);
  });

  InventoryItem stored(String id) => firestore.inventory['r1']![id]!;

  group('cuentas', () {
    test('suma por área y producto, con el costo guardado o el actual', () {
      final rows = areaUsage(
        [
          _log('1', 2),
          _log('2', 1),
          _log('3', 4, area: _bar),
          _log('4', 1, product: 'Sin precio'),
          _log('5', 9, type: 'WASTE_OR_BREAKAGE'),
        ],
        areas: const [Area(id: 'k', name: 'Cocina central')],
        withCosts: true,
        recorded: const {'1': 10},
        itemsById: {'Arroz': stockItem('Arroz', cost: 3)},
      );
      expect([
        for (final r in rows) (r.area, r.product, r.quantity, r.value)
      ], [
        ('Bar', 'Arroz', 4, 12),
        ('Cocina central', 'Arroz', 3, 13),
        ('Cocina central', 'Sin precio', 1, null),
      ]);
      expect([for (final t in areaTotals(rows)) (t.name, t.value, t.times)],
          [('Cocina central', 13, 3), ('Bar', 12, 1)]);
    });

    test('sin permiso no hay costos', () {
      final rows = areaUsage([_log('1', 2)],
          areas: const [],
          withCosts: false,
          recorded: const {'1': 10},
          itemsById: {'Arroz': stockItem('Arroz', cost: 3)});
      expect(rows.single.value, isNull);
    });
  });

  group('retirar', () {
    test('descuenta, anota el área y no saca más de lo que hay', () async {
      await inventory.addInventoryItem(
          stockItem('Arroz', qty: 5, cost: 2), 'r1');
      Future<double> take(double quantity) => inventory.withdrawStock(
            item: inventory.inventoryItems.single,
            restaurantId: 'r1',
            quantity: quantity,
            area: _kitchen,
            userEmail: 'ana@x.com',
            userId: 'u',
          );
      expect(await take(2), 2);
      expect(stored('Arroz').quantity, 3);
      final log = firestore.logs.last;
      expect(log.eventType, 'AREA_WITHDRAWAL');
      expect(log.userId, 'u');
      expect(log.details, containsPair('area', 'Cocina'));
      expect(log.details, containsPair('estimatedLoss', 4));
      final movement = Movement(
          date: null,
          type: log.eventType,
          product: 'Arroz',
          user: 'u',
          details: log.details);
      expect(movement.stockChange, -2);
      expect(movement.describe('es'), 'Para Cocina');

      expect(await take(9), 3);
      expect(stored('Arroz').quantity, 0);
      expect(stored('Arroz').isOutOfService86, isTrue);
      expect(await take(1), 0);
      expect(firestore.logs.where((log) => log.eventType == 'AREA_WITHDRAWAL'),
          hasLength(2));
    });

    test('las sugeridas no se repiten y van en el idioma pedido', () async {
      firestore.areas['r1'] = [const Area(id: 'x', name: 'cocina')];
      inventory.startWatchingInventory('r1');
      await pumpEventQueue();
      expect(await inventory.addSuggestedAreas('r1', 'es'),
          suggestedAreaKeys.length - 1);
      await pumpEventQueue();
      expect(await inventory.addSuggestedAreas('r1', 'es'), 0);
      expect([for (final area in inventory.areas) area.name],
          contains(AppStrings.translate('es', 'area_breakfast')));
    });
  });

  group('pantallas', () {
    late AppConfigProvider config;

    Future<void> pump(
      WidgetTester tester,
      Widget screen, {
      UserRole role = UserRole.restaurantManager,
      Size size = const Size(1400, 900),
      List<Area> areas = const [_kitchen, _bar],
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      firestore.areas['r1'] = areas;
      firestore.restaurants['r1'] = Restaurant(
        id: 'r1',
        name: 'R1',
        companyId: 'c1',
        address: 'A',
        ownerId: 'o',
        assignedUsers: ['o', 'u'],
        userRoles: {'u': role.toString()},
      );
      firestore.inventory['r1'] = {
        for (final item in [
          stockItem('Arroz', qty: 20, cost: 2),
          stockItem('Harina', qty: 5),
          stockItem('Vacío', qty: 0),
        ])
          item.id: item,
      };
      config = AppConfigProvider(FakeAuthService(), firestore);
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
          ChangeNotifierProvider(
              create: (_) => ProductCatalogProvider(firestore)),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ],
        child: MaterialApp(home: screen),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final inDialog = find.byType(AlertDialog);
    Finder confirm() => find.descendant(
        of: inDialog, matching: find.widgetWithText(ElevatedButton, 'Retirar'));

    for (final (name, screen, size, role) in [
      (
        'web',
        const WebInventoryScreen(restaurantId: 'r1', now: DateTime.now)
            as Widget,
        const Size(1400, 900),
        UserRole.restaurantManager
      ),
      (
        'Android, un empleado',
        const InventoryListScreen() as Widget,
        const Size(390, 844),
        UserRole.employee
      ),
    ]) {
      testWidgets('$name: producto, cantidad y área; recuerda el área',
          (tester) async {
        await pump(tester, screen, size: size, role: role);
        await tap(tester, find.text('Retirar').first);
        expect(find.descendant(of: inDialog, matching: find.text('Vacío')),
            findsNothing);
        await tester.enterText(
            find.descendant(of: inDialog, matching: find.byType(TextField)),
            'arr');
        await tester.pumpAndSettle();
        await tap(
            tester,
            find.descendant(
                of: inDialog,
                matching: find.widgetWithText(ListTile, 'Arroz')));
        await tap(tester, find.byTooltip('+1'));
        await tap(tester, confirm());
        expect(find.text('Elige un área'), findsOneWidget);
        await tap(tester, find.widgetWithText(ChoiceChip, 'Cocina'));
        await tap(tester, confirm());
        expect(inDialog, findsNothing);
        expect(stored('Arroz').quantity, 18);
        expect(firestore.logs.single.details['area'], 'Cocina');
        expect(find.textContaining('de Arroz para Cocina'), findsOneWidget);
        expect(config.lastAreaId, 'k');

        await tap(tester, find.text('Retirar').first);
        await tap(
            tester,
            find.descendant(
                of: inDialog,
                matching: find.widgetWithText(ListTile, 'Harina')));
        await tester.enterText(
            find.descendant(of: inDialog, matching: find.byType(TextField)),
            '6');
        await tap(tester, confirm());
        expect(stored('Harina').quantity, 5);
        await tester.enterText(
            find.descendant(of: inDialog, matching: find.byType(TextField)),
            '1');
        await tap(tester, confirm());
        expect(stored('Harina').quantity, 4);
        expect(firestore.logs.last.details['areaId'], 'k');
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 10));
      });
    }

    testWidgets('un gerente y un empleado ven el nombre de su empresa',
        (tester) async {
      firestore.companyVenues['c1'] = const [
        CompanyVenue(id: 'r1', name: 'R1', companyName: 'Grupo'),
      ];
      await pump(
          tester,
          Scaffold(
              body: Center(
                  child:
                      WebVenueMenu(compact: true, canLeave: () async => true))),
          role: UserRole.restaurantManager);
      expect(
          tester.widget<Text>(find.byKey(const ValueKey('venue_company'))).data,
          'Grupo');
      await tester.pumpWidget(const SizedBox());
      await pump(tester, const InventoryListScreen(),
          size: const Size(390, 844), role: UserRole.employee);
      expect(find.text('R1 · Grupo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin áreas o como invitado no se ofrece retirar',
        (tester) async {
      await pump(tester, const InventoryListScreen(),
          size: const Size(390, 844), areas: []);
      expect(find.text('Retirar'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await pump(tester, const InventoryListScreen(),
          size: const Size(390, 844), role: UserRole.viewer);
      expect(find.text('Retirar'), findsNothing);
    });

    testWidgets('Android: crea, renombra y elimina áreas', (tester) async {
      await pump(tester, const AreasScreen(),
          size: const Size(390, 844), areas: []);
      await tap(tester, find.text('Añadir áreas sugeridas'));
      expect(firestore.areas['r1'], hasLength(suggestedAreaKeys.length));
      await tap(tester, find.text('Bar'));
      await tester.enterText(find.byType(TextField), 'Cocina');
      await tap(tester, find.text('Guardar'));
      expect(find.text('Ya existe un área así'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Bar del lago');
      await tap(tester, find.text('Guardar'));
      expect(find.text('Bar del lago'), findsOneWidget);
      await tap(tester, find.byTooltip('Eliminar').first);
      await tap(tester, find.widgetWithText(ElevatedButton, 'Eliminar'));
      expect(find.text('Bar del lago'), findsNothing);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('web: Ajustes agrega y elimina áreas', (tester) async {
      await pump(tester, WebSettingsScreen(form: WebFormController()));
      await tap(tester, find.text('Áreas').first);
      await tap(tester, find.text('Nueva área').first);
      await tester.enterText(
          find.byKey(const ValueKey('field_name')), 'Terraza');
      await tap(tester, find.text('Guardar'));
      expect(firestore.areas['r1'], hasLength(3));
      await tap(tester, find.text('Terraza').first);
      await tap(tester, find.text('Eliminar'));
      await tap(tester, find.widgetWithText(ElevatedButton, 'Eliminar'));
      expect(firestore.areas['r1'], hasLength(2));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 10));
    });

    for (final role in [UserRole.restaurantManager, UserRole.employee]) {
      final sees = role == UserRole.restaurantManager;
      testWidgets('el reporte ${sees ? 'muestra' : 'esconde'} plata a $role',
          (tester) async {
        firestore.logs
          ..clear()
          ..addAll([_log('1', 2), _log('2', 3, area: _bar)]);
        await pump(tester,
            const WebReportsScreen(restaurantId: 'r1', now: DateTime.now),
            role: role);
        await tap(tester, find.text('Consumo por área'));
        expect(find.text('2 kg'), findsOneWidget);
        expect(find.textContaining(RegExp(r'\$4\b')),
            sees ? findsWidgets : findsNothing);
        await tap(tester, find.text('BAR'));
        expect(find.text('2 kg'), findsNothing);
        expect(find.text('3 kg'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        await pump(tester, const AreaUsageReportScreen(restaurantId: 'r1'),
            size: const Size(390, 844), role: role);
        await tap(tester, find.text('Cocina'));
        expect(find.text('2 kg'), findsOneWidget);
        expect(find.textContaining(RegExp(r'\$4\b')),
            sees ? findsWidgets : findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
