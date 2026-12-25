import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

double _number(Object? value) => (value as num?)?.toDouble() ?? 0;

/// Cómo cambió el stock de un producto en el mes. Siempre cierra:
/// inicial + compras + envíos − retiros − mermas + ajustes = final.
class ClosureLine {
  final String productId;
  final String product;
  final String unit;
  final double opening;
  final double purchases;

  /// Recibido de otros locales menos lo enviado.
  final double transfers;
  final double withdrawals;
  final double waste;

  /// Conteos, correcciones a mano, altas y bajas de productos.
  final double adjustments;
  final double closing;

  const ClosureLine({
    required this.productId,
    required this.product,
    required this.unit,
    this.opening = 0,
    this.purchases = 0,
    this.transfers = 0,
    this.withdrawals = 0,
    this.waste = 0,
    this.adjustments = 0,
    this.closing = 0,
  });

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'product': product,
        'unit': unit,
        'opening': opening,
        'purchases': purchases,
        'transfers': transfers,
        'withdrawals': withdrawals,
        'waste': waste,
        'adjustments': adjustments,
        'closing': closing,
      };

  static ClosureLine fromMap(Map<String, dynamic> map) => ClosureLine(
        productId: '${map['productId'] ?? ''}',
        product: '${map['product'] ?? ''}',
        unit: '${map['unit'] ?? ''}',
        opening: _number(map['opening']),
        purchases: _number(map['purchases']),
        transfers: _number(map['transfers']),
        withdrawals: _number(map['withdrawals']),
        waste: _number(map['waste']),
        adjustments: _number(map['adjustments']),
        closing: _number(map['closing']),
      );
}

/// Un área que retiró en el mes. Su gasto va aparte, en [ClosureCosts].
typedef ClosureArea = ({String id, String name, int times});

/// La plata del mes. Se guarda aparte porque el equipo no puede verla.
class ClosureCosts {
  final Map<String, double> areas;
  final double waste;

  /// Productos retirados o perdidos que no tienen precio.
  final int unpriced;

  const ClosureCosts({
    this.areas = const {},
    this.waste = 0,
    this.unpriced = 0,
  });

  double get areasTotal => areas.values.fold(0, (sum, value) => sum + value);

  Map<String, dynamic> toMap() =>
      {'areas': areas, 'waste': waste, 'unpriced': unpriced};

  static ClosureCosts fromMap(Map<String, dynamic> map) => ClosureCosts(
        areas: {
          for (final MapEntry(:key, :value)
              in (map['areas'] as Map? ?? const {}).entries)
            '$key': _number(value),
        },
        waste: _number(map['waste']),
        unpriced: (map['unpriced'] as num?)?.toInt() ?? 0,
      );
}

/// Resumen de un mes de un local.
class MonthlyClosure {
  /// Primer día del mes.
  final DateTime month;
  final List<ClosureLine> lines;
  final List<ClosureArea> areas;

  /// null = quien mira no puede ver precios.
  final ClosureCosts? costs;

  /// null = todavía sin cerrar: son las cuentas hasta ahora.
  final DateTime? closedAt;
  final String? closedBy;
  final String? closedByName;

  const MonthlyClosure({
    required this.month,
    this.lines = const [],
    this.areas = const [],
    this.costs,
    this.closedAt,
    this.closedBy,
    this.closedByName,
  });

  /// Ej. "2026-03".
  static String idOf(DateTime month) =>
      '${month.year}-${'${month.month}'.padLeft(2, '0')}';

  String get id => idOf(month);
  bool get isClosed => closedAt != null;

  MonthlyClosure close({
    required DateTime at,
    required String by,
    required String byName,
  }) =>
      MonthlyClosure(
        month: month,
        lines: lines,
        areas: areas,
        costs: costs,
        closedAt: at,
        closedBy: by,
        closedByName: byName,
      );

  /// Sin la plata: esto lo lee todo el equipo.
  Map<String, dynamic> toMap() => {
        'lines': [for (final line in lines) line.toMap()],
        'areas': [
          for (final area in areas)
            {'id': area.id, 'name': area.name, 'times': area.times},
        ],
        'closedAt': closedAt == null ? null : Timestamp.fromDate(closedAt!),
        'closedBy': closedBy,
        'closedByName': closedByName,
      };

  static MonthlyClosure fromMap(
    Map<String, dynamic> map,
    DateTime month, {
    Map<String, dynamic>? costs,
  }) =>
      MonthlyClosure(
        month: month,
        lines: [
          for (final line in map['lines'] as List? ?? const [])
            ClosureLine.fromMap(Map<String, dynamic>.from(line as Map)),
        ],
        areas: [
          for (final area in map['areas'] as List? ?? const [])
            (
              id: '${area['id']}',
              name: '${area['name']}',
              times: (area['times'] as num?)?.toInt() ?? 0,
            ),
        ],
        costs: costs == null ? null : ClosureCosts.fromMap(costs),
        closedAt: (map['closedAt'] as Timestamp?)?.toDate(),
        closedBy: map['closedBy'] as String?,
        closedByName: map['closedByName'] as String?,
      );
}
