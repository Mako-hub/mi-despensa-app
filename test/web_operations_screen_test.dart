import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/screens/operations/operations_hub_screen.dart';
import 'package:mi_despensa_app/screens/web/web_operations_screen.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:mi_despensa_app/utils/stock_count.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

final now = DateTime(2026, 5, 20, 12);

InventoryItem item(
  String name, {
  double quantity = 10,
  double minimum = 5,
  double? cost,
  Map<String, dynamic> extra = const {},
}) =>
    InventoryItem.fromMap({
      ...InventoryItem(
        id: name,
        productId: name,
        productName: name,
        productUnit: 'kg',
        quantity: quantity,
        inventoryUnit: 'kg',
        minimumStockLevel: minimum,
        averageCostPrice: cost,
        onShoppingList: false,
        lastUpdated: Timestamp.now(),
      ).toMap(),
      ...extra,
    }, name);

CleaningTask task(String title, String frequency, {DateTime? done}) =>
    CleaningTask(
      id: title,
      title: title,
      zone: 'Cocina caliente',
      frequency: frequency,
      lastCompletedAt: done == null ? null : Timestamp.fromDate(done),
      lastCompletedBy: done == null ? null : 'Ana',
      restaurantId: 'r1',
    );

TemperatureLog log(String id, double celsius, DateTime at) => TemperatureLog(
      id: id,
      locationId: 'l1',
      locationName: 'Heladera',
      temperatureCelsius: celsius,
      isInRange: celsius <= 4,
      recordedBy: 'Ana',
      timestamp: Timestamp.fromDate(at),
      restaurantId: 'r1',
    );

/// Retiene las respuestas y puede fallar, para probar demoras y cortes.
class SlowFirestoreService extends FakeFirestoreService {
  Completer<void>? patchGate;
  final taskGates = <String, Completer<void>>{};
  bool failTasks = false;

  @override
  Future<void> patchInventoryItem(
      String itemId, String restaurantId, Map<String, dynamic> changes,
      {double quantityDelta = 0, ActivityLogEntry? log}) async {
    await patchGate?.future;
    await super.patchInventoryItem(itemId, restaurantId, changes,
        quantityDelta: quantityDelta, log: log);
  }

  @override
  Future<List<CleaningTask>> getCleaningTasks(String restaurantId) async {
    await taskGates[restaurantId]?.future;
    if (failTasks) throw Exception('sin red');
    return super.getCleaningTasks(restaurantId);
  }
}

void main() {
  test('al cambiar de local no quedan ni llegan datos del anterior', () async {
    final firestore = SlowFirestoreService();
    firestore.cleaningTasks['r1'] = {'Pisos': task('Pisos', 'daily')};
    firestore.taskGates['r1'] = Completer();
    final provider = InventoryManagementProvider(firestore)
      ..startWatchingInventory('r1');
    final late = provider.loadCleaningTasks('r1');
    provider.startWatchingInventory('r2');
    firestore.taskGates['r1']!.complete();
    await late;
    expect(provider.cleaningTasks, isEmpty);
    provider.dispose();
  });

  test('el borrador del conteo es de un solo usuario y local', () {
    final provider = InventoryManagementProvider(FakeFirestoreService());
    provider.stockCountDraftOf('r1/ana')['A'] = '3';
    expect(provider.stockCountDraftOf('r1/ana'), {'A': '3'});
    expect(provider.stockCountDraftOf('r1/leo'), isEmpty);
  });

  test('una tarea dura hecha lo que dice su frecuencia', () {
    bool doneAfter(String frequency, int days) =>
        task('t', frequency, done: DateTime(2026, 5, 20 - days, 23, 50))
            .isDoneAt(DateTime(2026, 5, 20, 0, 10));
    expect(doneAfter('daily', 0), isTrue);
    expect(doneAfter('daily', 1), isFalse);
    expect(doneAfter('shift', 1), isFalse);
    expect(doneAfter('weekly', 6), isTrue);
    expect(doneAfter('weekly', 7), isFalse);
    expect(doneAfter('monthly', 29), isTrue);
    expect(doneAfter('monthly', 30), isFalse);
    expect(task('t', 'weekly').isDoneAt(now), isFalse);
  });

  test('el conteo valoriza faltantes y sobrantes por separado', () {
    final count = StockCount.of([
      item('A', cost: 10),
      item('B', cost: 5),
      item('C'),
      item('D', cost: 5),
      item('E'),
      item('F'),
    ], {
      'A': '8,5',
      'B': '12',
      'C': '9',
      'D': '10',
      'E': '1.2.3',
      'F': '  ',
      'borrado': '4',
    });
    expect(count.quantities, {'A': 8.5, 'B': 12, 'C': 9, 'D': 10});
    expect(count.missingValue, -15);
    expect(count.surplusValue, 10);
    expect(count.unpricedCount, 1);
    expect(count.invalidIds, {'E'});
  });

  test('el PDF de frío admite períodos largos', () async {
    await initializeDateFormatting();
    final logs = [for (var i = 0; i < 1500; i++) log('$i', 3, now)];
    final bytes = await PdfService.generateTemperatureHaccpPdf(logs, 'T', 'R1',
        lang: 'es');
    expect(bytes, isNotEmpty);
  });

  group('pantallas', () {
    late FakeFirestoreService firestore;
    late InventoryManagementProvider provider;

    InventoryItem stored(String id) => firestore.inventory['r1']![id]!;
    Finder inRow(String id, Finder finder) =>
        find.descendant(of: find.byKey(ValueKey(id)), matching: finder);

    Future<void> pumpScreen(
      WidgetTester tester, {
      String? tab,
      UserRole role = UserRole.restaurantManager,
      Size size = const Size(1300, 900),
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
      await config.syncAfterAuth(AppUser(
          uid: 'u',
          name: 'Leo',
          role: UserRole.viewer,
          assignedRestaurants: ['r1']));
      final inventory = provider = InventoryManagementProvider(firestore);
      for (final i in [
        item('Agotado', quantity: 0, extra: {'locationId': 'l1'}),
        item('Bajo', quantity: 2, cost: 10),
        item('Normal', cost: 4),
        item('Marcado', extra: {'isOutOfService86': true}),
        item('Batidora', minimum: 0, extra: {
          'itemType': ItemType.equipment.name,
          'station': 'Cocina caliente',
        }),
      ]) {
        await inventory.addInventoryItem(i, 'r1');
      }
      firestore.locations['r1'] = {
        'l1': InventoryLocation(
          id: 'l1',
          name: 'Heladera',
          restaurantId: 'r1',
          isColdStorage: true,
          minTempCelsius: 0,
          maxTempCelsius: 4,
        ),
        'l2': InventoryLocation(id: 'l2', name: 'Depósito', restaurantId: 'r1'),
      };
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: config),
          ChangeNotifierProvider.value(value: inventory),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ],
        child: MaterialApp(
          home: home ?? WebOperationsScreen(restaurantId: 'r1', now: () => now),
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
    });

    testWidgets('app: el tablero 86 pone una tarjeta por fila en el celular',
        (tester) async {
      // El primero es el nombre; después viene la etiqueta "Agotado".
      double topOf(String name) => tester.getTopLeft(find.text(name).first).dy;

      await pumpScreen(tester,
          size: const Size(400, 900), home: const OperationsHubScreen());
      expect(tester.takeException(), isNull);
      expect((topOf('Agotado') - topOf('Marcado')).abs(), greaterThan(50));
      // El nombre entra en un solo renglón.
      expect(tester.getSize(find.text('Agotado').first).height, lessThan(30));
    });

    testWidgets('app: el tablero 86 pone dos tarjetas por fila en tablets',
        (tester) async {
      // El primero es el nombre; después viene la etiqueta "Agotado".
      double topOf(String name) => tester.getTopLeft(find.text(name).first).dy;

      await pumpScreen(tester,
          size: const Size(900, 900), home: const OperationsHubScreen());
      // El botón de una de ellas corre apenas el nombre.
      expect(topOf('Agotado'), closeTo(topOf('Marcado'), 12));
    });

    testWidgets('tablero: marca 86 y manda lo elegido a Compras',
        (tester) async {
      await pumpScreen(tester);
      expect(find.text('Normal'), findsNothing);
      expect(find.text('Agotado'), findsWidgets);
      await tester.tap(inRow('Bajo', find.byType(Checkbox)));
      await tester.pumpAndSettle();
      expect(find.text('1 seleccionado'), findsOneWidget);
      await tester.tap(find.text('AGOTADOS'));
      await tester.pumpAndSettle();
      // Lo que se deja de ver no queda marcado.
      expect(find.text('1 seleccionado'), findsNothing);
      expect(find.byKey(const ValueKey('Agotado')), findsOneWidget);
      expect(find.byKey(const ValueKey('Bajo')), findsNothing);
      await tester.tap(find.text('TOTAL'));
      await tester.pumpAndSettle();

      await tester.tap(inRow('Bajo', find.text('Marcar agotado')));
      await tester.pumpAndSettle();
      expect(stored('Bajo').isOutOfService86, isTrue);
      await tester.tap(inRow('Marcado', find.text('Ya hay')));
      await tester.pumpAndSettle();
      expect(stored('Marcado').isOutOfService86, isFalse);
      expect(find.text('Marcado'), findsNothing);

      await tester.tap(inRow('Agotado', find.byType(Checkbox)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar a Compras'));
      await tester.pumpAndSettle();
      expect(stored('Agotado').onShoppingList, isTrue);
      expect(stored('Agotado').quantityToBuy, 5);
      expect(stored('Bajo').onShoppingList, isFalse);
    });

    testWidgets('conteo: Enter baja de fila y guarda solo lo escrito',
        (tester) async {
      await pumpScreen(tester, tab: 'Conteo');
      final fields = find.descendant(
          of: find.byType(ListView), matching: find.byType(TextField));
      expect(tester.getSize(fields.first).height, 22); // toda la fila
      // Orden: Agotado, Bajo, Batidora, Marcado, Normal.
      await tester.tap(fields.at(1));
      await tester.pump();
      tester.testTextInput.enterText('1');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      final next = tester.widget<EditableText>(find.descendant(
          of: fields.at(2), matching: find.byType(EditableText)));
      expect(next.focusNode.hasFocus, isTrue);

      await tester.enterText(fields.at(4), '12');
      await tester.pumpAndSettle();
      expect(inRow('Bajo', find.text('-1 kg')), findsOneWidget);
      expect(inRow('Normal', find.text('+2 kg')), findsOneWidget);
      expect(find.textContaining('Faltantes −\$10'), findsOneWidget);
      expect(find.textContaining('Sobrantes +\$8'), findsOneWidget);
      expect(find.textContaining('Diferencia neta −\$2'), findsOneWidget);
      expect(stored('Bajo').quantity, 2);

      // Cambiar de pestaña no pierde lo cargado.
      await tester.tap(find.text('Equipos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conteo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar conteo (2 ítems)'));
      await tester.pumpAndSettle();
      expect(stored('Bajo').quantity, 1);
      expect(stored('Normal').quantity, 12);
      expect(stored('Marcado').lastStockTakeDate, isNull);
      expect(provider.stockCountDraft, isEmpty);
      expect(find.textContaining('Faltantes'), findsNothing);
      expect(tester.widget<TextField>(fields.at(1)).controller?.text, isEmpty);
    });

    testWidgets('conteo: no guarda con una cantidad inválida', (tester) async {
      await pumpScreen(tester, tab: 'Conteo');
      final fields = find.descendant(
          of: find.byType(ListView), matching: find.byType(TextField));
      await tester.enterText(fields.at(0), '3');
      await tester.enterText(fields.at(1), '1.2.3');
      await tester.pumpAndSettle();
      expect(find.text('Hay cantidades que no son válidas.'), findsOneWidget);
      await tester.tap(find.text('Guardar conteo (1 ítems)'));
      await tester.pumpAndSettle();
      expect(stored('Agotado').quantity, 0);
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(provider.stockCountDraft, isEmpty);
    });

    testWidgets('frío: mide sin pisar la ficha del equipo', (tester) async {
      firestore.temperatureLogs['r1'] = [
        log('nuevo', 3, now.subtract(const Duration(days: 1))),
        log('viejo', 3.5, now.subtract(const Duration(days: 30))),
      ];
      await pumpScreen(tester, tab: 'Frío HACCP');
      expect(find.text('0 … 4 °C'), findsOneWidget);
      expect(find.text('Depósito'), findsNothing);
      expect(find.text('3.0 °C'), findsOneWidget);
      // Fuera del período de siete días.
      expect(find.text('3.5 °C'), findsNothing);

      // Otra persona cambia el rango después de cargada la pantalla.
      firestore.locations['r1']!['l1'] =
          firestore.locations['r1']!['l1']!.copyWith(maxTempCelsius: 6);
      await tester.tap(find.text('Medir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Registrar'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresá un número válido'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '9,5');
      await tester.tap(find.text('Registrar'));
      await tester.pumpAndSettle();
      final saved = firestore.locations['r1']!['l1']!;
      expect(saved.lastTempCelsius, 9.5);
      expect(saved.maxTempCelsius, 6);
      expect(firestore.temperatureLogs['r1']!.first.recordedBy, 'Leo');
      expect(find.textContaining('ALERTA'), findsOneWidget);
      expect(find.text('9.5 °C'), findsWidgets);
    });

    testWidgets('limpieza: filtra, completa y elimina', (tester) async {
      firestore.cleaningTasks['r1'] = {
        for (final t in [
          task('Campana', 'weekly',
              done: now.subtract(const Duration(days: 3))),
          task('Pisos', 'daily', done: now.subtract(const Duration(days: 1))),
        ])
          t.id: t,
      };
      await pumpScreen(tester, tab: 'Limpieza');
      expect(inRow('Campana', find.text('HECHA')), findsOneWidget);
      expect(inRow('Pisos', find.text('PENDIENTE')), findsOneWidget);
      expect(find.textContaining('Ana'), findsNWidgets(2));
      await tester.tap(find.text('PENDIENTES'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('Campana')), findsNothing);
      expect(find.byKey(const ValueKey('Pisos')), findsOneWidget);
      await tester.tap(find.text('TOTAL'));
      await tester.pumpAndSettle();

      // Otra persona cambia el título mientras tanto.
      firestore.cleaningTasks['r1']!['Pisos'] =
          firestore.cleaningTasks['r1']!['Pisos']!.copyWith(title: 'Pisos 2');
      await tester.tap(inRow('Pisos', find.text('Marcar hecha')));
      await tester.pumpAndSettle();
      final saved = firestore.cleaningTasks['r1']!['Pisos']!;
      expect(saved.lastCompletedBy, 'Leo');
      expect(saved.title, 'Pisos 2');

      await tester
          .tap(inRow('Campana', find.byIcon(Icons.delete_outline_rounded)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(firestore.cleaningTasks['r1']!.keys, ['Pisos']);
    });

    testWidgets('conteo: un error se avisa aunque se cambie de pestaña',
        (tester) async {
      final slow = SlowFirestoreService();
      firestore = slow;
      await pumpScreen(tester, tab: 'Conteo');
      final fields = find.descendant(
          of: find.byType(ListView), matching: find.byType(TextField));
      await tester.enterText(fields.first, '3');
      await tester.pumpAndSettle();
      final gate = slow.patchGate = Completer();
      await tester.tap(find.text('Guardar conteo (1 ítems)'));
      await tester.pump();
      await tester.tap(find.text('Equipos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conteo'));
      await tester.pumpAndSettle();
      // Mientras guarda no se puede volver a guardar.
      expect(tester.widget<TextField>(fields.first).enabled, isFalse);
      gate.completeError(Exception('sin red'));
      await tester.pumpAndSettle();
      expect(find.textContaining('sin red'), findsOneWidget);
      expect(provider.stockCountDraft, {'Agotado': '3'});
      expect(tester.widget<TextField>(fields.first).enabled, isTrue);
    });

    testWidgets('limpieza: una tarea hecha se puede volver a registrar',
        (tester) async {
      firestore.cleaningTasks['r1'] = {
        'Bacha': task('Bacha', 'shift', done: now)
      };
      await pumpScreen(tester, tab: 'Limpieza');
      expect(find.text('HECHA'), findsOneWidget);
      await tester.tap(find.text('Marcar hecha'));
      await tester.pumpAndSettle();
      expect(firestore.cleaningTasks['r1']!['Bacha']!.lastCompletedBy, 'Leo');
    });

    testWidgets('limpieza: un corte no se muestra como lista vacía',
        (tester) async {
      firestore = SlowFirestoreService()..failTasks = true;
      await pumpScreen(tester, tab: 'Limpieza');
      expect(find.textContaining('sin red'), findsOneWidget);
    });

    testWidgets('limpieza: crea una tarea mensual', (tester) async {
      await pumpScreen(tester, tab: 'Limpieza');
      await tester.tap(find.text('Nueva tarea'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Desagües');
      await tester.tap(find.text('Diario'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mensual').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();
      final created = firestore.cleaningTasks['r1']!.values.single;
      expect(created.frequency, 'monthly');
      expect(find.text('Desagües'), findsOneWidget);
    });

    testWidgets('equipos: traslada y reporta una falla', (tester) async {
      await pumpScreen(tester, tab: 'Equipos');
      expect(find.text('Normal'), findsNothing);
      await tester.tap(find.text('EN MANTENIMIENTO'));
      await tester.pumpAndSettle();
      expect(find.text('Prestar / Mover'), findsNothing);
      expect(find.text('Sin resultados'), findsOneWidget);
      await tester.tap(find.text('TOTAL'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Prestar / Mover'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Depósito').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar traslado'));
      await tester.pumpAndSettle();
      expect(stored('Batidora').locationId, 'l2');
      expect(find.text('Traslado registrado en el historial.'), findsOneWidget);

      await tester.tap(find.text('Reportar falla'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'No enciende');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(stored('Batidora').equipmentStatus, EquipmentStatus.maintenance);
      expect(stored('Batidora').issueNotes, 'No enciende');
      expect(find.text('Marcar OK'), findsOneWidget);

      // Llevarlo al taller no lo da por reparado.
      await tester.tap(find.text('Prestar / Mover'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Taller');
      await tester.tap(find.text('Confirmar traslado'));
      await tester.pumpAndSettle();
      expect(stored('Batidora').subLocation, 'Taller');
      expect(stored('Batidora').equipmentStatus, EquipmentStatus.maintenance);
    });

    testWidgets('un observador no puede cambiar nada', (tester) async {
      firestore.cleaningTasks['r1'] = {'Pisos': task('Pisos', 'daily')};
      await pumpScreen(tester, role: UserRole.viewer);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Marcar agotado'), findsNothing);
      for (final (tab, action) in [
        ('Frío HACCP', 'Medir'),
        ('Limpieza', 'Marcar hecha'),
        ('Limpieza', 'Nueva tarea'),
        ('Equipos', 'Reportar falla'),
      ]) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(find.text(action), findsNothing);
      }
    });

    testWidgets('sin desbordes en la ventana más angosta', (tester) async {
      firestore.cleaningTasks['r1'] = {'Pisos': task('Pisos', 'daily')};
      firestore.temperatureLogs['r1'] = [log('a', 3, now)];
      await pumpScreen(tester, size: const Size(832, 640));
      for (final tab in ['Conteo', 'Frío HACCP', 'Limpieza', 'Equipos']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: tab);
      }
    });

    testWidgets('Android usa las mismas acciones', (tester) async {
      firestore.cleaningTasks['r1'] = {'Pisos': task('Pisos', 'weekly')};
      await pumpScreen(tester,
          size: const Size(700, 1000),
          home: const OperationsHubScreen(initialTab: 2));
      await tester.tap(find.text('Medir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '2');
      await tester.tap(find.text('Registrar'));
      await tester.pumpAndSettle();
      expect(firestore.locations['r1']!['l1']!.lastTempCelsius, 2);
      await tester.tap(find.text('Limpieza'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.radio_button_unchecked_rounded));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    });
  });
}
