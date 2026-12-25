import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/stock_request.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/inventory/inventory_list_screen.dart';
import 'package:mi_despensa_app/screens/operations/operations_hub_screen.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_screen.dart';
import 'package:mi_despensa_app/screens/web/web_operations_screen.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/movement.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

const _bar = CompanyVenue(id: 'bar', name: 'Bar');
const _hotel = CompanyVenue(id: 'hotel', name: 'Hotel');

InventoryItem _plates(
  String id, {
  double quantity = 10,
  double? cost,
  String unit = 'u',
  String? locationId,
  DateTime? expiry,
  bool is86 = false,
}) =>
    InventoryItem(
      id: id,
      productId: 'platos',
      productName: 'Platos',
      productUnit: 'u',
      quantity: quantity,
      inventoryUnit: unit,
      minimumStockLevel: 2,
      averageCostPrice: cost,
      lastPurchasePrice: cost,
      locationId: locationId,
      expiryDate: expiry == null ? null : Timestamp.fromDate(expiry),
      technicalNotes: 'Frágil',
      isOutOfService86: is86,
      onShoppingList: true,
      lastUpdated: Timestamp.now(),
    );

final _user = AppUser(
    uid: 'u',
    name: 'Leo',
    email: 'leo@test.com',
    role: UserRole.viewer,
    assignedRestaurants: ['hotel', 'bar']);

void main() {
  late FakeFirestoreService firestore;

  setUpAll(initializeDateFormatting);

  setUp(() {
    SharedPreferences.setMockInitialValues({'app_language': 'es'});
    firestore = FakeFirestoreService();
    firestore.companyVenues['c1'] = [_hotel, _bar];
    firestore.locations['bar'] = {
      'barra':
          InventoryLocation(id: 'barra', name: 'Barra', restaurantId: 'bar'),
      'cava': InventoryLocation(id: 'cava', name: 'Cava', restaurantId: 'bar'),
    };
  });

  void addVenues(UserRole role) {
    for (final venue in [_hotel, _bar]) {
      firestore.restaurants[venue.id] = Restaurant(
        id: venue.id,
        name: venue.name,
        address: 'A',
        companyId: 'c1',
        ownerId: '',
        assignedUsers: ['u'],
        userRoles: {'u': role.toString()},
      );
    }
  }

  Future<InventoryManagementProvider> watch(String venueId,
      {bool withCosts = true}) async {
    final provider = InventoryManagementProvider(firestore)
      ..startWatchingInventory(venueId, withCosts: withCosts);
    addTearDown(provider.dispose);
    await provider.loadLocationsForRestaurant(venueId);
    await pumpEventQueue();
    return provider;
  }

  Future<StockTransfer> send(InventoryItem item, double quantity) async {
    firestore.inventory['hotel'] = {item.id: item};
    final hotel = await watch('hotel');
    await hotel.sendTransfer(
      item: item,
      restaurantId: 'hotel',
      restaurantName: 'Hotel',
      to: _bar,
      quantity: quantity,
      note: ' ',
      user: _user,
      userName: 'Leo',
    );
    return firestore.transfers.values.single;
  }

  Future<void> receive(StockTransfer transfer, double quantity,
      {InventoryItem? into,
      String? locationId,
      bool withCosts = true,
      double returned = 0}) async {
    final bar = await watch('bar', withCosts: withCosts);
    await bar.receiveTransfer(
      transfer: transfer,
      receivedQuantity: quantity,
      returnedQuantity: returned,
      into: into,
      locationId: locationId,
      user: _user,
      userName: 'Leo',
    );
  }

  InventoryItem stored(String venue, String id) =>
      firestore.inventory[venue]![id]!;

  group('envíos', () {
    setUp(() => addVenues(UserRole.restaurantManager));

    test('sale del origen, viaja con su costo y espera en el destino',
        () async {
      final transfer = await send(_plates('p', cost: 3), 4);
      expect(stored('hotel', 'p').quantity, 6);
      expect(stored('hotel', 'p').isOutOfService86, isFalse);
      expect(transfer.note, isNull);
      expect(firestore.itemCosts[transfer.id]!['averageCostPrice'], 3);
      expect(transfer.toMap().toString(), isNot(contains('CostPrice')));

      final bar = await watch('bar');
      expect(bar.incomingTransfers.single.id, transfer.id);
      expect(bar.otherVenues.single.name, 'Hotel');
      expect((await watch('hotel')).incomingTransfers, isEmpty);
    });

    test('mandar todo lo marca agotado; mandar de más no se puede', () async {
      await send(_plates('p'), 10);
      expect(stored('hotel', 'p').isOutOfService86, isTrue);
      await expectLater(send(_plates('p'), 11), throwsException);
      expect(stored('hotel', 'p').quantity, 10);
    });

    test('el precio no viaja a un local con otra moneda', () async {
      firestore.companyVenues['c1'] = [
        const CompanyVenue(id: 'hotel', name: 'Hotel', currency: 'CHF'),
        _bar,
      ];
      final transfer = await send(_plates('p', cost: 3), 4);
      expect(firestore.itemCosts[transfer.id], isNull);
    });

    test('un producto nuevo entra con lo contado y sin datos del origen',
        () async {
      final transfer = await send(_plates('p', locationId: 'x'), 4);
      await receive(transfer, 3, locationId: 'barra');
      final item = stored('bar', transfer.id);
      expect((item.quantity, item.locationId), (3, 'barra'));
      expect((item.productId, item.technicalNotes), ('platos', 'Frágil'));
      expect((item.onShoppingList, item.minimumStockLevel), (false, 0));
      expect(firestore.transfers[transfer.id]!.missing, 1);

      final log = firestore.logs.last;
      final movement = Movement(
          date: null,
          type: log.eventType,
          product: 'Platos',
          user: 'Leo',
          details: log.details);
      expect(movement.stockChange, 3);
      expect(
          movement.describe('es'), 'Recibido de Hotel: enviaron 4, faltaron 1');
    });

    test('sumado a lo que ya había: promedia el costo y vence lo primero',
        () async {
      final soon = DateTime(2027, 1, 10), later = DateTime(2027, 3, 1);
      firestore.inventory['bar'] = {
        'b': _plates('b', quantity: 6, cost: 2, expiry: later, is86: true),
      };
      final transfer = await send(_plates('p', cost: 5, expiry: soon), 3);
      await receive(transfer, 3, into: stored('bar', 'b'));
      final item = stored('bar', 'b');
      expect((item.quantity, item.averageCostPrice), (9, 3));
      expect(item.expiryDate!.toDate(), soon);
      expect(item.isOutOfService86, isFalse);
      expect(firestore.inventory['bar'], hasLength(1));
    });

    test('quien no ve precios suma sin tocarlos', () async {
      firestore.inventory['bar'] = {'b': _plates('b', quantity: 6, cost: 2)};
      final transfer = await send(_plates('p', cost: 5), 3);
      await receive(transfer, 3, into: stored('bar', 'b'), withCosts: false);
      expect(stored('bar', 'b').averageCostPrice, 2);
    });

    test('si no llegó nada, se cierra sin crear stock', () async {
      final transfer = await send(_plates('p'), 4);
      await receive(transfer, 0);
      expect(firestore.inventory['bar'] ?? const {}, isEmpty);
      expect(firestore.transfers[transfer.id]!.missing, 4);
      await expectLater(receive(transfer, 5), throwsException);
    });

    test('solo se suma a lo contado en la misma unidad', () async {
      firestore.inventory['bar'] = {
        'cajas': _plates('cajas', unit: 'cajas'),
        'b': _plates('b'),
      };
      final transfer = await send(_plates('p'), 4);
      final bar = await watch('bar');
      expect(bar.matchesFor(transfer).map((i) => i.id), ['b']);
    });

    test('cancelar devuelve el stock, aunque hayan borrado el artículo',
        () async {
      Future<void> cancel(StockTransfer transfer) async =>
          (await watch('hotel'))
              .cancelTransfer(transfer: transfer, user: _user, userName: 'Leo');

      await cancel(await send(_plates('p'), 10));
      expect(stored('hotel', 'p').quantity, 10);
      expect(stored('hotel', 'p').isOutOfService86, isFalse);
      expect(
          firestore.transfers.values.single.status, TransferStatus.cancelled);

      firestore.transfers.clear();
      final transfer = await send(_plates('p'), 4);
      firestore.inventory['hotel']!.clear();
      await cancel(transfer);
      expect(stored('hotel', 'p').quantity, 4);
    });

    test('un equipo en uso llega libre y uno roto sigue en taller', () async {
      EquipmentStatus? arrived(EquipmentStatus status) =>
          StockTransfer.fromMap({
            'item': StockTransfer.itemDataOf(
                _plates('p').copyWith(equipmentStatus: status)),
          }, 't')
              .toItem(id: 't', quantity: 1)
              .equipmentStatus;
      expect(arrived(EquipmentStatus.inUse), EquipmentStatus.available);
      expect(arrived(EquipmentStatus.maintenance), EquipmentStatus.maintenance);
    });

    test('un envío guardado vuelve igual', () async {
      final transfer = await send(_plates('p'), 4);
      final closed = transfer.close(TransferStatus.received,
          by: 'x', byName: 'X', receivedQuantity: 2);
      for (final t in [transfer, closed]) {
        expect(StockTransfer.fromMap(t.toMap(), t.id).toMap(), t.toMap());
      }
    });
  });

  group('devoluciones', () {
    setUp(() => addVenues(UserRole.restaurantManager));
    StockTransfer back() =>
        firestore.transfers.values.singleWhere((t) => t.isReturn);

    test('lo que no hace falta vuelve al origen y no es un faltante', () async {
      final transfer = await send(_plates('p'), 4);
      await receive(transfer, 4, locationId: 'barra', returned: 2);
      expect(stored('bar', transfer.id).quantity, 2);
      final closed = firestore.transfers[transfer.id]!;
      expect((closed.missing, closed.returnId), (0, back().id));
      expect(
        (back().fromVenueId, back().toVenueId, back().quantity),
        ('bar', 'hotel', 2),
      );
      expect(
          Movement(
            date: null,
            type: firestore.logs.last.eventType,
            product: 'Platos',
            user: 'Leo',
            details: firestore.logs.last.details,
          ).describe('es'),
          'Recibido de Hotel · Devolvió 2');

      // Hotel lo suma recién cuando lo cuenta.
      expect(stored('hotel', 'p').quantity, 6);
      final hotel = await watch('hotel');
      await hotel.receiveTransfer(
        transfer: back(),
        receivedQuantity: 2,
        into: hotel.matchesFor(back()).single,
        user: _user,
        userName: 'Leo',
      );
      expect(stored('hotel', 'p').quantity, 8);
    });

    test('uno se perdió, otro vuelve', () async {
      final transfer = await send(_plates('p'), 4);
      await receive(transfer, 3, locationId: 'barra', returned: 1);
      expect(stored('bar', transfer.id).quantity, 2);
      expect(firestore.transfers[transfer.id]!.missing, 1);
      expect(back().quantity, 1);
    });

    test('se puede devolver todo, y arrepentirse', () async {
      final transfer = await send(_plates('p'), 4);
      await receive(transfer, 4, returned: 4);
      expect(firestore.inventory['bar']?[transfer.id], isNull);
      final bar = await watch('bar');
      await bar.cancelTransfer(transfer: back(), user: _user, userName: 'Leo');
      expect(stored('bar', transfer.id).quantity, 4);
    });

    test('no se devuelve más de lo que llegó', () async {
      final transfer = await send(_plates('p'), 4);
      await expectLater(receive(transfer, 3, returned: 4), throwsException);
      for (final t in [
        transfer,
        transfer.returning(
            id: 'v', quantity: 1, itemId: 'p', by: 'u', byName: 'Leo'),
        transfer.close(TransferStatus.received,
            by: 'u',
            byName: 'Leo',
            receivedQuantity: 4,
            returnedQuantity: 1,
            returnId: 'v'),
      ]) {
        expect(StockTransfer.fromMap(t.toMap(), t.id).toMap(), t.toMap());
      }
    });
  });

  test('un ADMIN deja a mano los nombres de sus locales', () async {
    final config = AppConfigProvider(FakeAuthService(), firestore);
    await config.syncAfterAuth(_user);
    await config.createCompany('Grupo');
    final id = config.companies.single.id;
    await config.createVenue(id, name: 'Sur', address: 'A');
    await config.createVenue(id, name: 'Norte', address: 'A');
    expect(firestore.companyVenues[id]!.map((v) => v.name), ['Norte', 'Sur']);
    expect(firestore.companyVenues[id]!.first.companyName, 'Grupo');
    await config.updateRestaurantDetails(
        config.selectedRestaurant!.copyWith(name: 'Este'));
    expect(firestore.companyVenues[id]!.map((v) => v.name), ['Este', 'Sur']);
  });

  group('pantallas', () {
    Future<InventoryManagementProvider> pump(
      WidgetTester tester,
      String venueId,
      UserRole role,
      Widget home, {
      Size size = const Size(1400, 900),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addVenues(role);
      final config = AppConfigProvider(FakeAuthService(), firestore);
      await config.syncAfterAuth(_user);
      await config.setSelectedRestaurant(firestore.restaurants[venueId]);
      final inventory = InventoryManagementProvider(firestore)
        ..startWatchingInventory(venueId, withCosts: config.canSeeCosts);
      await inventory.loadLocationsForRestaurant(venueId);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: config),
          ChangeNotifierProvider.value(value: inventory),
          ChangeNotifierProvider(
              create: (_) => ProductCatalogProvider(firestore)),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
          Provider<FirestoreService>.value(value: firestore),
        ],
        child: MaterialApp(home: Scaffold(body: home)),
      ));
      await tester.pumpAndSettle();
      return inventory;
    }

    StockTransfer pending() => StockTransfer(
          id: 't',
          fromVenueId: 'hotel',
          fromVenueName: 'Hotel',
          toVenueId: 'bar',
          toVenueName: 'Bar',
          itemId: 'p',
          productId: 'platos',
          productName: 'Platos',
          unit: 'u',
          quantity: 4,
          item: StockTransfer.itemDataOf(_plates('p')),
          sentBy: 'u',
          sentByName: 'Leo',
          sentAt: Timestamp.now(),
        );

    testWidgets('un gerente envía lo marcado en Inventario', (tester) async {
      firestore.inventory['hotel'] = {'p': _plates('p')};
      await pump(tester, 'hotel', UserRole.restaurantManager,
          const WebInventoryScreen(restaurantId: 'hotel'));
      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar a otro local'));
      await tester.pumpAndSettle();
      expect(find.text('Bar'), findsOneWidget);

      Future<void> submit(String quantity) async {
        await tester.enterText(
            find.widgetWithText(TextField, 'Platos'), quantity);
        await tester.tap(find.text('Enviar'));
        await tester.pumpAndSettle();
      }

      await submit('11');
      expect(firestore.transfers, isEmpty);
      await submit('2,5');
      expect(firestore.transfers.values.single.quantity, 2.5);
      expect(find.text('1 artículo en camino a Bar.'), findsOneWidget);
      expect(find.text('Enviar a otro local'), findsNothing);
    });

    testWidgets('un empleado o un local solo no ven Enviar', (tester) async {
      firestore.inventory['hotel'] = {'p': _plates('p')};
      const screen = WebInventoryScreen(restaurantId: 'hotel');
      Future<void> expectNoSend(UserRole role) async {
        await pump(tester, 'hotel', role, screen);
        await tester.tap(find.byType(Checkbox).last);
        await tester.pumpAndSettle();
        expect(find.text('Enviar a Compras'), findsOneWidget);
        expect(find.text('Enviar a otro local'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }

      await expectNoSend(UserRole.employee);
      firestore.companyVenues['c1'] = [_hotel];
      await expectNoSend(UserRole.restaurantManager);
    });

    group('pedidos', () {
      StockRequest request() => StockRequest(
            id: 'r',
            fromVenueId: 'hotel',
            fromVenueName: 'Hotel',
            toVenueId: 'bar',
            toVenueName: 'Bar',
            productId: 'platos',
            productName: 'Platos',
            unit: 'u',
            quantity: 12,
            note: 'Para el sábado',
            requestedBy: 'x',
            requestedByName: 'Eva',
            requestedAt: Timestamp.now(),
          );

      Future<void> tap(WidgetTester tester, Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      testWidgets('un gerente ve toda la empresa y le pide a otro local',
          (tester) async {
        firestore.inventory['hotel'] = {
          'p': _plates('p', quantity: 30, cost: 3),
          'q': _plates('q'),
        };
        await pump(tester, 'bar', UserRole.restaurantManager,
            const WebInventoryScreen(restaurantId: 'bar'));
        // Aunque este local todavía no tenga nada.
        await tap(tester, find.text('Toda la empresa'));
        expect(find.text('40 u'), findsNWidgets(2));

        await tap(tester, find.text('Pedir a otro local'));
        expect(find.text('Hotel · Hay 40 u'), findsOneWidget);
        Future<void> submit(String quantity) async {
          await tester.enterText(
              find.widgetWithText(TextField, '¿Cuánto necesitas?'), quantity);
          await tap(tester,
              find.widgetWithText(ElevatedButton, 'Pedir a otro local'));
        }

        await submit('41');
        expect(firestore.requests, isEmpty);
        await submit('12');
        final sent = firestore.requests.values.single;
        expect(
          (sent.fromVenueId, sent.toVenueId, sent.quantity, sent.status),
          ('hotel', 'bar', 12, RequestStatus.open),
        );
        // No se movió nada y no se puede pedir dos veces.
        expect(stored('hotel', 'p').quantity, 30);
        expect(find.text('YA PEDIDO'), findsOneWidget);
        expect(find.text('Pedir a otro local'), findsNothing);
      });

      testWidgets('un empleado o un local solo no ven la empresa',
          (tester) async {
        firestore.inventory['bar'] = {'p': _plates('p')};
        const screen = WebInventoryScreen(restaurantId: 'bar');
        await pump(tester, 'bar', UserRole.employee, screen);
        expect(find.text('Toda la empresa'), findsNothing);
        await tester.pumpWidget(const SizedBox());
        firestore.companyVenues['c1'] = [_bar];
        await pump(tester, 'bar', UserRole.restaurantManager, screen);
        expect(find.text('Toda la empresa'), findsNothing);
      });

      testWidgets('avisa si no se pudo cargar y deja volver', (tester) async {
        firestore.companyStockError = Exception('sin permiso');
        firestore.inventory['bar'] = {'p': _plates('p')};
        await pump(tester, 'bar', UserRole.restaurantManager,
            const WebInventoryScreen(restaurantId: 'bar'));
        await tap(tester, find.text('Toda la empresa'));
        expect(find.text('No se pudo cargar el stock de la empresa'),
            findsOneWidget);
        firestore.companyStockError = null;
        await tap(tester, find.text('Actualizar'));
        expect(find.text('10 u'), findsNWidgets(2));
        await tap(tester, find.text('Este local'));
        expect(find.text('Con stock'.toUpperCase()), findsOneWidget);
      });

      testWidgets('el otro local acepta y sale el envío', (tester) async {
        firestore.inventory['hotel'] = {
          'p': _plates('p', quantity: 4),
          'q': _plates('q', quantity: 10),
          'cero': _plates('cero', quantity: 0),
        };
        firestore.requests['r'] = request();
        await pump(tester, 'hotel', UserRole.restaurantManager,
            const WebOperationsScreen(restaurantId: 'hotel'));
        await tap(tester, find.text('Entre locales (1)'));
        expect(find.text('POR RESPONDER'), findsOneWidget);

        await tap(tester, find.text('Enviar'));
        expect(find.text('Bar pide 12 u (Eva).'), findsOneWidget);
        // Propone lo que hay donde más hay.
        expect(find.widgetWithText(TextField, '10'), findsOneWidget);
        await tester.enterText(find.widgetWithText(TextField, '10'), '8');
        await tap(tester, find.widgetWithText(ElevatedButton, 'Enviar'));

        final transfer = firestore.transfers.values.single;
        expect((transfer.itemId, transfer.toVenueId, transfer.quantity),
            ('q', 'bar', 8));
        expect(transfer.note, 'Para el sábado');
        expect(stored('hotel', 'q').quantity, 2);
        final closed = firestore.requests['r']!;
        expect((closed.status, closed.transferId),
            (RequestStatus.accepted, transfer.id));
        expect(find.text('ACEPTADO'), findsOneWidget);
        expect(find.text('Entre locales'), findsOneWidget);
      });

      testWidgets('se rechaza, y quien pidió puede cancelar', (tester) async {
        firestore.requests['r'] = request();
        const screen = WebOperationsScreen(restaurantId: 'hotel');
        await pump(tester, 'hotel', UserRole.restaurantManager, screen);
        await tap(tester, find.text('Entre locales (1)'));
        await tap(tester, find.text('Rechazar'));
        await tap(tester, find.widgetWithText(ElevatedButton, 'Rechazar'));
        expect(firestore.requests['r']!.status, RequestStatus.declined);
        expect(firestore.transfers, isEmpty);
        await tester.pumpWidget(const SizedBox());

        firestore.requests['r'] = request();
        await pump(tester, 'bar', UserRole.restaurantManager,
            const WebOperationsScreen(restaurantId: 'bar'));
        // Espera al otro local: acá no hay nada por hacer.
        await tap(tester, find.text('Entre locales'));
        await tap(tester, find.text('Cancelar pedido'));
        expect(firestore.requests['r']!.status, RequestStatus.cancelled);
      });

      testWidgets('un empleado los ve pero no responde', (tester) async {
        firestore.requests['r'] = request();
        await pump(tester, 'hotel', UserRole.employee,
            const WebOperationsScreen(restaurantId: 'hotel'));
        await tap(tester, find.text('Entre locales'));
        expect(find.text('Platos'), findsOneWidget);
        expect(find.text('Rechazar'), findsNothing);
      });

      group('en Android', () {
        const phone = Size(400, 850);

        testWidgets('un gerente pide desde Inventario y puede cancelar',
            (tester) async {
          firestore.inventory['hotel'] = {'p': _plates('p', quantity: 40)};
          await pump(tester, 'bar', UserRole.restaurantManager,
              const InventoryListScreen(),
              size: phone);
          // Aunque este local todavía no tenga nada.
          await tap(tester, find.text('Toda la empresa'));
          expect(find.text('Hotel: 40 u'), findsOneWidget);
          await tap(tester, find.text('Pedir a otro local'));
          await tester.enterText(
              find.widgetWithText(TextField, '¿Cuánto necesitas?'), '4');
          await tap(tester,
              find.widgetWithText(ElevatedButton, 'Pedir a otro local'));
          final sent = firestore.requests.values.single;
          expect((sent.fromVenueId, sent.toVenueId, sent.quantity),
              ('hotel', 'bar', 4));
          expect(find.text('Ya pedido'), findsOneWidget);
          expect(find.text('Pedir a otro local'), findsNothing);
          await tester.pumpWidget(const SizedBox());

          await pump(tester, 'bar', UserRole.restaurantManager,
              const OperationsHubScreen(initialTab: 5),
              size: phone);
          expect(find.text('Rechazar'), findsNothing);
          await tap(tester, find.text('Cancelar pedido'));
          expect(
              firestore.requests.values.single.status, RequestStatus.cancelled);
        });

        testWidgets('el aviso lleva al pedido, se acepta y sale el envío',
            (tester) async {
          firestore.inventory['hotel'] = {'p': _plates('p', quantity: 40)};
          firestore.requests['r'] = request();
          await pump(tester, 'hotel', UserRole.restaurantManager,
              const InventoryListScreen(),
              size: phone);
          await tap(tester, find.text('1 por responder a otros locales'));
          expect(find.text('Para el sábado'), findsOneWidget);
          await tap(tester, find.text('Enviar'));
          await tap(tester, find.widgetWithText(ElevatedButton, 'Enviar').last);
          expect(firestore.transfers.values.single.quantity, 12);
          expect(stored('hotel', 'p').quantity, 28);
          expect(firestore.requests['r']!.status, RequestStatus.accepted);
          expect(find.text('En camino'), findsOneWidget);
          expect(find.text('Aceptado'), findsOneWidget);
        });

        testWidgets('se rechaza', (tester) async {
          firestore.requests['r'] = request();
          await pump(tester, 'hotel', UserRole.restaurantManager,
              const OperationsHubScreen(initialTab: 5),
              size: phone);
          await tap(tester, find.text('Rechazar'));
          await tap(tester, find.widgetWithText(ElevatedButton, 'Rechazar'));
          expect(firestore.requests['r']!.status, RequestStatus.declined);
        });

        testWidgets('un empleado no pide ni responde', (tester) async {
          firestore.requests['r'] = request();
          await pump(
              tester, 'hotel', UserRole.employee, const InventoryListScreen(),
              size: phone);
          expect(find.text('Toda la empresa'), findsNothing);
          expect(find.text('1 por responder a otros locales'), findsNothing);
          await tester.pumpWidget(const SizedBox());
          await pump(tester, 'hotel', UserRole.employee,
              const OperationsHubScreen(initialTab: 5),
              size: phone);
          expect(find.text('12 u · Platos'), findsOneWidget);
          expect(find.text('Rechazar'), findsNothing);
        });

        testWidgets('avisa si no se pudo cargar y deja reintentar',
            (tester) async {
          firestore.companyStockError = Exception('sin permiso');
          firestore.inventory['hotel'] = {'p': _plates('p')};
          await pump(tester, 'bar', UserRole.restaurantManager,
              const InventoryListScreen(),
              size: phone);
          await tap(tester, find.text('Toda la empresa'));
          expect(find.text('No se pudo cargar el stock de la empresa'),
              findsOneWidget);
          firestore.companyStockError = null;
          await tap(tester, find.text('Actualizar'));
          expect(find.text('Hotel: 10 u'), findsOneWidget);
        });
      });

      test('se guarda y se lee igual', () {
        for (final r in [
          request(),
          request().close(RequestStatus.accepted,
              by: 'u', byName: 'Leo', transferId: 't'),
        ]) {
          expect(StockRequest.fromMap(r.toMap(), r.id).toMap(), r.toMap());
        }
      });
    });

    testWidgets('un empleado recibe en la web y avisa lo que falta',
        (tester) async {
      firestore.transfers['t'] = pending();
      await pump(tester, 'bar', UserRole.employee,
          const WebOperationsScreen(restaurantId: 'bar'));
      await tester.tap(find.text('Entre locales (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Recibir'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.widgetWithText(TextField, '¿Cuánto llegó?'), '3');
      await tester.pump();
      expect(find.textContaining('Faltan 1 u'), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Recibir'));
      await tester.pumpAndSettle();
      expect(find.text('Elige dónde se guarda.'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cava').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Recibir'));
      await tester.pumpAndSettle();
      expect(stored('bar', 't').locationId, 'cava');
      expect(find.text('FALTÓ 1 U'), findsOneWidget);
      expect(find.text('Entre locales'), findsOneWidget);
    });

    testWidgets('un empleado se queda con 2 de 4 y devuelve el resto',
        (tester) async {
      firestore.transfers['t'] = pending();
      firestore.inventory['bar'] = {'b': _plates('b', locationId: 'barra')};
      await pump(tester, 'bar', UserRole.employee,
          const WebOperationsScreen(restaurantId: 'bar'));
      await tester.tap(find.text('Entre locales (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Recibir'));
      await tester.pumpAndSettle();
      Finder field(String label) => find.widgetWithText(TextField, label);
      // Lo que se quedan sigue a lo que llegó hasta que se lo cambia.
      await tester.enterText(field('¿Cuánto llegó?'), '3');
      await tester.pump();
      expect(find.textContaining('Vuelven'), findsNothing);
      await tester.enterText(field('¿Cuánto llegó?'), '4');
      await tester.enterText(field('¿Con cuánto te quedas?'), '2');
      await tester.pumpAndSettle();
      expect(find.text('Vuelven 2 u a Hotel.'), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Recibir'));
      await tester.pumpAndSettle();
      expect(stored('bar', 'b').quantity, 12);
      expect(find.text('DEVOLVIÓ 2 U'), findsOneWidget);
      expect(find.text('EN CAMINO DE VUELTA'), findsOneWidget);
    });

    testWidgets('en Android se recibe y se cancela', (tester) async {
      firestore.transfers['t'] = pending();
      firestore.inventory['hotel'] = {'p': _plates('p', quantity: 6)};
      const size = Size(400, 850);
      await pump(tester, 'bar', UserRole.employee,
          const OperationsHubScreen(initialTab: 5),
          size: size);
      expect(find.text('Recibir'), findsOneWidget);
      expect(find.text('Cancelar envío'), findsNothing);
      await tester.pumpWidget(const SizedBox());

      await pump(tester, 'hotel', UserRole.restaurantManager,
          const OperationsHubScreen(initialTab: 5),
          size: size);
      expect(find.text('Recibir'), findsNothing);
      await tester.tap(find.text('Cancelar envío'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Cancelar envío'));
      await tester.pumpAndSettle();
      expect(stored('hotel', 'p').quantity, 10);
      expect(find.text('Cancelado'), findsOneWidget);
    });
  });
}
