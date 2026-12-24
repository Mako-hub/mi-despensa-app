import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/screens/reports/movement_report_screen.dart';
import 'package:mi_despensa_app/screens/web/web_reports_screen.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/services/firebase_reporting_service.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/utils/movement.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;
import 'web_operations_screen_test.dart' show item, now;

typedef Sent = ({
  String format,
  ReportType type,
  String title,
  List<InventoryItem>? items,
  Map<String, dynamic>? valuation,
  Map<String, dynamic>? movements,
});

class FakeSharingService extends Fake implements SharingService {
  final sent = <Sent>[];
  Object? error;

  Future<void> _add(Sent export) async {
    if (error case final error?) throw error;
    sent.add(export);
  }

  @override
  Future<void> sharePdf({
    required ReportType reportType,
    required String title,
    required String restaurantName,
    List<InventoryItem>? inventoryItems,
    Map<String, dynamic>? valuationData,
    Map<String, dynamic>? movementData,
  }) =>
      _add((
        format: 'pdf',
        type: reportType,
        title: title,
        items: inventoryItems,
        valuation: valuationData,
        movements: movementData,
      ));

  @override
  Future<void> shareCsv({
    required ReportType reportType,
    required String title,
    List<InventoryItem>? inventoryItems,
    Map<String, dynamic>? valuationData,
    Map<String, dynamic>? movementData,
  }) =>
      _add((
        format: 'csv',
        type: reportType,
        title: title,
        items: inventoryItems,
        valuation: valuationData,
        movements: movementData,
      ));

  @override
  Future<void> printDocument({
    required ReportType reportType,
    required String title,
    required String restaurantName,
    List<InventoryItem>? inventoryItems,
    Map<String, dynamic>? valuationData,
    Map<String, dynamic>? movementData,
  }) =>
      _add((
        format: 'print',
        type: reportType,
        title: title,
        items: inventoryItems,
        valuation: valuationData,
        movements: movementData,
      ));
}

ActivityLogEntry entry(
  String type,
  String product, {
  int daysAgo = 1,
  String user = 'ana@x.com',
  Map<String, dynamic> details = const {},
}) =>
    ActivityLogEntry(
      id: '$type$product$daysAgo',
      timestamp: Timestamp.fromDate(now.subtract(Duration(days: daysAgo))),
      eventType: type,
      details: {'productName': product, ...details},
      userId: user,
      userEmail: user,
      restaurantId: 'r1',
    );

class SlowReportingService extends FirebaseReportingService {
  SlowReportingService(super.firestore);

  final pending = <Completer<Map<String, dynamic>>>[];

  @override
  Future<Map<String, dynamic>> generateInventoryMovementReport(
      String restaurantId, DateTime startDate, DateTime endDate) {
    pending.add(Completer());
    return pending.last.future;
  }
}

void main() {
  test('un reporte viejo que llega tarde no pisa al último pedido', () async {
    final service = SlowReportingService(FakeFirestoreService());
    final provider = ReportingProvider(service);
    final first = provider.generateInventoryMovementReport('r1', now, now);
    final second = provider.generateInventoryMovementReport('r2', now, now);
    service.pending[1].complete({'id': 2});
    await second;
    service.pending[0].complete({'id': 1});
    await first;
    expect(provider.inventoryMovementReport, {'id': 2});
    expect(provider.isGeneratingReport, isFalse);
  });

  test('los movimientos van y vuelven del reporte agrupado', () async {
    await initializeDateFormatting();
    final movements = Movement.fromReport({
      'movementData': {
        'Sal': [
          {
            'timestamp': Timestamp.fromDate(DateTime(2026, 5, 1)),
            'eventType': 'STOCK_CHANGE',
            'details': {'diff': 0.1 + 0.2, 'final': 5.0},
            'user': 'ana',
          },
        ],
        'Vino': [
          {
            'timestamp': Timestamp.fromDate(DateTime(2026, 5, 3)),
            'eventType': 'WASTE_OR_BREAKAGE',
            'details': {'quantity': 2.0, 'reason': ''},
            'user': 'leo',
          },
          {'timestamp': null, 'eventType': 'RARO', 'details': null},
        ],
      },
    }, 'es');
    expect([for (final m in movements) m.type],
        ['WASTE_OR_BREAKAGE', 'STOCK_CHANGE', 'RARO']);
    expect(movements[0].stockChange, -2);
    expect(movements[1].describe('es'), 'Movimiento de stock: +0.3 (Final: 5)');
    expect(movements[2].describe('es'), 'Acción: RARO');
    final again = Movement.fromReport(Movement.toReport(movements), 'es');
    expect([for (final m in again) m.product], ['Vino', 'Sal', 'Vino']);
  });

  test('cada tipo de movimiento tiene nombre y descripción', () {
    for (final lang in ['es', 'en', 'de', 'it', 'fr']) {
      for (final type in [
        'ITEM_CREATED',
        'ITEM_EDITED',
        'ITEM_DELETED',
        'STOCK_CHANGE',
        'STOCK_TAKE',
        'WASTE_OR_BREAKAGE',
        'EQUIPMENT_TRANSFER',
        'MAINTENANCE_REPORTED',
        'INVENTORY_UPDATED',
      ]) {
        final movement =
            Movement(date: null, type: type, product: 'P', user: 'u');
        expect(Movement.typeLabel(type, lang), isNot(type));
        expect(movement.describe(lang), isNot(contains('{')));
      }
    }
  });

  test('el PDF de movimientos admite historiales largos', () async {
    await initializeDateFormatting();
    final bytes = await PdfService.generateMovementPdf(
      Movement.toReport([
        for (var i = 0; i < 1200; i++)
          Movement(date: now, type: 'ITEM_EDITED', product: 'P$i', user: 'u'),
      ]),
      'T',
      'R1',
      lang: 'es',
    );
    expect(utf8.decode(bytes.take(4).toList()), '%PDF');
  });

  group('pantalla', () {
    late FakeFirestoreService firestore;
    late FakeSharingService sharing;

    Finder rowOf(String id) => find.byKey(ValueKey(id));

    Future<void> pumpScreen(
      WidgetTester tester, {
      String? tab,
      Size size = const Size(1300, 900),
      Widget? home,
      List<InventoryItem>? items,
    }) async {
      tester.view.physicalSize = size;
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
      await config.syncAfterAuth(AppUser(
          uid: 'u', role: UserRole.viewer, assignedRestaurants: ['r1']));
      final inventory = InventoryManagementProvider(firestore);
      Map<String, dynamic> expires(int days) => {
            'expiryDate': Timestamp.fromDate(
                DateTime(now.year, now.month, now.day + days)),
          };
      for (final i in items ??
          [
            item('Azafrán', quantity: 1, minimum: 0, cost: 900),
            item('Salmón', quantity: 2, cost: 50, extra: expires(-2)),
            item('Leche', quantity: 4, cost: 25, extra: expires(5)),
            item('Queso', extra: expires(25)),
          ]) {
        await inventory.addInventoryItem(i, 'r1');
      }
      firestore.logs
        ..clear()
        ..addAll([
          entry('STOCK_CHANGE', 'Salmón',
              daysAgo: 2, details: {'diff': -3, 'final': 2}),
          entry('WASTE_OR_BREAKAGE', 'Leche',
              user: 'leo@x.com', details: {'quantity': 1, 'reason': ''}),
          entry('ITEM_EDITED', 'Viejo', daysAgo: 20),
        ]);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: config),
          ChangeNotifierProvider.value(value: inventory),
          ChangeNotifierProvider(
              create: (_) => ProductCatalogProvider(firestore)),
          ChangeNotifierProvider(
              create: (_) =>
                  ReportingProvider(FirebaseReportingService(firestore))),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
          Provider<SharingService>.value(value: sharing),
        ],
        child: MaterialApp(
          home: home ?? WebReportsScreen(restaurantId: 'r1', now: () => now),
        ),
      ));
      await tester.pumpAndSettle();
      if (tab != null) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
      }
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({'app_language': 'es'});
      await initializeDateFormatting();
      firestore = FakeFirestoreService();
      sharing = FakeSharingService();
    });

    String tileValue(WidgetTester tester, String label) => tester
        .widget<WebSheetTiles>(find.byType(WebSheetTiles))
        .tiles
        .singleWhere((tile) => tile.label.toUpperCase() == label)
        .value;

    testWidgets('valor: total, orden, búsqueda y exportación', (tester) async {
      await pumpScreen(tester);
      expect(tileValue(tester, 'VALOR TOTAL'), isNotEmpty);
      expect(rowOf('Queso'), findsNothing);
      expect(tileValue(tester, 'SIN PRECIO'), '1');
      double y(String id) => tester.getTopLeft(rowOf(id)).dy;
      expect(y('Azafrán'), lessThan(y('Leche')));
      await tester.tap(find.text('VALOR'));
      await tester.pumpAndSettle();
      expect(y('Azafrán'), greaterThan(y('Leche')));

      await tester.enterText(find.byType(TextField), 'salmon');
      await tester.pumpAndSettle();
      expect(rowOf('Azafrán'), findsNothing);
      await tester.tap(find.text('CSV'));
      await tester.pumpAndSettle();
      final export = sharing.sent.single;
      expect(export.type, ReportType.inventoryValuation);
      expect(export.valuation?['totalValue'], 100);
      expect(export.title, contains('R1'));
    });

    testWidgets('stock bajo: cuánto falta y cuánto cuesta', (tester) async {
      await pumpScreen(tester, tab: 'Stock bajo');
      expect(rowOf('Azafrán'), findsNothing);
      expect(find.descendant(of: rowOf('Salmón'), matching: find.text('3 kg')),
          findsOneWidget);
      expect(tileValue(tester, 'COSTO DE REPOSICIÓN'), '\$175');
      await tester.tap(find.text('PDF'));
      await tester.pumpAndSettle();
      expect([for (final i in sharing.sent.single.items!) i.id],
          ['Salmón', 'Leche']);
    });

    testWidgets('vencimientos: cambia el plazo', (tester) async {
      await pumpScreen(tester, tab: 'Vencimientos');
      expect(find.text('HACE 2 D'), findsOneWidget);
      expect(find.text('EN 5 D'), findsOneWidget);
      expect(rowOf('Queso'), findsNothing);
      await tester.tap(find.text('30 días'));
      await tester.pumpAndSettle();
      expect(rowOf('Queso'), findsOneWidget);
      await tester.tap(find.text('Imprimir'));
      await tester.pumpAndSettle();
      expect(sharing.sent.single.format, 'print');
      expect(sharing.sent.single.title, contains('30d'));
    });

    testWidgets('movimientos: lista por fecha con filtros', (tester) async {
      await pumpScreen(tester, tab: 'Movimientos');
      expect(find.text('Viejo'), findsNothing);
      expect(tester.getTopLeft(find.text('Leche')).dy,
          lessThan(tester.getTopLeft(find.text('Salmón')).dy));
      expect(find.text('-3'), findsOneWidget);

      await tester.tap(find.text('Usuario').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'leo@x.com'));
      await tester.pumpAndSettle();
      expect(find.text('Salmón'), findsNothing);
      await tester.tap(find.text('PDF'));
      await tester.pumpAndSettle();
      expect(sharing.sent.single.movements?['totalEvents'], 1);
    });

    testWidgets('inventario completo y error al exportar', (tester) async {
      await pumpScreen(tester);
      sharing.error = Exception('sin red');
      await tester.tap(find.text('Inventario completo'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'CSV'));
      await tester.pumpAndSettle();
      expect(find.textContaining('sin red'), findsOneWidget);
    });

    testWidgets('sin productos y sin desbordes', (tester) async {
      await pumpScreen(tester, items: []);
      expect(find.byType(TextField), findsNothing);
      await pumpScreen(tester, size: const Size(832, 640));
      for (final tab in ['Stock bajo', 'Vencimientos', 'Movimientos']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: tab);
      }
    });

    testWidgets('Android describe los movimientos igual', (tester) async {
      firestore.logs.clear();
      await pumpScreen(tester,
          size: const Size(700, 1000),
          home: const MovementReportScreen(restaurantId: 'r1'));
      expect(tester.takeException(), isNull);
    });
  });
}
