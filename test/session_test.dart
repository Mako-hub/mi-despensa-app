import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/providers/theme_provider.dart';
import 'package:mi_despensa_app/screens/settings/settings_screen.dart';
import 'package:mi_despensa_app/services/firebase_reporting_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inventory_query_test.dart' show stockItem;
import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

class _OfflineAuthService extends FakeAuthService {
  @override
  Future<void> signOut() async => throw Exception('sin red');
}

void main() {
  late AppConfigProvider config;
  late InventoryManagementProvider inventory;
  late ReportingProvider reporting;

  Future<void> logoutFromSettings(
      WidgetTester tester, FakeAuthService auth) async {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'app_language': 'es'});
    final firestore = FakeFirestoreService();
    firestore.restaurants['r1'] = Restaurant(
      id: 'r1',
      name: 'R1',
      address: 'A',
      ownerId: 'u',
      assignedUsers: ['u'],
      userRoles: {},
      joinCode: 'AAAA1111',
    );
    config = AppConfigProvider(auth, firestore);
    inventory = InventoryManagementProvider(firestore);
    reporting = ReportingProvider(FirebaseReportingService(firestore));
    await config.syncAfterAuth(
        AppUser(uid: 'u', role: UserRole.viewer, assignedRestaurants: ['r1']));
    await inventory.addInventoryItem(stockItem('Lomo'), 'r1');
    inventory.stockCountDraftOf('r1/u')['Lomo'] = '4';
    await reporting.generateLowStockReport('r1');

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider.value(value: inventory),
        ChangeNotifierProvider.value(value: reporting),
        ChangeNotifierProvider(
            create: (_) => ProductCatalogProvider(firestore)),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ],
      child: MaterialApp(
        home: const Scaffold(body: Text('inicio')),
        routes: {'/settings': (_) => const SettingsScreen()},
      ),
    ));
    tester.state<NavigatorState>(find.byType(Navigator)).pushNamed('/settings');
    await tester.pumpAndSettle();
    expect(inventory.inventoryItems, isNotEmpty);
    expect(reporting.lowStockReport, isNotNull);

    await tester.tap(find.byIcon(Icons.logout_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ElevatedButton).last);
    await tester.pumpAndSettle();
  }

  testWidgets('salir desde Ajustes borra los datos de la cuenta',
      (tester) async {
    await logoutFromSettings(tester, FakeAuthService());
    expect(config.currentUser, isNull);
    expect(inventory.inventoryItems, isEmpty);
    expect(inventory.stockCountDraft, isEmpty);
    expect(reporting.lowStockReport, isNull);
    // Ajustes no queda abierta encima del inicio de sesión.
    expect(find.text('inicio'), findsOneWidget);
  });

  testWidgets('si no se pudo salir, los datos siguen', (tester) async {
    await logoutFromSettings(tester, _OfflineAuthService());
    expect(config.currentUser, isNotNull);
    expect(inventory.inventoryItems, isNotEmpty);
    expect(inventory.stockCountDraft, isNotEmpty);
  });
}
