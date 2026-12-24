import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/stock_transfer.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/screens/web/web_company_screen.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/company_summary.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

final _now = DateTime(2026, 5, 20, 12);

InventoryItem _item(String id, String product, double quantity,
        {double cost = 2, String unit = 'kg', DateTime? expiry}) =>
    InventoryItem(
      id: id,
      productId: product,
      productName: product,
      productUnit: unit,
      quantity: quantity,
      inventoryUnit: unit,
      minimumStockLevel: 5,
      averageCostPrice: cost,
      expiryDate: expiry == null ? null : Timestamp.fromDate(expiry),
      onShoppingList: false,
      lastUpdated: Timestamp.now(),
    );

StockTransfer _transfer(String id, {double? received}) => StockTransfer(
      id: id,
      fromVenueId: 'hotel',
      fromVenueName: 'Hotel',
      toVenueId: 'bar',
      toVenueName: 'Bar',
      itemId: 'h1',
      productId: 'Limón',
      productName: 'Limón',
      unit: 'kg',
      quantity: 4,
      status: received == null ? TransferStatus.sent : TransferStatus.received,
      receivedQuantity: received,
      sentBy: 'u',
      sentByName: 'Leo',
      sentAt: Timestamp.fromDate(_now),
    );

void main() {
  late FakeFirestoreService firestore;

  setUpAll(initializeDateFormatting);

  setUp(() {
    SharedPreferences.setMockInitialValues({'app_language': 'es'});
    firestore = FakeFirestoreService();
    final admin = AppUser(
        uid: 'u',
        name: 'Leo',
        role: UserRole.viewer,
        assignedRestaurants: const []);
    firestore.companies['c1'] =
        Company(id: 'c1', name: 'Grupo Sol', admins: [admin]);
    for (final (id, name, company) in [
      ('bar', 'Bar', 'c1'),
      ('hotel', 'Hotel', 'c1'),
      ('ajeno', 'Ajeno', 'c2'),
    ]) {
      firestore.restaurants[id] = Restaurant(
        id: id,
        name: name,
        address: 'A',
        companyId: company,
        ownerId: '',
        assignedUsers: const [],
        userRoles: const {},
        currency: id == 'bar' ? 'EUR' : 'CHF',
      );
    }
    firestore.inventory['bar'] = {
      'b1': _item('b1', 'Limón', 0),
      'b2': _item('b2', 'Gin', 3, unit: 'botellas', cost: 10),
    };
    firestore.inventory['hotel'] = {
      'h1': _item('h1', 'Limón', 6, expiry: DateTime(2026, 5, 22)),
      'h2': _item('h2', 'Limón', 1.5),
      'h3': _item('h3', 'Gin', 2, unit: 'cajas', cost: 60),
    };
    firestore.inventory['ajeno'] = {'x': _item('x', 'Limón', 99)};
    firestore.logs.add(ActivityLogEntry(
      id: 'm',
      timestamp: Timestamp.fromDate(_now.subtract(const Duration(days: 3))),
      eventType: 'WASTE_OR_BREAKAGE',
      details: const {'itemId': 'h1', 'quantity': 3},
      restaurantId: 'hotel',
    ));
    for (final transfer in [
      _transfer('camino'),
      _transfer('falto', received: 1),
      _transfer('bien', received: 4),
    ]) {
      firestore.transfers[transfer.id] = transfer;
    }
  });

  Future<CompanySummary> load() => CompanySummary.load(firestore,
      [firestore.restaurants['bar']!, firestore.restaurants['hotel']!], _now);

  test('suma cada local y no mezcla monedas', () async {
    final summary = await load();
    final [bar, hotel] = summary.venues;
    expect((bar.value, hotel.value), (30, 135));
    expect((bar.wasteCost, hotel.wasteCost), (0, 6));
    expect((bar.incoming, hotel.incoming), (1, 0));
    expect(summary.totals((v) => v.value), {'EUR': 30, 'CHF': 135});
    expect(summary.count(StockFilter.out), 1);
    expect(summary.count(StockFilter.low), 3);
    expect(summary.count(StockFilter.expiring), 1);
  });

  test('junta el producto de todos los locales, por unidad', () async {
    final summary = await load();
    final [limon] = summary.products('limon');
    expect(limon.quantities, {'bar': 0, 'hotel': 7.5});
    expect(limon.total, 7.5);
    expect(summary.products('gin').map((p) => p.unit), {'botellas', 'cajas'});
  });

  test('de los envíos quedan los pendientes y los que faltó algo', () async {
    final summary = await load();
    expect(summary.transfers.map((t) => t.id).toSet(), {'camino', 'falto'});
  });

  testWidgets('el ADMIN ve sus locales, busca un producto y abre un local',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final config = AppConfigProvider(FakeAuthService(), firestore);
    await config.syncAfterAuth(firestore.companies['c1']!.admins.single);
    final opened = <String>[];
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: config),
        Provider<FirestoreService>.value(value: firestore),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ],
      child: MaterialApp(
        home: WebCompanyScreen(
          companyId: 'c1',
          onOpenVenue: (venue) => opened.add(venue.id),
          now: () => _now,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Grupo Sol'), findsOneWidget);
    expect(find.text('Ajeno'), findsNothing);
    await tester.tap(find.text('Hotel'));
    expect(opened, ['hotel']);

    await tester.tap(find.text('Productos'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'limon');
    await tester.pumpAndSettle();
    expect(find.text('7.5 kg'), findsNWidgets(2));
    expect(find.text('Gin'), findsNothing);

    await tester.tap(find.text('Entre locales'));
    await tester.pumpAndSettle();
    expect(find.text('EN CAMINO'), findsOneWidget);
    expect(find.text('FALTÓ 3 KG'), findsOneWidget);
  });
}
