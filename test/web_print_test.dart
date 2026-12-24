import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_screen.dart';
import 'package:mi_despensa_app/screens/web/web_operations_screen.dart';
import 'package:mi_despensa_app/screens/web/web_purchases_screen.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/services/print_sheet.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inventory_query_test.dart' show now, stockItem;
import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

/// Guarda lo que se manda a imprimir en vez de abrir la ventana.
class FakePrinter extends Fake implements SharingService {
  final sheets = <PrintSheet>[];
  final labels = <QrLabelSpec>[];
  final titles = <String>[];
  Object? error;

  @override
  Future<void> printSheet(
    PrintSheet sheet, {
    required String restaurantName,
    required String lang,
  }) async {
    if (error case final error?) throw error;
    expect(restaurantName, 'R1');
    sheets.add(sheet);
  }

  @override
  Future<void> printLabels(
    List<QrLabelSpec> labels, {
    required String title,
    required String restaurantName,
    required String lang,
  }) async {
    this.labels.addAll(labels);
    titles.add(title);
  }
}

InventoryItem order(String name, {double? buy, String? supplier}) =>
    InventoryItem.fromMap({
      ...stockItem(name, supplier: supplier).toMap(),
      'onShoppingList': true,
      'quantityToBuy': buy,
      'lastPurchasePrice': 5,
    }, name);

void main() {
  late FakeFirestoreService firestore;
  late FakePrinter printer;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_language': 'es'});
    await initializeDateFormatting();
    firestore = FakeFirestoreService();
    printer = FakePrinter();
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget home, {
    List<InventoryItem> items = const [],
    double width = 1300,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    firestore.restaurants['r1'] = Restaurant(
      id: 'r1',
      name: 'R1',
      address: 'A',
      ownerId: 'u',
      assignedUsers: ['u'],
      userRoles: {},
      joinCode: 'AAAA1111',
    );
    final config = AppConfigProvider(FakeAuthService(), firestore);
    final inventory = InventoryManagementProvider(firestore);
    await config.syncAfterAuth(
        AppUser(uid: 'u', role: UserRole.viewer, assignedRestaurants: ['r1']));
    await inventory.saveSupplier(
        Supplier(id: 's1', name: 'Mar SA', phone: '555', restaurantId: 'r1'));
    for (final item in items) {
      await inventory.addInventoryItem(item, 'r1');
    }
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider.value(value: inventory),
        ChangeNotifierProvider(
            create: (_) => ProductCatalogProvider(firestore)),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        Provider<SharingService>.value(value: printer),
      ],
      child: MaterialApp(home: Scaffold(body: home)),
    ));
    await tester.pumpAndSettle();
  }

  Future<PrintSheet> printFrom(WidgetTester tester, [int index = 0]) async {
    await tester.tap(find.text('Imprimir').at(index));
    await tester.pumpAndSettle();
    return printer.sheets.last;
  }

  List<String?> firstColumn(PrintSheet sheet, [int section = 0]) =>
      [for (final row in sheet.sections[section].rows) row.first];
  List<String> blanks(PrintSheet sheet) => [
        for (final column in sheet.sections.single.columns)
          if (column.blank) column.label,
      ];

  group('hoja', () {
    test('cambia los caracteres que la letra del PDF no tiene', () {
      expect(printableText('Ñandú × 2 — “œuf” 5 €… 日'),
          'Ñandú × 2 - "oeuf" 5 EUR... ?');
      expect(printableText('Jamo\u0301n'), 'Jamon');
    });

    test('con muchas columnas va apaisada', () {
      PrintSheet sheet(int columns) => PrintSheet(title: 'T', sections: [
            PrintSection(
              columns: List.filled(columns, const PrintColumn('C')),
              rows: const [],
            ),
          ]);
      expect(sheet(7).landscape, isFalse);
      expect(sheet(8).landscape, isTrue);
    });

    test('arma listas largas, con columnas vacías y datos faltantes', () async {
      final bytes = await buildSheetPdf(
        PrintSheet(title: 'Conteo — €', note: 'Heladera', sections: [
          PrintSection(
            title: 'A',
            total: '\$5',
            columns: const [PrintColumn('Producto'), PrintColumn.blank('Nº')],
            rows: [
              for (var i = 0; i < 400; i++) [i.isEven ? 'Ítem $i' : null],
            ],
          ),
        ]),
        restaurantName: 'R1',
        lang: 'es',
      );
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });
  });

  test('una nota larguísima no traba el armado', () async {
    for (final long in ['palabra ' * 2000, 'x' * 9000, 'a\n' * 900]) {
      expect(clipText(long).length, lessThanOrEqualTo(303));
      final bytes = await buildSheetPdf(
        PrintSheet(title: 'T', note: long, sections: [
          PrintSection(
            title: 'Proveedor',
            note: long,
            columns: [
              for (var i = 0; i < 9; i++)
                PrintColumn('C$i', flex: i == 0 ? 1 : 4),
            ],
            rows: [List.filled(9, long)],
          ),
        ]),
        restaurantName: 'R1',
        lang: 'es',
      );
      expect(bytes, isNotEmpty);
    }
    expect(clipText(' corta '), 'corta');
  });

  group('inventario', () {
    final items = [
      stockItem('Arroz', qty: 20, cost: 2),
      stockItem('Lomo', qty: 5, min: 8),
      stockItem('Salmón', qty: 3),
    ];
    final screen = WebInventoryScreen(restaurantId: 'r1', now: () => now);

    testWidgets('imprime lo filtrado y en el orden que se ve', (tester) async {
      await pumpScreen(tester, screen, items: items);
      expect(firstColumn(await printFrom(tester)), ['Arroz', 'Lomo', 'Salmón']);

      await tester.tap(find.text('STOCK'));
      await tester.pumpAndSettle();
      expect(firstColumn(await printFrom(tester)), ['Salmón', 'Lomo', 'Arroz']);

      await tester.enterText(find.byType(TextField), 'lomo');
      await tester.pumpAndSettle();
      final sheet = await printFrom(tester);
      expect(firstColumn(sheet), ['Lomo']);
      expect(sheet.note, '1 artículo · "lomo"');
    });

    testWidgets('las etiquetas son las de lo marcado', (tester) async {
      await pumpScreen(tester, screen, items: items, width: 1400);
      for (final id in ['Arroz', 'Salmón']) {
        await tester.tap(find.descendant(
            of: find.byKey(ValueKey(id)), matching: find.byType(Checkbox)));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Etiquetas QR'));
      await tester.pumpAndSettle();
      expect([for (final label in printer.labels) label.code],
          ['ITEM:Arroz', 'ITEM:Salmón']);
      expect(printer.titles, ['Etiquetas QR']);
    });

    testWidgets('si falla la impresión se avisa', (tester) async {
      printer.error = Exception('sin impresora');
      await pumpScreen(tester, screen, items: items);
      await tester.tap(find.text('Imprimir'));
      await tester.pumpAndSettle();
      expect(find.textContaining('sin impresora'), findsOneWidget);
    });
  });

  group('compras', () {
    testWidgets('imprime todo o un solo proveedor, sin lo que está en cero',
        (tester) async {
      await pumpScreen(
        tester,
        const WebPurchasesScreen(restaurantId: 'r1'),
        width: 1000,
        items: [
          order('Pulpo', buy: 2, supplier: 's1'),
          order('Atún', supplier: 's1'),
          order('Sal', buy: 1),
        ],
      );
      final all = await printFrom(tester);
      expect([for (final section in all.sections) section.title],
          ['Mar SA', 'Sin proveedor asignado']);
      expect(firstColumn(all), ['Pulpo']);

      final one = await printFrom(tester, 1);
      expect(one.sections.single.title, 'Mar SA');
      expect(one.sections.single.note, '555');
      expect(one.sections.single.rows, [
        ['Pulpo', '2 kg', '\$10'],
      ]);
    });
  });

  group('operaciones', () {
    Future<void> open(WidgetTester tester, String tab,
        {List<InventoryItem> items = const []}) async {
      await pumpScreen(
        tester,
        WebOperationsScreen(restaurantId: 'r1', now: () => now),
        items: items,
        width: 832,
      );
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
    }

    testWidgets('el tablero respeta el casillero y el orden', (tester) async {
      await open(tester, 'Tablero 86', items: [
        stockItem('Arroz', qty: 1, min: 5),
        stockItem('Lomo', qty: 0),
        stockItem('Vino', qty: 0),
      ]);
      expect(firstColumn(await printFrom(tester)), ['Lomo', 'Vino', 'Arroz']);
      await tester.tap(find.text('PRODUCTO'));
      await tester.pumpAndSettle();
      expect(firstColumn(await printFrom(tester)), ['Arroz', 'Lomo', 'Vino']);
      await tester.tap(find.text('AGOTADOS / 86'));
      await tester.pumpAndSettle();
      expect(firstColumn(await printFrom(tester)), ['Lomo', 'Vino']);
    });

    testWidgets('el conteo deja la columna para anotar', (tester) async {
      await open(tester, 'Conteo', items: [stockItem('Arroz', qty: 4)]);
      final sheet = await printFrom(tester);
      expect(sheet.sections.single.rows, [
        ['Arroz', null, '4 kg'],
      ]);
      expect(blanks(sheet), ['Contado']);
    });

    testWidgets('la limpieza deja lugar para marcar y firmar', (tester) async {
      firestore.cleaningTasks['r1'] = {
        'a': CleaningTask(
          id: 'a',
          title: 'Pisos',
          zone: 'Barra',
          frequency: 'daily',
          chemicalNotes: 'Lavandina',
          restaurantId: 'r1',
        ),
      };
      await open(tester, 'Limpieza');
      final sheet = await printFrom(tester);
      expect(firstColumn(sheet).single, contains('Lavandina'));
      expect(blanks(sheet), ['Hecho', 'Firma']);
    });

    testWidgets('el frío lleva equipos y mediciones', (tester) async {
      firestore.locations['r1'] = {
        'l1': InventoryLocation(
          id: 'l1',
          name: 'Heladera',
          restaurantId: 'r1',
          isColdStorage: true,
          maxTempCelsius: 4,
          lastTempCelsius: 9,
        ),
      };
      firestore.temperatureLogs['r1'] = [
        TemperatureLog(
          id: 't',
          locationId: 'l1',
          locationName: 'Heladera',
          temperatureCelsius: 9,
          isInRange: false,
          recordedBy: 'Ana',
          timestamp: Timestamp.fromDate(now.subtract(const Duration(hours: 1))),
          restaurantId: 'r1',
        ),
      ];
      await open(tester, 'Frío HACCP');
      final sheet = await printFrom(tester);
      expect(sheet.sections, hasLength(2));
      expect(sheet.sections.first.rows.single, contains('9.0 °C'));
      expect(sheet.sections.last.rows.single, contains('Ana'));
    });

    testWidgets('los equipos incluyen las notas', (tester) async {
      await open(tester, 'Equipos', items: [
        InventoryItem.fromMap({
          ...stockItem('Horno').toMap(),
          'itemType': ItemType.equipment.name,
          'technicalNotes': 'Gas',
        }, 'Horno'),
      ]);
      final sheet = await printFrom(tester);
      expect(sheet.sections.single.rows.single,
          ['Horno', 'Operativo', null, null, 'Gas']);
    });
  });

  testWidgets('sin nada para imprimir el botón queda apagado', (tester) async {
    await pumpScreen(
      tester,
      WebInventoryScreen(restaurantId: 'r1', now: () => now),
      items: [stockItem('Arroz')],
    );
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<WebButton>(find.widgetWithText(WebButton, 'Imprimir'))
            .enabled,
        isFalse);
  });
}
