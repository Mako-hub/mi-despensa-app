import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/providers/theme_provider.dart';
import 'package:mi_despensa_app/screens/inventory/csv_import_screen.dart';
import 'package:mi_despensa_app/screens/settings/suppliers_screen.dart';
import 'package:mi_despensa_app/screens/web/web_dashboard_screen.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_screen.dart';
import 'package:mi_despensa_app/screens/web/web_settings_form.dart';
import 'package:mi_despensa_app/screens/web/web_settings_import.dart';
import 'package:mi_despensa_app/screens/web/web_settings_screen.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/services/firebase_reporting_service.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/utils/browser_files.dart';
import 'package:mi_despensa_app/utils/catalog_rules.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/item_group.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inventory_query_test.dart' show stockItem;
import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;
import 'web_print_test.dart' show FakePrinter;

InventoryItem product(
  String name, {
  String? location,
  String? category,
  String? supplier,
}) =>
    InventoryItem.fromMap({
      ...stockItem(name).toMap(),
      'locationId': location,
      'categoryId': category,
      'supplierId': supplier,
      'subLocation': 'Estante 2',
    }, name);

class FakeBrowserFiles extends BrowserFiles {
  BrowserFile? next;
  Uint8List? downloaded;
  void Function(bool over)? onHover;
  void Function(BrowserFile file)? onDrop;

  @override
  void pick({
    required String accept,
    required void Function(BrowserFile file) onFile,
  }) =>
      onFile(next!);

  @override
  void Function() listenDrops({
    required void Function(bool over) onHover,
    required void Function(BrowserFile file) onFile,
  }) {
    this.onHover = onHover;
    onDrop = onFile;
    return () => onDrop = null;
  }

  @override
  void download(String name, Uint8List bytes) => downloaded = bytes;
}

void main() {
  late FakeFirestoreService firestore;
  late FakePrinter printer;
  late AppConfigProvider config;
  late InventoryManagementProvider inventory;
  final opened = <InventoryQuery>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_language': 'es'});
    await initializeDateFormatting();
    printer = FakePrinter();
    opened.clear();
    firestore = FakeFirestoreService();
    firestore.locations['r1'] = {
      for (final (id, name, cold) in const [
        ('l1', 'Heladera', true),
        ('l2', 'Depósito', false),
      ])
        id: InventoryLocation(
          id: id,
          name: name,
          description: 'nota',
          restaurantId: 'r1',
          isColdStorage: cold,
          minTempCelsius: cold ? 0 : null,
          maxTempCelsius: cold ? 4 : null,
        ),
    };
    firestore.categories['r1'] = {
      'c1': ProductCategory(id: 'c1', name: 'Secos', restaurantId: 'r1'),
    };
    firestore.suppliers['r1'] = {
      's1':
          Supplier(id: 's1', name: 'Mar SA', phone: '555', restaurantId: 'r1'),
      's2': Supplier(id: 's2', name: 'Andes', restaurantId: 'r1'),
    };
    firestore.inventory['r1'] = {
      for (final item in [
        product('Lomo', location: 'l1', category: 'c1', supplier: 's1'),
        product('Pollo', location: 'l1', supplier: 's1'),
      ])
        item.id: item,
    };
  });

  /// La consola entera tiene un indicador que late siempre: nunca se detiene.
  Future<void> pumpConsole(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpHome(
    WidgetTester tester,
    Widget home, {
    UserRole role = UserRole.owner,
    double width = 1300,
    bool withVenue = true,
    bool settle = true,
    bool inCompany = false,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final me = AppUser(
      uid: 'u',
      name: 'Ana',
      email: 'ana@x.com',
      role: UserRole.viewer,
      assignedRestaurants: [if (withVenue) 'r1'],
    );
    firestore.users['u'] = me;
    firestore.users['v'] = AppUser(
      uid: 'v',
      name: 'Beto',
      email: 'beto@x.com',
      role: UserRole.viewer,
      assignedRestaurants: ['r1'],
    );
    if (withVenue) {
      firestore.restaurants['r1'] = Restaurant(
        id: 'r1',
        name: 'R1',
        address: 'Calle 1',
        phoneNumber: '555',
        companyId: inCompany ? 'c1' : null,
        ownerId: inCompany ? '' : (role == UserRole.owner ? 'u' : 'otro'),
        assignedUsers: ['u', 'v'],
        userRoles: {
          'u': role.toString(),
          'v': UserRole.viewer.toString(),
        },
      );
    }
    final auth = FakeAuthService();
    config = AppConfigProvider(auth, firestore);
    inventory = InventoryManagementProvider(firestore);
    await config.syncAfterAuth(me);
    if (withVenue) await inventory.loadInventoryItems('r1');
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider.value(value: inventory),
        ChangeNotifierProvider(
            create: (_) => ProductCatalogProvider(firestore)),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(
            create: (_) =>
                ReportingProvider(FirebaseReportingService(firestore))),
        Provider<AuthService>.value(value: auth),
        Provider<FirestoreService>.value(value: firestore),
        Provider<SharingService>.value(value: printer),
      ],
      child: MaterialApp(
        home: WebShellScope(
          onNavigate: null,
          onOpenInventory: opened.add,
          child: Scaffold(body: home),
        ),
      ),
    ));
    await (settle ? tester.pumpAndSettle() : pumpConsole(tester));
  }

  Future<void> pumpSettings(
    WidgetTester tester, {
    String? tab,
    UserRole role = UserRole.owner,
    double width = 1300,
    bool withVenue = true,
    bool inCompany = false,
  }) async {
    await pumpHome(tester, WebSettingsScreen(form: WebFormController()),
        role: role, width: width, withVenue: withVenue, inCompany: inCompany);
    if (tab != null) {
      await tester.tap(find.text(tab).first);
      await tester.pumpAndSettle();
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder field(String id) => find.byKey(ValueKey('field_$id'));
  Future<void> write(WidgetTester tester, String id, String text) =>
      tester.enterText(field(id), text);
  Future<void> save(WidgetTester tester) => tap(tester, find.text('Guardar'));
  final dialog = find.byType(AlertDialog);
  Finder inDialog(String text) =>
      find.descendant(of: dialog, matching: find.text(text));

  group('reglas', () {
    test('el nombre no se repite aunque cambien mayúsculas o acentos', () {
      String? check(String name) => catalogNameError(name, ['Depósito '],
          duplicateKey: 'duplicate_location_error', lang: 'es');
      expect(check(' DEPOSITO'), isNotNull);
      expect(check('  '), isNotNull);
      expect(check('Barra'), isNull);
    });

    test('el rango necesita los dos límites y mínimo menor', () {
      expect(coldRangeError('-2,5', '4', lang: 'es'), isNull);
      expect(coldRangeError('4', '4', lang: 'es'), isNotNull);
      expect(coldRangeError('', '4', lang: 'es'), isNotNull);
    });

    test('dos cargas a la vez no repiten categorías', () async {
      final catalog = ProductCatalogProvider(firestore);
      await Future.wait(
          [catalog.loadCategories('r1'), catalog.loadCategories('r1')]);
      expect(catalog.categories, hasLength(1));
      expect(catalog.isLoading, isFalse);
    });

    test('acepta correos con terminaciones largas', () {
      expect(FormValidators.validateEmail('a@b.online'), isNull);
      expect(FormValidators.validateEmail('a@b'), isNotNull);
    });

    test('mover cambia solo el dato pedido', () async {
      final provider = InventoryManagementProvider(firestore);
      await provider.loadInventoryItems('r1');
      expect(await provider.moveItems('r1', ItemGroup.location, 'l1', 'l2'), 2);
      final lomo = firestore.inventory['r1']!['Lomo']!;
      expect(lomo.locationId, 'l2');
      expect(lomo.subLocation, 'Estante 2');
      expect(lomo.supplierId, 's1');
      expect(provider.inventoryItems.map((item) => item.locationId).toSet(),
          {'l2'});
    });
  });

  group('pestañas', () {
    for (final (role, shown, hidden) in const [
      (UserRole.owner, ['Ubicaciones', 'Personal', 'Local', 'Importar'], []),
      (
        UserRole.restaurantManager,
        ['Ubicaciones', 'Proveedores', 'Personal', 'Importar'],
        ['Local'],
      ),
      (UserRole.employee, [], ['Ubicaciones', 'Importar', 'Personal']),
    ]) {
      testWidgets('las que ve ${role.name}', (tester) async {
        await pumpSettings(tester, role: role);
        for (final tab in shown) {
          expect(find.text(tab), findsWidgets, reason: tab);
        }
        for (final tab in hidden) {
          expect(find.text(tab), findsNothing, reason: tab);
        }
        expect(find.text('Preferencias'), findsOneWidget);
      });
    }

    testWidgets('sin local queda solo Preferencias', (tester) async {
      await pumpSettings(tester, withVenue: false);
      expect(find.text('Ubicaciones'), findsNothing);
      expect(find.text('Idioma'), findsOneWidget);
    });

    testWidgets('el globo se desliza hasta la elegida', (tester) async {
      await pumpSettings(tester);
      final thumb = find.byKey(const ValueKey('segment_thumb')).first;
      double center(Finder finder) => tester.getCenter(finder).dx;
      final target = find.text('Preferencias');
      final start = center(thumb);
      final end = center(target);
      await tester.tap(target);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(center(thumb), inExclusiveRange(start, end));
      // El contenido no espera al globo.
      expect(find.text('Idioma'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(center(thumb), moreOrLessEquals(end, epsilon: 1));
      expect(center(target), moreOrLessEquals(end, epsilon: 0.1));
    });

    testWidgets('todas entran en una ventana angosta', (tester) async {
      await pumpSettings(tester, width: 832);
      for (final tab in [
        'Categorías',
        'Proveedores',
        'Personal',
        'Local',
        'Importar',
        'Preferencias',
      ]) {
        await tester.ensureVisible(find.text(tab).first);
        await tap(tester, find.text(tab).first);
        expect(tester.takeException(), isNull, reason: tab);
      }
    });
  });

  group('ubicaciones', () {
    testWidgets('crear controla nombre y rango', (tester) async {
      await pumpSettings(tester);
      await tap(tester, find.text('Nueva ubicación'));
      await write(tester, 'name', 'deposito');
      await save(tester);
      expect(firestore.locations['r1'], hasLength(2));

      await write(tester, 'name', 'Freezer chico');
      await tap(tester, field('cold'));
      await write(tester, 'min', '5');
      await write(tester, 'max', '1');
      await save(tester);
      expect(firestore.locations['r1'], hasLength(2));

      await write(tester, 'min', '-20');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      final saved = firestore.locations['r1']!.values.last;
      expect((saved.name, saved.minTempCelsius, saved.maxTempCelsius),
          ('Freezer chico', -20, 1));
      expect(field('name'), findsNothing);
      expect(find.text('Freezer chico'), findsOneWidget);
    });

    testWidgets('editar conserva la descripción', (tester) async {
      await pumpSettings(tester);
      await tap(tester, find.text('Heladera'));
      await write(tester, 'name', 'Heladera 1');
      await save(tester);
      final saved = firestore.locations['r1']!['l1']!;
      expect((saved.name, saved.description, saved.maxTempCelsius),
          ('Heladera 1', 'nota', 4));
    });

    testWidgets('eliminar con productos los pasa antes', (tester) async {
      await pumpSettings(tester);
      await tap(tester, find.text('Heladera'));
      await tap(tester, find.text('Eliminar'));
      final button = find.widgetWithText(ElevatedButton, 'Pasar y eliminar');
      expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
      await tap(tester, find.byType(DropdownButtonFormField<String>));
      await tap(tester, find.text('Depósito').last);
      await tap(tester, button);
      expect(firestore.locations['r1']!.keys, ['l2']);
      expect(firestore.inventory['r1']!.values.map((item) => item.locationId),
          ['l2', 'l2']);
      expect(find.text('Heladera'), findsNothing);
    });

    testWidgets('si no se pudieron pasar, no se elimina', (tester) async {
      firestore.moveError = Exception('sin red');
      await pumpSettings(tester);
      await tap(tester, find.text('Heladera'));
      await tap(tester, find.text('Eliminar'));
      await tap(tester, find.byType(DropdownButtonFormField<String>));
      await tap(tester, find.text('Depósito').last);
      await tap(tester, find.text('Pasar y eliminar'));
      expect(firestore.locations['r1'], hasLength(2));
      expect(find.textContaining('sin red'), findsOneWidget);
    });

    testWidgets('sin inventario en pantalla igual ve que tiene productos',
        (tester) async {
      await pumpSettings(tester);
      inventory.clear();
      await inventory.loadLocationsForRestaurant('r1');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Heladera'));
      await tap(tester, find.text('Eliminar'));
      expect(inDialog('Pasar y eliminar'), findsOneWidget);
    });

    testWidgets('si no se pudo contar, no se elimina', (tester) async {
      firestore.countError = Exception('sin red');
      await pumpSettings(tester);
      await tap(tester, find.text('Depósito'));
      await tap(tester, find.text('Eliminar'));
      expect(dialog, findsNothing);
      expect(find.textContaining('sin red'), findsOneWidget);
      expect(firestore.locations['r1'], hasLength(2));
    });

    testWidgets('sin productos alcanza con confirmar', (tester) async {
      await pumpSettings(tester);
      await tap(tester, find.text('Depósito'));
      await tap(tester, find.text('Eliminar'));
      await tap(tester, inDialog('Eliminar'));
      expect(firestore.locations['r1']!.keys, ['l1']);
    });
  });

  group('categorías', () {
    testWidgets('crear y editar', (tester) async {
      await pumpSettings(tester, tab: 'Categorías');
      await tap(tester, find.text('Nueva categoría'));
      await write(tester, 'name', 'SECOS');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(firestore.categories['r1'], hasLength(1));
      await write(tester, 'name', 'Frescos');
      await save(tester);
      expect(firestore.categories['r1'], hasLength(2));

      await tap(tester, find.text('Secos'));
      await write(tester, 'name', 'Almacén');
      await save(tester);
      expect(firestore.categories['r1']!['c1']!.name, 'Almacén');
    });

    testWidgets('la única con productos no se puede eliminar', (tester) async {
      await pumpSettings(tester, tab: 'Categorías');
      await tap(tester, find.text('Secos'));
      await tap(tester, find.text('Eliminar'));
      expect(find.textContaining('No hay otro destino'), findsOneWidget);
      expect(inDialog('Pasar y eliminar'), findsNothing);
      await tap(tester, inDialog('Cerrar'));
      expect(firestore.categories['r1'], hasLength(1));
    });
  });

  group('proveedores', () {
    testWidgets('crear controla el correo y vaciar un dato lo borra',
        (tester) async {
      await pumpSettings(tester, tab: 'Proveedores');
      await tap(tester, find.text('Nuevo proveedor'));
      await write(tester, 'name', 'Sur');
      await write(tester, 'email', 'no-es-correo');
      await save(tester);
      expect(firestore.suppliers['r1'], hasLength(2));
      await write(tester, 'email', 'sur@x.com');
      await save(tester);
      expect(firestore.suppliers['r1'], hasLength(3));

      await tap(tester, find.text('Mar SA'));
      await write(tester, 'phone', '');
      await save(tester);
      expect(firestore.suppliers['r1']!['s1']!.phone, isNull);
    });

    testWidgets('eliminar pasa sus productos', (tester) async {
      await pumpSettings(tester, tab: 'Proveedores');
      await tap(tester, find.text('Mar SA'));
      await tap(tester, find.text('Eliminar'));
      await tap(tester, find.byType(DropdownButtonFormField<String>));
      await tap(tester, find.text('Andes').last);
      await tap(tester, find.text('Pasar y eliminar'));
      expect(firestore.suppliers['r1']!.keys, ['s2']);
      expect(firestore.inventory['r1']!['Lomo']!.supplierId, 's2');
    });

    testWidgets('con cambios sin guardar pregunta antes de dejar la ficha',
        (tester) async {
      await pumpSettings(tester, tab: 'Proveedores');
      await tap(tester, find.text('Mar SA'));
      await write(tester, 'notes', 'Martes');
      await tap(tester, find.text('Andes'));
      await tap(tester, inDialog('Cancelar'));
      expect(find.text('Martes'), findsOneWidget);

      await tap(tester, find.text('Categorías').first);
      await tap(tester, inDialog('Cancelar'));
      expect(find.text('Martes'), findsOneWidget);

      await tap(tester, find.text('Andes'));
      await tap(tester,
          find.descendant(of: dialog, matching: find.byType(ElevatedButton)));
      final name = tester.widget<TextField>(field('name'));
      expect(name.controller?.text, 'Andes');
      expect(find.text('Martes'), findsNothing);
    });

    testWidgets('abren el menú de usuario, la campanita y el idioma',
        (tester) async {
      await pumpHome(tester, const WebDashboardScreen(),
          settle: false, width: 832);
      for (final (button, option) in [
        (find.byTooltip('Ana'), 'Salir'),
        (find.byIcon(Icons.notifications_outlined), 'Notificaciones'),
        (find.text('ES'), 'English'),
      ]) {
        await tester.tap(button);
        await pumpConsole(tester);
        expect(tester.takeException(), isNull, reason: option);
        expect(find.textContaining(option), findsWidgets);
        await tester.tapAt(const Offset(5, 500));
        await pumpConsole(tester);
      }
    });

    group('cambio de local', () {
      Future<void> press(WidgetTester tester, Finder finder) async {
        await tester.tap(finder);
        await pumpConsole(tester);
      }

      Future<void> pumpTwoVenues(WidgetTester tester) async {
        firestore.restaurants['r2'] = Restaurant(
          id: 'r2',
          name: 'Hotel Sur',
          address: 'Calle 2',
          ownerId: 'u',
          assignedUsers: ['u'],
          userRoles: {'u': UserRole.owner.toString()},
        );
        firestore.inventory['r2'] = {'Arroz': product('Arroz')};
        await pumpHome(tester, const WebDashboardScreen(), settle: false);
      }

      final venueMenu = find.byTooltip('Cambiar establecimiento');

      testWidgets('muestra el inventario del local elegido', (tester) async {
        await pumpTwoVenues(tester);
        await press(tester, find.byIcon(Icons.inventory_2_outlined).first);
        expect(find.text('Lomo'), findsWidgets);

        await press(tester, venueMenu);
        await press(tester, find.text('Hotel Sur'));

        expect(tester.takeException(), isNull);
        expect(config.selectedRestaurant?.id, 'r2');
        expect(find.text('Arroz'), findsWidgets);
        expect(find.text('Lomo'), findsNothing);
      });

      testWidgets('el menú de usuario dice el rol en el local abierto',
          (tester) async {
        await pumpTwoVenues(tester);
        await press(tester, find.byTooltip('Ana'));
        expect(find.textContaining('Propietario · '), findsOneWidget);
        await tester.tapAt(const Offset(5, 500));
        await pumpConsole(tester);

        await press(tester, venueMenu);
        await press(tester, find.text('Hotel Sur'));
        await press(tester, find.byTooltip('Ana'));
        expect(find.text('Propietario · Hotel Sur'), findsOneWidget);
      });

      testWidgets('pregunta si hay un conteo sin guardar', (tester) async {
        await pumpTwoVenues(tester);
        inventory.stockCountDraft['Lomo'] = '3';

        await press(tester, venueMenu);
        await press(tester, find.text('Hotel Sur'));
        await press(tester, inDialog('Cancelar'));
        expect(config.selectedRestaurant?.id, 'r1');
        expect(inventory.stockCountDraft, {'Lomo': '3'});

        await press(tester, venueMenu);
        await press(tester, find.text('Hotel Sur'));
        await press(tester,
            find.descendant(of: dialog, matching: find.byType(ElevatedButton)));
        expect(config.selectedRestaurant?.id, 'r2');
      });

      testWidgets('solo un ADMIN crea locales', (tester) async {
        await pumpTwoVenues(tester);
        await press(tester, venueMenu);
        expect(find.text('Declarar nuevo establecimiento'), findsNothing);
        // Es dueña de locales sin empresa: puede crearla.
        expect(find.text('Crear mi empresa'), findsOneWidget);
        await press(tester, venueMenu);

        // Lo nombraron ADMIN desde otro equipo: aparece al abrir el menú.
        firestore.companies['c1'] =
            Company(id: 'c1', name: 'Grupo', admins: [config.currentUser!]);
        await press(tester, venueMenu);
        await press(tester, find.text('Declarar nuevo establecimiento'));
        await tester.enterText(
            find.descendant(of: dialog, matching: find.byType(TextField)).first,
            'Bar');
        await tester.enterText(
            find.descendant(of: dialog, matching: find.byType(TextField)).last,
            'Calle 3');
        await press(tester, inDialog('Crear'));
        expect(tester.takeException(), isNull);
        expect(config.selectedRestaurant?.name, 'Bar');
        expect(config.selectedRestaurant?.companyId, 'c1');
        // Arriba, junto al local, sin abrir el menú.
        expect(
            tester
                .widget<Text>(find.byKey(const ValueKey('venue_company')))
                .data,
            'Grupo');
        await press(tester, find.byTooltip('Ana'));
        expect(find.text('Administrador · Grupo'), findsOneWidget);
      });

      testWidgets('una invitación se acepta desde el menú', (tester) async {
        await pumpTwoVenues(tester);
        firestore.restaurants['r3'] = Restaurant(
          id: 'r3',
          name: 'Seeblick',
          address: 'Calle 3',
          companyId: 'c9',
          ownerId: '',
          assignedUsers: [],
          userRoles: {},
        );
        await firestore.createInvites([
          const Invite(
            companyId: 'c9',
            companyName: 'Otra',
            venueId: 'r3',
            venueName: 'Seeblick',
            role: UserRole.employee,
            email: 'ana@x.com',
            invitedBy: 'z',
          ),
        ]);

        await press(tester, venueMenu);
        await press(tester, find.text('Te invitaron a Seeblick'));
        expect(inDialog('Entrarás con el rol: Empleado.'), findsOneWidget);
        await press(tester, inDialog('Aceptar'));

        expect(tester.takeException(), isNull);
        expect(config.selectedRestaurant?.id, 'r3');
        expect(config.roleForRestaurant('r3'), UserRole.employee);
        expect(firestore.invites, isEmpty);
      });

      testWidgets('sin local ni empresa se empieza creando la empresa',
          (tester) async {
        firestore.restaurants.clear();
        await pumpHome(tester, const WebDashboardScreen(),
            withVenue: false, settle: false);
        expect(find.textContaining('ana@x.com'), findsWidgets);
        await press(tester, find.text('Crear mi empresa'));
        await press(tester, inDialog('Crear'));
        expect(inDialog('Escribe el nombre de la empresa.'), findsOneWidget);
        await tester.enterText(
            find.descendant(of: dialog, matching: find.byType(TextField)),
            'Grupo');
        await press(tester, inDialog('Crear'));
        expect(tester.takeException(), isNull);
        expect(config.companies.single.name, 'Grupo');
        expect(find.text('Declarar mi restaurante'), findsOneWidget);
      });
    });

    testWidgets('la moneda del local se elige en Ajustes', (tester) async {
      await pumpSettings(tester, tab: 'Local');
      await tap(tester, field('currency'));
      await tap(tester, find.text('CHF').last);
      await tap(tester, find.text('Guardar'));
      expect(tester.takeException(), isNull);
      expect(firestore.restaurants['r1']?.currency, 'CHF');
      expect(config.selectedRestaurant?.currency, 'CHF');
    });

    testWidgets('el menú lateral se usa con el teclado', (tester) async {
      await pumpHome(tester, const WebDashboardScreen(), settle: false);
      final settings = find.byType(WebSettingsScreen);
      expect(settings, findsNothing);
      Focus.of(tester.element(find.byIcon(Icons.tune_outlined))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await pumpConsole(tester);
      expect(settings, findsOneWidget);
    });

    testWidgets('la consola también pregunta antes de salir de Ajustes',
        (tester) async {
      await pumpHome(tester, const WebDashboardScreen(), settle: false);
      Future<void> press(Finder finder) async {
        await tester.tap(finder);
        await pumpConsole(tester);
      }

      final settings = find.byType(WebSettingsScreen);
      await press(find.byIcon(Icons.tune_outlined));
      await press(find.text('Proveedores').first);
      await press(find.text('Mar SA'));
      await write(tester, 'notes', 'Martes');

      // Tocar otra vez Ajustes no pierde nada: no pregunta.
      await press(find.byIcon(Icons.tune_rounded));
      expect(dialog, findsNothing);

      await press(find.byIcon(Icons.inventory_2_outlined).first);
      await press(inDialog('Cancelar'));
      expect(settings, findsOneWidget);
      expect(find.text('Martes'), findsOneWidget);

      // La cantidad de productos pregunta una sola vez.
      await press(find.widgetWithText(OutlinedButton, '2'));
      await press(
          find.descendant(of: dialog, matching: find.byType(ElevatedButton)));
      expect(dialog, findsNothing);
      expect(settings, findsNothing);
      expect(find.byType(WebInventoryScreen), findsOneWidget);
    });

    testWidgets('la cantidad abre Inventario con su filtro', (tester) async {
      await pumpSettings(tester, tab: 'Proveedores');
      await tap(tester, find.widgetWithText(OutlinedButton, '2'));
      expect(opened.single.supplierId, 's1');
      expect(field('name'), findsNothing);
    });

    testWidgets('imprime lo que se ve, en ese orden', (tester) async {
      await pumpSettings(tester, tab: 'Proveedores');
      await tap(tester, find.text('NOMBRE'));
      await tap(tester, find.text('Imprimir'));
      final sheet = printer.sheets.single;
      expect(sheet.title, 'Proveedores');
      expect([for (final row in sheet.sections.single.rows) row.first],
          ['Mar SA', 'Andes']);
      expect(sheet.sections.single.rows.first.last, '2');

      await tester.enterText(find.byType(TextField).first, 'andes');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Imprimir'));
      expect(printer.sheets.last.sections.single.rows, hasLength(1));
    });
  });

  testWidgets('Inventario abre con el filtro pedido', (tester) async {
    firestore.inventory['r1']!['Sal'] = product('Sal');
    await pumpHome(
      tester,
      WebInventoryScreen(
        restaurantId: 'r1',
        initialQuery: ItemGroup.supplier.query('s1'),
      ),
    );
    expect(find.text('Lomo'), findsOneWidget);
    expect(find.text('Sal'), findsNothing);
  });

  group('personal', () {
    testWidgets('cambiar el rol y quitar el acceso', (tester) async {
      await pumpSettings(tester, tab: 'Personal');
      // Los locales sin empresa no invitan.
      expect(find.text('Invitar'), findsNothing);
      // Solo Beto: Ana es la dueña.
      await tap(tester, find.textContaining('▾'));
      await tap(tester, find.textContaining('Empleado (').last);
      expect(config.selectedRestaurant?.roleForUser('v'), UserRole.employee);

      await tap(tester, find.byIcon(Icons.person_remove_outlined));
      await tap(tester, inDialog('Quitar acceso'));
      expect(firestore.restaurants['r1']!.assignedUsers, ['u']);
      expect(find.text('Beto'), findsNothing);
    });

    final emailField =
        find.descendant(of: dialog, matching: find.byType(TextField));

    testWidgets('un ADMIN invita, cancela y quita a otro ADMIN',
        (tester) async {
      firestore.companies['c1'] = Company(id: 'c1', name: 'Grupo', admins: [
        for (final (uid, name) in [('u', 'Ana'), ('w', 'Caro')])
          AppUser(
            uid: uid,
            name: name,
            email: '$name@x.com',
            role: UserRole.admin,
            assignedRestaurants: const [],
          ),
      ]);
      await pumpSettings(tester, tab: 'Personal', inCompany: true);
      expect(find.text('Administrador · Tú'), findsOneWidget);

      await tap(tester, find.text('Invitar'));
      await tester.enterText(emailField, 'mal');
      await tap(tester, inDialog('Invitar'));
      expect(inDialog('Escribe un correo válido.'), findsOneWidget);
      await tester.enterText(emailField, 'beto@x.com');
      await tap(tester, inDialog('Invitar'));
      expect(inDialog('beto@x.com ya tiene acceso a R1.'), findsOneWidget);
      await tester.enterText(emailField, 'Dana@x.com');
      await tap(tester, inDialog('Invitar'));
      expect(
          find.descendant(
              of: dialog, matching: find.textContaining('dana@x.com')),
          findsOneWidget);
      await tap(tester, inDialog('Cerrar'));
      expect(firestore.invites.values.single.role, UserRole.employee);
      expect(find.text('dana@x.com · Empleado'), findsOneWidget);

      await tap(tester, find.byTooltip('Cancelar invitación'));
      expect(firestore.invites, isEmpty);

      // Ordenados por nombre: Ana (yo, sin botón), Beto y Caro.
      await tap(tester, find.byIcon(Icons.person_remove_outlined).last);
      await tap(tester, inDialog('Quitar acceso'));
      expect(find.text('Caro'), findsNothing);
      expect(firestore.companies['c1']!.admins.single.uid, 'u');
    });

    testWidgets('un gerente invita pero no cambia roles', (tester) async {
      await pumpSettings(tester,
          tab: 'Personal', role: UserRole.restaurantManager, inCompany: true);
      expect(find.textContaining('▾'), findsNothing);
      expect(find.byIcon(Icons.person_remove_outlined), findsNothing);
      await tap(tester, find.text('Invitar'));
      expect(inDialog('R1'), findsOneWidget);
      expect(find.textContaining('Administrador de toda'), findsNothing);
      await tester.enterText(emailField, 'dana@x.com');
      await tap(tester, inDialog('Invitar'));
      expect(firestore.invites.keys, ['r1_dana@x.com']);
    });
  });

  group('local', () {
    testWidgets('se puede vaciar el teléfono', (tester) async {
      await pumpSettings(tester, tab: 'Local');
      await write(tester, 'address', '');
      await write(tester, 'phone', '');
      await save(tester);
      expect(firestore.restaurants['r1']!.phoneNumber, '555');
      await write(tester, 'address', 'Calle 2');
      await save(tester);
      final saved = firestore.restaurants['r1']!;
      expect((saved.address, saved.phoneNumber), ('Calle 2', null));
      // Guardado: ya se puede cambiar de pestaña sin preguntas.
      await tap(tester, find.text('Preferencias'));
      expect(dialog, findsNothing);
      expect(find.text('Idioma'), findsOneWidget);
    });
  });

  group('importar', () {
    final csv = find.byKey(const ValueKey('csv_text'));
    List<InventoryItem> stored(String name) => [
          for (final item in firestore.inventory['r1']!.values)
            if (item.productName == name) item,
        ];
    Future<void> paste(WidgetTester tester, List<String> lines) async {
      await tester.enterText(csv, lines.join('\n'));
      await tester.pumpAndSettle();
    }

    testWidgets('crea los productos y vacía el texto', (tester) async {
      await pumpSettings(tester, tab: 'Importar');
      await paste(tester, ['Arroz,10,kg,2,,deposito,Secos']);
      expect(find.text('Arroz'), findsOneWidget);
      await tap(tester, find.textContaining('Importar 1'));
      final arroz = stored('Arroz').single;
      expect((arroz.locationId, arroz.categoryId), ('l2', 'c1'));
      expect(firestore.products['r1']!.keys, [arroz.productId]);
      expect(find.text('Arroz'), findsNothing);
    });

    testWidgets('saltea lo que ya está, sin tocarlo', (tester) async {
      await pumpSettings(tester, tab: 'Importar');
      final before = firestore.inventory['r1']!['Lomo']!.toMap();
      await paste(tester, [
        'LOMO,99,kg,1,5,heladera,,,,estante 2',
        // Otro estante es otro producto.
        'Lomo,1,kg,1,5,Heladera,,,,Estante 9',
      ]);
      expect(find.text('Ya está'), findsOneWidget);
      await tap(tester, find.textContaining('Importar 1'));
      expect(firestore.inventory['r1'], hasLength(3));
      expect(firestore.inventory['r1']!['Lomo']!.toMap(), before);
      expect(find.textContaining('sin cambios: 1.'), findsOneWidget);
    });

    testWidgets('no deja importar si ya está todo', (tester) async {
      await pumpSettings(tester, tab: 'Importar');
      await paste(tester, ['Lomo,99,kg,1,5,Heladera,,,,Estante 2']);
      await tap(tester, find.textContaining('Importar 0'));
      expect(firestore.inventory['r1'], hasLength(2));
      expect(find.text('Ya está'), findsOneWidget);
    });

    testWidgets('si se corta, repetirla carga solo el resto', (tester) async {
      await pumpSettings(tester, tab: 'Importar');
      await paste(tester, [
        'Arroz,1,kg,1,,Bodega,Granos',
        // Dos renglones iguales a propósito: tienen que quedar los dos.
        'Vino,1,u,1,,Bodega,Bebidas',
        'Vino,1,u,1,,Bodega,Bebidas',
        'Sal,1,kg,1,,Bodega,Granos',
      ]);
      firestore.createItemsLeft = 2;
      await tap(tester, find.textContaining('Importar 4'));
      expect(find.textContaining('2 de 4'), findsOneWidget);
      expect(find.textContaining('sin conexión'), findsOneWidget);
      expect(find.text('Ya está'), findsNWidgets(2));
      expect(tester.widget<TextField>(csv).controller?.text, isNotEmpty);

      firestore.createItemsLeft = null;
      await tap(tester, find.textContaining('Importar 2'));
      expect(
        [
          for (final name in const ['Arroz', 'Vino', 'Sal']) stored(name).length
        ],
        [1, 2, 1],
      );
      // Tampoco se repiten fichas, ubicaciones ni categorías: los dos renglones
      // de Vino son el mismo producto.
      expect(firestore.products['r1'], hasLength(3));
      expect(firestore.locations['r1'], hasLength(3));
      expect(firestore.categories['r1'], hasLength(3));
    });

    testWidgets('sin conexión no carga nada', (tester) async {
      await pumpSettings(tester, tab: 'Importar');
      await paste(tester, ['Arroz,1,kg,1']);
      firestore.offline = true;
      await tap(tester, find.textContaining('Importar 1'));
      expect(stored('Arroz'), isEmpty);
      expect(
          find.textContaining('Error durante la importación'), findsOneWidget);
      expect(tester.widget<TextField>(csv).controller?.text, isNotEmpty);
    });

    testWidgets('dos a la vez no duplican', (tester) async {
      await pumpSettings(tester, tab: 'Importar');
      final rows = CsvInventoryParser.parse('Arroz,1,kg,1\nSal,1,kg,1');
      Future<CsvImportResult> run() => importCsvItems(
            rows,
            restaurantId: 'r1',
            inventory: inventory,
            catalog: ProductCatalogProvider(firestore),
            firestore: firestore,
          );
      final results = await Future.wait([run(), run()]);
      expect([for (final r in results) r.created], [2, 0]);
      expect(results.last.error, isA<CsvImportBusy>());
      // Al terminar se puede volver a importar.
      expect((await run()).existing, 2);
      expect(firestore.inventory['r1'], hasLength(4));
    });

    group('desde un archivo', () {
      late FakeBrowserFiles files;
      Future<void> pumpImport(WidgetTester tester) async {
        files = FakeBrowserFiles();
        await pumpHome(
            tester, WebSettingsImport(restaurantId: 'r1', files: files));
      }

      Future<void> drop(WidgetTester tester, List<int> bytes,
          {String name = 'lista.csv'}) async {
        files.onDrop!(BrowserFile(
          name: name,
          size: bytes.length,
          read: () async => Uint8List.fromList(bytes),
        ));
        await tester.pumpAndSettle();
      }

      testWidgets('soltarlo muestra los productos y se importan',
          (tester) async {
        await pumpImport(tester);
        files.onHover!(true);
        await tester.pumpAndSettle();
        expect(find.text('Suelta el archivo'), findsOneWidget);
        files.onHover!(false);
        await drop(tester, utf8.encode('Nombre;Stock\nArroz;2,5\nSal;1'));
        expect(find.text('lista.csv'), findsOneWidget);
        expect(csv, findsNothing);
        await tap(tester, find.textContaining('Importar 2'));
        expect(stored('Arroz').single.quantity, 2.5);
        // Listo para otro archivo.
        expect(find.text('lista.csv'), findsNothing);
        expect(csv, findsOneWidget);
      });

      testWidgets('el botón abre el archivo y se puede quitar', (tester) async {
        await pumpImport(tester);
        files.next = BrowserFile(
          name: 'otra.csv',
          size: 5,
          read: () async => utf8.encode('Arroz'),
        );
        await tap(tester, find.text('Elegir archivo'));
        expect(find.text('Arroz'), findsOneWidget);
        await tap(tester, find.text('Quitar'));
        expect(find.text('Arroz'), findsNothing);
        expect(csv, findsOneWidget);
      });

      testWidgets('avisa si no sirve y deja probar otro', (tester) async {
        await pumpImport(tester);
        await drop(tester, [0x50, 0x4B, 3, 4, 0], name: 'lista.xlsx');
        expect(find.textContaining('libro de Excel'), findsOneWidget);
        await drop(tester, utf8.encode('Stock;Unidad\n3;kg'));
        expect(find.textContaining('columna «Nombre»'), findsOneWidget);
        await drop(tester, utf8.encode('Arroz;3'));
        expect(find.text('Arroz'), findsOneWidget);
        expect(find.text('No se puede usar ese archivo'), findsNothing);
      });

      testWidgets('baja la plantilla y deja de escuchar al salir',
          (tester) async {
        await pumpImport(tester);
        await tap(tester, find.text('Descargar plantilla'));
        expect(CsvInventoryParser.parseFile(files.downloaded!), hasLength(3));
        await tester.pumpWidget(const SizedBox());
        expect(files.onDrop, isNull);
      });
    });

    testWidgets('en Android también saltea lo que ya está', (tester) async {
      await pumpHome(tester, const CsvImportScreen());
      // En la app ya las cargó la pantalla de Inventario.
      await inventory.loadLocationsForRestaurant('r1');
      await tester.enterText(
        find.byType(TextField),
        'Lomo,99,kg,1,5,Heladera,,,,Estante 2\nArroz,1,kg,1',
      );
      await tester.pumpAndSettle();
      expect(find.text('Ya está'), findsOneWidget);
      firestore.createItemsLeft = 0;
      await tap(tester, find.textContaining('Importar 1'));
      expect(find.textContaining('1 de 2'), findsOneWidget);
      expect(firestore.inventory['r1'], hasLength(2));
    });
  });

  group('preferencias', () {
    testWidgets('cambia el idioma', (tester) async {
      await pumpSettings(tester, tab: 'Preferencias');
      await tap(tester, find.text('English'));
      expect(find.text('Language'), findsOneWidget);
    });

    testWidgets('salir borra los datos de la cuenta', (tester) async {
      await pumpSettings(tester, tab: 'Preferencias');
      await tap(tester, find.text('Salir'));
      await tap(tester, inDialog('Salir'));
      expect(config.currentUser, isNull);
      expect(inventory.inventoryItems, isEmpty);
    });
  });

  testWidgets('en Android no se elimina un proveedor con productos',
      (tester) async {
    await pumpHome(tester, const SuppliersScreen());
    await tap(tester, find.byIcon(Icons.delete_outline_rounded).last);
    expect(firestore.suppliers['r1'], hasLength(2));
  });
}
