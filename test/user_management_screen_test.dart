import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/screens/settings/user_management_screen.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

void main() {
  late FakeFirestoreService firestore;

  AppUser person(String uid, UserRole role) => AppUser(
        uid: uid,
        name: uid,
        email: '$uid@x.com',
        role: role,
        assignedRestaurants: const [],
      );

  Future<void> pump(WidgetTester tester, String me) async {
    SharedPreferences.setMockInitialValues({'app_language': 'es'});
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    firestore = FakeFirestoreService();
    firestore.companies['c1'] = Company(id: 'c1', name: 'Grupo', admins: [
      person('jefe', UserRole.admin),
      person('socio', UserRole.admin),
    ]);
    for (final uid in ['gerente', 'ana']) {
      firestore.users[uid] = person(uid, UserRole.viewer);
    }
    firestore.restaurants['r1'] = Restaurant(
      id: 'r1',
      name: 'Hotel',
      address: 'A',
      companyId: 'c1',
      ownerId: '',
      assignedUsers: ['gerente', 'ana'],
      userRoles: {
        'gerente': UserRole.restaurantManager.toString(),
        'ana': UserRole.employee.toString(),
      },
    );
    final config = AppConfigProvider(FakeAuthService(), firestore);
    await config.syncAfterAuth(person(me, UserRole.viewer));
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        Provider<FirestoreService>.value(value: firestore),
      ],
      child: const MaterialApp(home: UserManagementScreen()),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('en el celular un ADMIN ve todo, invita y cancela',
      (tester) async {
    await pump(tester, 'jefe');
    expect(find.text('Administrador · Tú'), findsOneWidget);
    // El otro ADMIN, el gerente y la empleada.
    expect(find.byIcon(Icons.person_remove_outlined), findsNWidgets(3));
    expect(find.byIcon(Icons.manage_accounts_outlined), findsNWidgets(2));

    await tap(tester, find.text('Invitar a una persona'));
    await tester.enterText(find.byType(TextField), 'nuevo@x.com');
    await tap(tester, find.text('Invitar'));
    await tap(tester, find.text('Cerrar'));
    expect(firestore.invites.keys, ['r1_nuevo@x.com']);
    expect(find.text('nuevo@x.com'), findsOneWidget);
    await tap(tester, find.byTooltip('Cancelar invitación'));
    expect(firestore.invites, isEmpty);

    await tap(tester, find.byIcon(Icons.person_remove_outlined).first);
    await tap(tester, find.text('Quitar acceso'));
    expect(firestore.companies['c1']!.admins.map((a) => a.uid), ['jefe']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en el celular un gerente solo invita', (tester) async {
    await pump(tester, 'gerente');
    expect(find.text('Invitar a una persona'), findsOneWidget);
    expect(find.byIcon(Icons.person_remove_outlined), findsNothing);
    expect(find.byIcon(Icons.delete_forever_outlined), findsNothing);
  });
}
