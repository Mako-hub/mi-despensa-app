import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/screens/settings/restaurant_settings_screen.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/utils/currency.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

Restaurant venue(String id, {String? currency}) => Restaurant(
      id: id,
      name: id,
      address: 'Calle 1',
      ownerId: 'u',
      assignedUsers: ['u'],
      userRoles: {'u': UserRole.owner.toString()},
      joinCode: 'AAAAAA',
      currency: currency,
    );

void main() {
  late FakeFirestoreService firestore;
  late AppConfigProvider config;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_language': 'es'});
    firestore = FakeFirestoreService();
    final me = AppUser(
      uid: 'u',
      email: 'ana@x.com',
      role: UserRole.viewer,
      assignedRestaurants: ['r1', 'r2'],
    );
    firestore.users['u'] = me;
    firestore.restaurants['r1'] = venue('r1');
    firestore.restaurants['r2'] = venue('r2', currency: 'EUR');
    config = AppConfigProvider(FakeAuthService(), firestore);
    await config.syncAfterAuth(me);
  });
  tearDown(() => ActiveCurrency.code = null);

  test('sin moneda elegida o con una desconocida queda el signo \$', () async {
    await config.setSelectedRestaurant(venue('r1'));
    expect(moneyText('es', 120), '\$120');
    await config.setSelectedRestaurant(venue('r1', currency: 'XXX'));
    expect(moneyText('es', 120), '\$120');
  });

  test('cada local usa su moneda', () async {
    await config.setSelectedRestaurant(venue('r1', currency: 'CHF'));
    expect(moneyText('es', 120), 'CHF\u00A0120');
    await config.setSelectedRestaurant(venue('r2', currency: 'EUR'));
    expect(moneyText('es', 120), '€\u00A0120');
  });

  test('la moneda se guarda y se lee del local', () {
    final saved = venue('r1', currency: 'CHF').toMap();
    expect(Restaurant.fromMap(saved, 'r1').currency, 'CHF');
    expect(Restaurant.fromMap({...saved, 'currency': null}, 'r1').currency,
        isNull);
  });

  test('todos los símbolos se pueden imprimir en los PDF', () {
    for (final code in currencySymbols.keys) {
      ActiveCurrency.code = code;
      expect(pdfMoney(1.5).runes.every((rune) => rune <= 0xFF), isTrue,
          reason: code);
      expect(printableText(withCurrency('1')), isNot(contains('?')),
          reason: code);
    }
  });

  testWidgets('Android: el dueño elige la moneda del local', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await config.setSelectedRestaurant(firestore.restaurants['r1']);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ],
      child: const MaterialApp(home: RestaurantSettingsScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CHF').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.save_outlined));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(firestore.restaurants['r1']?.currency, 'CHF');
    expect(ActiveCurrency.code, 'CHF');
  });
}
