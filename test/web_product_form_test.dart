import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/inventory/add_edit_product_screen.dart';
import 'package:mi_despensa_app/screens/inventory/product_form_logic.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_screen.dart';
import 'package:mi_despensa_app/screens/web/web_product_form.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inventory_query_test.dart' show now, stockItem;
import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

class _Firestore extends FakeFirestoreService {
  bool failSaving = false;

  /// Demora el guardado hasta completarse.
  Completer<void>? gate;

  @override
  Future<void> createProduct(Product product, String restaurantId) async {
    await gate?.future;
    if (failSaving) throw Exception('sin red');
    await super.createProduct(product, restaurantId);
  }
}

void main() {
  late _Firestore firestore;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_language': 'es'});
    await initializeDateFormatting();
    firestore = _Firestore();
    firestore.categories['r1'] = {
      'c1': ProductCategory(id: 'c1', name: 'Secos', restaurantId: 'r1'),
    };
    firestore.locations['r1'] = {
      'l1': InventoryLocation(id: 'l1', name: 'Depósito', restaurantId: 'r1'),
    };
    firestore.suppliers['r1'] = {
      's1': Supplier(id: 's1', name: 'Mar SA', restaurantId: 'r1'),
    };
    firestore.products['r1'] = {
      'p1': Product(
        id: 'p1',
        name: 'Aceite',
        barcode: '779',
        brand: 'Sol',
        categoryId: 'c1',
        unit: 'L',
        isArchived: false,
      ),
    };
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1366, 650),
    UserRole role = UserRole.restaurantManager,
    Widget? home,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    firestore.restaurants['r1'] = Restaurant(
      id: 'r1',
      name: 'R1',
      address: 'A',
      ownerId: 'o',
      assignedUsers: ['o', 'u'],
      userRoles: {'u': role.toString()},
    );
    final config = AppConfigProvider(FakeAuthService(), firestore);
    await config.syncAfterAuth(
        AppUser(uid: 'u', role: UserRole.viewer, assignedRestaurants: ['r1']));
    final inventory = InventoryManagementProvider(firestore);
    await inventory.loadInventoryItems('r1');
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider.value(value: inventory),
        ChangeNotifierProvider(
            create: (_) => ProductCatalogProvider(firestore)),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        Provider<FirestoreService>.value(value: firestore),
      ],
      child: MaterialApp(
        home: home ?? WebInventoryScreen(restaurantId: 'r1', now: () => now),
      ),
    ));
    await tester.pumpAndSettle();
  }

  final form = find.byType(WebProductForm);

  Future<void> open(WidgetTester tester, {InventoryItem? item}) async {
    showWebProductForm(
      tester.element(find.byType(WebInventoryScreen)),
      restaurantId: 'r1',
      existingItem: item,
    );
    await tester.pumpAndSettle();
  }

  Finder field(String id) => find.byKey(ValueKey('field_$id'));
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String id, String option) async {
    await tap(tester, field(id));
    await tap(tester, find.text(option).last);
  }

  Future<void> fill(WidgetTester tester, Map<String, String> values) async {
    for (final MapEntry(:key, :value) in values.entries) {
      await tester.enterText(field(key), value);
    }
    await tester.pumpAndSettle();
  }

  String text(WidgetTester tester, String id) =>
      tester.widget<TextFormField>(field(id)).controller?.text ?? '';

  Future<void> search(WidgetTester tester, String code) async {
    await tester.enterText(field('barcode'), code);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  ScrollPosition scroll(WidgetTester tester) => tester
      .state<ScrollableState>(find
          .descendant(
              of: find.descendant(
                  of: form, matching: find.byType(SingleChildScrollView)),
              matching: find.byType(Scrollable))
          .first)
      .position;

  const complete = {'name': 'Arroz', 'quantity': '5', 'min': '2'};

  testWidgets('entra entero en una notebook, también para equipos',
      (tester) async {
    await pump(tester);
    await tap(tester, find.text('Añadir producto').first);
    expect(form, findsOneWidget);
    expect(scroll(tester).maxScrollExtent, 0);

    await choose(tester, 'type', 'Equipamiento');
    expect(field('status'), findsOneWidget);
    expect(field('conversion'), findsNothing);
    expect(scroll(tester).maxScrollExtent, 0);
  });

  for (final size in const [Size(1000, 600), Size(832, 600), Size(500, 600)]) {
    testWidgets('sin desbordes a ${size.width.toInt()} px', (tester) async {
      await pump(tester, size: size);
      await open(tester);
      await tester.ensureVisible(field('notes'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Guardar').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('guarda todos los datos y cierra', (tester) async {
    await pump(tester);
    await open(tester);
    await choose(tester, 'category', 'Secos');
    await choose(tester, 'location', 'Depósito');
    await choose(tester, 'supplier', 'Mar SA');
    await tap(tester, find.byType(Checkbox).last);
    await fill(tester, {
      ...complete,
      'barcode': '123',
      'brand': 'Gallo',
      'sku': 'A1',
      'description': 'Largo fino',
      'max': '9',
      'cost': '1,5',
      'purchase': '2',
      'conversion': '12',
      'shelf': 'Estante 2',
      'to_buy': '4',
      'technical': 'Sin gluten',
      'notes': 'Nota',
    });
    await tap(tester, find.text('Guardar'));

    expect(form, findsNothing);
    final item = firestore.inventory['r1']!.values.single;
    expect(
      [item.quantity, item.minimumStockLevel, item.maximumStockLevel],
      [5, 2, 9],
    );
    expect(
      [item.averageCostPrice, item.lastPurchasePrice, item.quantityToBuy],
      [1.5, 2, 4],
    );
    expect(item.conversionFactorToProductUnit, 12);
    expect(
      [item.categoryId, item.locationId, item.supplierId, item.subLocation],
      ['c1', 'l1', 's1', 'Estante 2'],
    );
    expect([item.technicalNotes, item.inventoryNotes], ['Sin gluten', 'Nota']);
    final product = firestore.products['r1']![item.productId]!;
    expect(
      [product.name, product.barcode, product.brand, product.sku],
      ['Arroz', '123', 'Gallo', 'A1'],
    );
    expect(product.description, 'Largo fino');
  });

  testWidgets('no guarda si falta lo obligatorio o el rango está al revés',
      (tester) async {
    await pump(tester);
    await open(tester);
    await fill(tester, {'quantity': '5', 'min': '8', 'max': '3'});
    await tap(tester, find.text('Guardar'));
    expect(form, findsOneWidget);
    expect(firestore.inventory['r1'] ?? {}, isEmpty);
  });

  testWidgets('guardar y agregar otro conserva categoría y ubicación',
      (tester) async {
    await pump(tester);
    await open(tester);
    await choose(tester, 'category', 'Secos');
    await choose(tester, 'location', 'Depósito');
    await fill(tester, complete);
    await tap(tester, find.text('Guardar y agregar otro'));

    expect(form, findsOneWidget);
    expect(find.textContaining('«Arroz» guardado'), findsOneWidget);
    expect([text(tester, 'name'), text(tester, 'quantity')], ['', '']);

    await fill(tester, {'name': 'Fideos', 'quantity': '1', 'min': '1'});
    await tap(tester, find.text('Guardar'));
    final items = firestore.inventory['r1']!.values;
    expect(items.map((i) => i.productName).toSet(), {'Arroz', 'Fideos'});
    expect(items.map((i) => i.productId).toSet(), hasLength(2));
    expect(
        items.map((i) => (i.categoryId, i.locationId)).toSet(), {('c1', 'l1')});
  });

  testWidgets('Enter en el código trae el producto del catálogo',
      (tester) async {
    await pump(tester);
    await open(tester);
    await search(tester, '779');
    expect(field('existing'), findsOneWidget);
    expect([text(tester, 'brand'), text(tester, 'unit')], ['Sol', 'L']);

    // De vuelta en "Nuevo" no quedan datos del otro producto.
    await tap(tester, find.text('Nuevo'));
    for (final id in ['name', 'brand', 'barcode']) {
      expect(text(tester, id), '', reason: id);
    }
  });

  testWidgets('un producto existente se elige y no se duplica', (tester) async {
    await pump(tester);
    await open(tester);
    await tap(tester, find.text('Existente'));
    await fill(tester, {'quantity': '3', 'min': '1'});
    await tap(tester, find.text('Guardar'));
    expect(form, findsOneWidget, reason: 'falta elegir el producto');

    await choose(tester, 'existing', 'Aceite');
    await tap(tester, find.text('Guardar'));
    expect(firestore.inventory['r1']!.values.single.productId, 'p1');
    expect(firestore.products['r1'], hasLength(1));
  });

  testWidgets('avisa antes de descartar, y no si no hubo cambios',
      (tester) async {
    await pump(tester);
    await open(tester);
    await tap(tester, find.text('Cancelar'));
    expect(form, findsNothing);

    await open(tester);
    await fill(tester, {'name': 'Arroz'});
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsOneWidget);
    await tap(tester, find.text('Cancelar').last);
    expect(text(tester, 'name'), 'Arroz');

    await tap(tester, find.byTooltip('Cerrar'));
    await tap(tester, find.text('Descartar'));
    expect(form, findsNothing);
  });

  testWidgets('si falla el guardado avisa y conserva lo escrito',
      (tester) async {
    firestore.failSaving = true;
    await pump(tester);
    await open(tester);
    await fill(tester, complete);
    await tap(tester, find.text('Guardar'));
    expect(find.textContaining('sin red'), findsOneWidget);
    expect(text(tester, 'name'), 'Arroz');

    firestore.failSaving = false;
    await tap(tester, find.text('Guardar'));
    expect(firestore.inventory['r1'], hasLength(1));
  });

  testWidgets('crea una categoría sin repetir y la deja elegida',
      (tester) async {
    await pump(tester);
    await open(tester);
    await tap(tester, find.byTooltip('Añadir categoría'));
    await fill(tester, {'new_name': 'SECOS'});
    await tap(tester, find.text('Crear'));
    expect(find.text('Ya existe una categoría así'), findsOneWidget);
    await fill(tester, {'new_name': 'Bebidas'});
    await tap(tester, find.text('Crear'));
    expect(firestore.categories['r1'], hasLength(2));
    expect(
        find.descendant(of: field('category'), matching: find.text('Bebidas')),
        findsOneWidget);
  });

  testWidgets('edita desde el panel sin perder los datos del catálogo',
      (tester) async {
    final item = InventoryItem.fromMap(
        {...stockItem('Aceite', qty: 4).toMap(), 'productId': 'p1'}, 'i1');
    firestore.inventory['r1'] = {'i1': item};
    await pump(tester, size: const Size(1400, 800));
    await tap(tester, find.text('Aceite').first);
    await tap(tester, find.text('Editar').first);
    expect(form, findsOneWidget);
    expect(text(tester, 'brand'), 'Sol');
    expect(find.text('Guardar y agregar otro'), findsNothing);

    await fill(tester, {'quantity': '7'});
    await tap(tester, find.text('Guardar'));
    expect(firestore.inventory['r1']!['i1']!.quantity, 7);
    expect(firestore.products['r1']!['p1']!.brand, 'Sol');
  });

  testWidgets('"Editar" del menú de la fila abre la misma ventana',
      (tester) async {
    final item = stockItem('Aceite');
    firestore.inventory['r1'] = {item.id: item};
    await pump(tester, size: const Size(1400, 800));
    await tap(tester, find.byIcon(Icons.more_horiz_rounded).first);
    await tap(tester, find.text('Editar artículo'));
    expect(form, findsOneWidget);
    expect(find.byType(AddEditProductScreen), findsNothing);
  });

  testWidgets('un producto sin categoría no hereda la anterior',
      (tester) async {
    firestore.products['r1']!['p2'] = Product(
        id: 'p2', name: 'Sal', barcode: '55', unit: 'kg', isArchived: false);
    await pump(tester);
    for (final byCode in [false, true]) {
      await open(tester);
      await choose(tester, 'category', 'Secos');
      if (byCode) {
        await search(tester, '55');
      } else {
        await tap(tester, find.text('Existente'));
        await choose(tester, 'existing', 'Sal');
      }
      await fill(tester, {'quantity': '1', 'min': '1'});
      await tap(tester, find.text('Guardar'));
      expect(form, findsNothing);
      expect(firestore.products['r1']!['p2']!.categoryId, isNull);
    }
  });

  testWidgets('un producto de otro local se usa, no se repite', (tester) async {
    await pump(tester);
    // Lo creó otro local de la empresa, con su propia categoría "Secos".
    firestore.products['r1']!['p2'] = Product(
      id: 'p2',
      name: 'Plato hondo',
      categoryId: 'de-otro-local',
      categoryName: 'SECOS',
      unit: 'u',
      isArchived: false,
    );
    await open(tester);
    await fill(tester, {'name': ' plato HONDO', 'quantity': '4', 'min': '1'});
    await tap(tester, find.text('Guardar'));
    expect(form, findsOneWidget);
    expect(find.textContaining('ya existe en la empresa'), findsOneWidget);
    expect(firestore.inventory['r1'] ?? {}, isEmpty);

    await tap(tester, find.text('Existente'));
    await choose(tester, 'existing', 'Plato hondo');
    await fill(tester, {'quantity': '4', 'min': '1'});
    await tap(tester, find.text('Guardar'));
    expect(form, findsNothing);
    final item = firestore.inventory['r1']!.values.single;
    expect((item.productId, item.categoryId), ('p2', 'c1'));
    expect(firestore.products['r1'], hasLength(2));
  });

  testWidgets('trae la categoría del otro local si acá no existe',
      (tester) async {
    firestore.products['r1']!['p2'] = Product(
      id: 'p2',
      name: 'Plato hondo',
      categoryId: 'de-otro-local',
      categoryName: 'Vajilla',
      unit: 'u',
      isArchived: false,
    );
    await pump(tester);
    await open(tester);
    await tap(tester, find.text('Existente'));
    await choose(tester, 'existing', 'Plato hondo');
    await fill(tester, {'quantity': '4', 'min': '1'});
    await tap(tester, find.text('Guardar'));
    expect(form, findsNothing);
    final created = firestore.categories['r1']!.values
        .singleWhere((category) => category.name == 'Vajilla');
    expect(firestore.inventory['r1']!.values.single.categoryId, created.id);
  });

  testWidgets('otro código no se queda con los datos del anterior',
      (tester) async {
    await pump(tester);
    final client = MockClient((request) async => request.url.path
            .contains('111')
        ? http.Response(
            '{"status":1,"product":{"product_name":"Galletas","brands":"Uno"}}',
            200)
        : http.Response('{"status":0}', 200));
    await http.runWithClient(() async {
      await open(tester);
      await fill(tester, {'barcode': '111'});
      await tap(tester, find.byTooltip('Buscar'));
      expect(
          [text(tester, 'name'), text(tester, 'brand')], ['Galletas', 'Uno']);
      await fill(tester, {'brand': 'Mía'});
      await fill(tester, {'barcode': '222'});
      await tap(tester, find.byTooltip('Buscar'));
    }, () => client);
    expect([text(tester, 'name'), text(tester, 'brand')], ['', 'Mía']);
    expect(text(tester, 'barcode'), '222');
  });

  testWidgets('se guarda solo con el teclado', (tester) async {
    await pump(tester);
    await open(tester);
    await fill(tester, {...complete, 'notes': 'x'});
    // Desde el último campo: Cancelar, Guardar y agregar otro, Guardar.
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(form, findsNothing);
    expect(firestore.inventory['r1'], hasLength(1));
  });

  testWidgets('mientras guarda no se puede escribir ni cerrar', (tester) async {
    await pump(tester);
    await open(tester);
    await fill(tester, complete);
    final gate = firestore.gate = Completer<void>();
    await tester.tap(find.text('Guardar y agregar otro'));
    await tester.pump();
    expect(tester.testTextInput.hasAnyClients, isFalse);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pump();
    expect(form, findsOneWidget);
    expect(find.text('¿Descartar los cambios?'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(firestore.inventory['r1']!.values.single.productName, 'Arroz');
    expect(tester.testTextInput.hasAnyClients, isTrue,
        reason: 'el foco vuelve al nombre');
  });

  testWidgets('sin respuesta del servidor avisa y se puede cerrar',
      (tester) async {
    await pump(tester);
    await open(tester);
    await fill(tester, complete);
    final gate = firestore.gate = Completer<void>();
    await tester.tap(find.text('Guardar'));
    await tester.pump(const Duration(seconds: 7));
    expect(find.textContaining('Sin respuesta'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Sin respuesta'), findsOneWidget);

    await tester.tap(find.text('Cerrar'));
    await tester.tap(find.text('Cerrar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(form, findsNothing);
    expect(find.byType(WebInventoryScreen), findsOneWidget);
    expect(find.text('¿Descartar los cambios?'), findsNothing);

    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('¡Producto guardado!'), findsOneWidget);
    expect(firestore.inventory['r1']!.values.single.productName, 'Arroz');
    await tester.pumpAndSettle();
  });

  testWidgets('un error con la ventana ya cerrada también se avisa',
      (tester) async {
    firestore.failSaving = true;
    await pump(tester);
    await open(tester);
    await fill(tester, complete);
    final gate = firestore.gate = Completer<void>();
    await tester.tap(find.text('Guardar'));
    await tester.pump(const Duration(seconds: 9));
    await tester.tap(find.text('Cerrar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('sin red'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('eliminar pide confirmación', (tester) async {
    final item = stockItem('Aceite');
    firestore.inventory['r1'] = {item.id: item};
    await pump(tester);
    await open(tester, item: item);
    await tap(tester, find.byTooltip('Eliminar artículo'));
    expect(firestore.inventory['r1'], hasLength(1));
    await tap(tester, find.text('Eliminar').last);
    expect(form, findsNothing);
    expect(firestore.inventory['r1'], isEmpty);
  });

  testWidgets('la pantalla de Android sigue guardando', (tester) async {
    await pump(tester,
        size: const Size(900, 2400),
        home: const AddEditProductScreen(restaurantId: 'r1'));
    Finder labeled(String label) => find.widgetWithText(TextFormField, label);
    await tester.enterText(labeled('Nombre *'), 'Arroz');
    await tester.enterText(labeled('Stock actual *'), '5');
    await tester.enterText(labeled('Stock mínimo *'), '2');
    await tap(tester, find.byIcon(Icons.save_outlined));
    expect(firestore.inventory['r1']!.values.single.productName, 'Arroz');
  });

  group('Android: un código del catálogo y después otro', () {
    final saveButton = find.byIcon(Icons.save_outlined);
    Finder labeled(String label) => find.widgetWithText(TextFormField, label);

    /// Lo que hace el botón "Escanear" cuando la cámara devuelve un código.
    Future<void> scan(WidgetTester tester, String code) async {
      final screen = tester.state(find.byType(AddEditProductScreen));
      (screen as ProductFormLogic).handleScannedBarcode(code);
      await tester.pumpAndSettle();
    }

    Future<void> pumpScreen(WidgetTester tester, String body,
            {InventoryItem? item}) =>
        http.runWithClient(
          () => pump(tester,
              size: const Size(900, 2400),
              home:
                  AddEditProductScreen(restaurantId: 'r1', existingItem: item)),
          () => MockClient((_) async => http.Response(body, 200)),
        );

    for (final (name, body) in const [
      (
        'que está en la base pública',
        '{"status":1,"product":{"product_name":"Galletas"}}',
      ),
      ('que no está en ningún lado', '{"status":0}'),
    ]) {
      testWidgets('$name no pisa el primero', (tester) async {
        await pumpScreen(tester, body);
        await scan(tester, '779');
        await scan(tester, '222');
        await tester.enterText(labeled('Nombre *'), 'Galletas');
        await tester.enterText(labeled('Stock actual *'), '5');
        await tester.enterText(labeled('Stock mínimo *'), '2');
        await tap(tester, saveButton);

        final products = firestore.products['r1']!;
        expect(products, hasLength(2));
        expect(
            [products['p1']!.name, products['p1']!.barcode], ['Aceite', '779']);
        final added = products.values.singleWhere((p) => p.id != 'p1');
        expect([added.name, added.barcode, added.brand, added.categoryId],
            ['Galletas', '222', null, null]);
        expect(firestore.inventory['r1']!.values.single.productId, added.id);
      });
    }

    testWidgets('al editar vuelve al producto que se editaba', (tester) async {
      firestore.products['r1']!['p2'] = Product(
          id: 'p2', name: 'Sal', brand: 'Mar', unit: 'kg', isArchived: false);
      final item = InventoryItem.fromMap(
          {...stockItem('Sal').toMap(), 'productId': 'p2'}, 'i2');
      firestore.inventory['r1'] = {'i2': item};
      await pumpScreen(tester, '{"status":0}', item: item);
      await scan(tester, '779');
      await scan(tester, '222');
      await tap(tester, saveButton);

      final products = firestore.products['r1']!;
      expect(
          [products['p1']!.name, products['p1']!.barcode], ['Aceite', '779']);
      expect([products['p2']!.name, products['p2']!.brand], ['Sal', 'Mar']);
      expect(products['p2']!.barcode, '222');
      expect(firestore.inventory['r1']!['i2']!.productId, 'p2');
    });
  });
}
