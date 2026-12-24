import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

enum OrderStatus { sent, received, cancelled }

/// Un producto de un pedido. Las cantidades y los precios van por unidad de
/// compra (caja, bulto…); [factor] dice cuántas de inventario trae cada una.
class OrderLine {
  final String itemId;
  final String productId;
  final String productName;
  final String unit;
  final double factor;
  final double ordered;
  final double received;

  /// Lo que falta ya no va a llegar.
  final bool closed;

  /// Precio de la última compra al hacer el pedido. Como los demás datos de
  /// plata, null si no se puede ver o no se sabe.
  final double? expectedPrice;

  /// Último precio cargado al recibir.
  final double? price;

  /// Lo pagado por [pricedQuantity], la parte que se recibió con precio.
  final double paid;
  final double pricedQuantity;

  const OrderLine({
    required this.itemId,
    required this.productId,
    required this.productName,
    required this.unit,
    this.factor = 1,
    required this.ordered,
    this.received = 0,
    this.closed = false,
    this.expectedPrice,
    this.price,
    this.paid = 0,
    this.pricedQuantity = 0,
  });

  double get _short => received < ordered ? ordered - received : 0;

  /// Lo que todavía puede llegar.
  double get remaining => closed ? 0 : _short;

  /// Lo que se dio por no entregado.
  double get missing => closed ? _short : 0;

  bool get isSettled => remaining == 0;

  double? get orderedCost =>
      expectedPrice == null ? null : expectedPrice! * ordered;

  /// Lo pagado; lo recibido sin precio cuenta al precio esperado. null si no se
  /// sabe el precio de una parte.
  double? get receivedCost {
    final unpriced = received - pricedQuantity;
    if (unpriced <= 0) return paid;
    final expected = expectedPrice;
    return expected == null ? null : paid + unpriced * expected;
  }

  /// Cuánto cambió el precio desde la compra anterior: 0,1 es 10 % más caro.
  double? get priceChange {
    final before = expectedPrice;
    final now = price;
    return before == null || before <= 0 || now == null
        ? null
        : now / before - 1;
  }

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'productName': productName,
        'unit': unit,
        'factor': factor,
        'ordered': ordered,
        'received': received,
        'closed': closed,
      };

  static OrderLine fromMap(
    String itemId,
    Map<String, dynamic> map,
    Map<String, dynamic> costs,
  ) {
    double? number(Object? value) => (value as num?)?.toDouble();
    return OrderLine(
      itemId: itemId,
      productId: map['productId'] ?? '',
      productName: map['productName'] ?? '',
      unit: map['unit'] ?? '',
      factor: number(map['factor']) ?? 1,
      ordered: number(map['ordered']) ?? 0,
      received: number(map['received']) ?? 0,
      closed: map['closed'] == true,
      expectedPrice: number(costs['expected']),
      price: number(costs['price']),
      paid: number(costs['paid']) ?? 0,
      pricedQuantity: number(costs['pricedQuantity']) ?? 0,
    );
  }
}

/// Pedido a un proveedor. El stock sube recién cuando alguien lo recibe.
class SupplierOrder {
  final String id;
  final int number;
  final String? supplierId;

  /// Vacío si los productos no tenían proveedor.
  final String supplierName;
  final OrderStatus status;
  final List<OrderLine> lines;
  final Timestamp createdAt;
  final String createdBy;
  final String createdByName;

  /// Día de entrega acordado.
  final Timestamp? expectedAt;
  final String? note;
  final Timestamp? closedAt;
  final String? closedByName;

  const SupplierOrder({
    required this.id,
    required this.number,
    this.supplierId,
    required this.supplierName,
    this.status = OrderStatus.sent,
    required this.lines,
    required this.createdAt,
    required this.createdBy,
    required this.createdByName,
    this.expectedAt,
    this.note,
    this.closedAt,
    this.closedByName,
  });

  bool get isOpen => status == OrderStatus.sent;

  bool get hasMissing => lines.any((line) => line.missing > 0);

  /// Ya llegó una parte.
  bool get isPartial => isOpen && lines.any((line) => line.received > 0);

  List<OrderLine> get pendingLines => [
        for (final line in lines)
          if (line.remaining > 0) line,
      ];

  /// Días que faltan para la entrega; negativo si está atrasada.
  int? daysToArrive(DateTime now) {
    final day = expectedAt?.toDate();
    return day == null
        ? null
        : DateTime.utc(day.year, day.month, day.day)
            .difference(DateTime.utc(now.year, now.month, now.day))
            .inDays;
  }

  bool isLate(DateTime now) => isOpen && (daysToArrive(now) ?? 0) < 0;

  /// Mientras está en camino, lo que se espera pagar; después, lo pagado.
  double get total => lines.fold(0, (sum, line) => sum + (_cost(line) ?? 0));

  /// Con algo sin precio, [total] es un piso.
  bool get hasUnpriced => lines.any((line) => _cost(line) == null);

  double? _cost(OrderLine line) =>
      status == OrderStatus.received ? line.receivedCost : line.orderedCost;

  /// La mayor suba de precio del pedido, si hubo alguna.
  double? get biggestRise {
    double? biggest;
    for (final line in lines) {
      final change = line.priceChange;
      // Menos de medio punto es redondeo.
      if (change == null || change < 0.005) continue;
      if (biggest == null || change > biggest) biggest = change;
    }
    return biggest;
  }

  Map<String, dynamic> toMap() => {
        'number': number,
        'supplierId': supplierId,
        'supplierName': supplierName,
        'status': status.name,
        'lines': {for (final line in lines) line.itemId: line.toMap()},
        'createdAt': createdAt,
        'createdBy': createdBy,
        'createdByName': createdByName,
        'expectedAt': expectedAt,
        'note': note,
      };

  /// Los precios esperados, que se guardan aparte.
  Map<String, dynamic> get costs => {
        'createdAt': createdAt,
        'lines': {
          for (final line in lines)
            if (line.expectedPrice case final price?)
              line.itemId: {'expected': price},
        },
      };

  static SupplierOrder fromMap(
    Map<String, dynamic> map,
    String id, {
    Map<String, dynamic>? costs,
  }) {
    Map<String, dynamic> child(Object? parent, String key) =>
        Map<String, dynamic>.from(
            (parent as Map?)?[key] as Map? ?? const <String, dynamic>{});
    final lines = child(map, 'lines');
    final prices = child(costs, 'lines');
    return SupplierOrder(
      id: id,
      number: (map['number'] as num?)?.toInt() ?? 0,
      supplierId: map['supplierId'] as String?,
      supplierName: map['supplierName'] ?? '',
      status: OrderStatus.values.asNameMap()[map['status']] ??
          OrderStatus.cancelled,
      lines: [
        for (final itemId in lines.keys)
          OrderLine.fromMap(
              itemId, child(lines, itemId), child(prices, itemId)),
      ]..sort((a, b) =>
          a.productName.toLowerCase().compareTo(b.productName.toLowerCase())),
      createdAt: map['createdAt'] as Timestamp? ?? Timestamp.now(),
      createdBy: map['createdBy'] ?? '',
      createdByName: map['createdByName'] ?? '',
      expectedAt: map['expectedAt'] as Timestamp?,
      note: map['note'] as String?,
      closedAt: map['closedAt'] as Timestamp?,
      closedByName: map['closedByName'] as String?,
    );
  }
}

/// Lo que se cargó de una línea al recibir el pedido.
class LineReceipt {
  final OrderLine line;
  final double quantity;

  /// Por unidad de compra; null si no se cargó.
  final double? price;
  final DateTime? expiry;

  /// Si lo que falta ya no va a llegar.
  final bool closeRest;

  const LineReceipt({
    required this.line,
    this.quantity = 0,
    this.price,
    this.expiry,
    this.closeRest = false,
  });

  double get left => line.remaining - quantity;

  bool get settles => left <= 0 || closeRest;

  /// Si cambia algo del pedido.
  bool get hasEffect => quantity > 0 || (closeRest && left > 0);
}
