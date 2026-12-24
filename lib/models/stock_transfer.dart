import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/item_costs.dart';

enum TransferStatus { sent, received, cancelled }

/// Local de la empresa, con lo justo para mandarle stock.
class CompanyVenue {
  final String id;
  final String name;
  final String? currency;

  /// Copia del nombre de la empresa: su ficha, con los correos de los ADMIN,
  /// el personal no la puede leer.
  final String? companyName;

  const CompanyVenue({
    required this.id,
    required this.name,
    this.currency,
    this.companyName,
  });

  Map<String, dynamic> toMap() =>
      {'name': name, 'currency': currency, 'companyName': companyName};

  static CompanyVenue fromMap(Map<String, dynamic> map, String id) =>
      CompanyVenue(
        id: id,
        name: map['name'] ?? '',
        currency: map['currency'] as String?,
        companyName: map['companyName'] as String?,
      );
}

/// Un producto que va de un local a otro de la misma empresa. Sale del stock
/// del origen al enviarlo y entra al del destino cuando alguien lo cuenta.
class StockTransfer {
  /// Datos de la ficha que viajan, por si en el destino hay que crearla.
  static const _itemFields = {
    'productImageUrl',
    'productBarcode',
    'productUnit',
    'conversionFactorToProductUnit',
    'expiryDate',
    'itemType',
    'equipmentStatus',
    'technicalNotes',
    'issueNotes',
  };

  final String id;
  final String fromVenueId;
  final String fromVenueName;
  final String toVenueId;
  final String toVenueName;

  /// Artículo del origen de donde salió.
  final String itemId;
  final String productId;
  final String productName;
  final String unit;
  final double quantity;
  final Map<String, dynamic> item;
  final String? categoryName;
  final String? note;
  final TransferStatus status;
  final String sentBy;
  final String sentByName;
  final Timestamp sentAt;

  /// Lo que se contó al llegar, también lo que después se devuelve.
  final double? receivedQuantity;

  /// Lo que llegó y no hacía falta: vuelve al origen en el envío [returnId].
  final double returnedQuantity;
  final String? returnId;

  /// Si es una devolución, el envío del que vuelve.
  final String? returnOf;
  final String? closedBy;
  final String? closedByName;
  final Timestamp? closedAt;

  const StockTransfer({
    required this.id,
    required this.fromVenueId,
    required this.fromVenueName,
    required this.toVenueId,
    required this.toVenueName,
    required this.itemId,
    required this.productId,
    required this.productName,
    required this.unit,
    required this.quantity,
    this.item = const {},
    this.categoryName,
    this.note,
    this.status = TransferStatus.sent,
    required this.sentBy,
    required this.sentByName,
    required this.sentAt,
    this.receivedQuantity,
    this.returnedQuantity = 0,
    this.returnId,
    this.returnOf,
    this.closedBy,
    this.closedByName,
    this.closedAt,
  });

  static Map<String, dynamic> itemDataOf(InventoryItem item) => {
        for (final MapEntry(:key, :value) in item.toMap().entries)
          if (_itemFields.contains(key)) key: value,
      };

  bool get isPending => status == TransferStatus.sent;

  /// Lo que se envió y no llegó.
  double get missing => switch (receivedQuantity) {
        final received? => quantity - received,
        null => 0,
      };

  /// Lo que se quedó el destino.
  double get kept => (receivedQuantity ?? 0) - returnedQuantity;

  bool get isReturn => returnOf != null;

  bool isIncomingFor(String venueId) => toVenueId == venueId;

  /// El otro local, visto desde [venueId].
  String otherVenueName(String venueId) =>
      isIncomingFor(venueId) ? fromVenueName : toVenueName;

  /// Artículo nuevo con lo que viajó, para un local que no lo tenía o que ya
  /// lo borró.
  InventoryItem toItem({
    required String id,
    required double quantity,
    String? locationId,
    String? categoryId,
  }) {
    final data = InventoryItem.fromMap({
      ...item,
      'productId': productId,
      'productName': productName,
      'inventoryUnit': unit,
      'quantity': quantity,
      'locationId': locationId,
      'categoryId': categoryId,
      'lastUpdated': Timestamp.now(),
    }, id);
    // Lo que estaba en uso llega libre; lo roto sigue roto.
    return withoutCosts(data.equipmentStatus == EquipmentStatus.inUse
        ? data.copyWith(equipmentStatus: EquipmentStatus.available)
        : data);
  }

  StockTransfer close(
    TransferStatus status, {
    required String by,
    required String byName,
    double? receivedQuantity,
    double returnedQuantity = 0,
    String? returnId,
  }) =>
      fromMap({
        ...toMap(),
        'status': status.name,
        'closedBy': by,
        'closedByName': byName,
        'closedAt': Timestamp.now(),
        if (receivedQuantity != null) 'receivedQuantity': receivedQuantity,
        if (returnId != null) ...{
          'returnedQuantity': returnedQuantity,
          'returnId': returnId,
        },
      }, id);

  /// El envío de vuelta con lo que no hacía falta. [itemId] es el artículo del
  /// destino al que se sumaría si al final se lo quedan.
  StockTransfer returning({
    required String id,
    required double quantity,
    required String itemId,
    required String by,
    required String byName,
  }) =>
      StockTransfer(
        id: id,
        fromVenueId: toVenueId,
        fromVenueName: toVenueName,
        toVenueId: fromVenueId,
        toVenueName: fromVenueName,
        itemId: itemId,
        productId: productId,
        productName: productName,
        unit: unit,
        quantity: quantity,
        item: item,
        categoryName: categoryName,
        returnOf: this.id,
        sentBy: by,
        sentByName: byName,
        sentAt: Timestamp.now(),
      );

  /// Lo que cambia al recibirlo o cancelarlo.
  Map<String, dynamic> get closing => {
        'status': status.name,
        'closedBy': closedBy,
        'closedByName': closedByName,
        'closedAt': closedAt,
        if (receivedQuantity != null) 'receivedQuantity': receivedQuantity,
        if (returnId != null) ...{
          'returnedQuantity': returnedQuantity,
          'returnId': returnId,
        },
      };

  Map<String, dynamic> toMap() => {
        'fromVenueId': fromVenueId,
        'fromVenueName': fromVenueName,
        'toVenueId': toVenueId,
        'toVenueName': toVenueName,
        'venueIds': [fromVenueId, toVenueId],
        'itemId': itemId,
        'productId': productId,
        'productName': productName,
        'unit': unit,
        'quantity': quantity,
        'item': item,
        'categoryName': categoryName,
        'note': note,
        'sentBy': sentBy,
        'sentByName': sentByName,
        'sentAt': sentAt,
        if (returnOf != null) 'returnOf': returnOf,
        if (isPending) 'status': status.name else ...closing,
      };

  static StockTransfer fromMap(Map<String, dynamic> map, String id) =>
      StockTransfer(
        id: id,
        fromVenueId: map['fromVenueId'] ?? '',
        fromVenueName: map['fromVenueName'] ?? '',
        toVenueId: map['toVenueId'] ?? '',
        toVenueName: map['toVenueName'] ?? '',
        itemId: map['itemId'] ?? '',
        productId: map['productId'] ?? '',
        productName: map['productName'] ?? '',
        unit: map['unit'] ?? '',
        quantity: (map['quantity'] as num?)?.toDouble() ?? 0,
        item: Map<String, dynamic>.from(map['item'] as Map? ?? const {}),
        categoryName: map['categoryName'] as String?,
        note: map['note'] as String?,
        status: TransferStatus.values.asNameMap()[map['status']] ??
            TransferStatus.sent,
        sentBy: map['sentBy'] ?? '',
        sentByName: map['sentByName'] ?? '',
        sentAt: map['sentAt'] as Timestamp? ?? Timestamp.now(),
        receivedQuantity: (map['receivedQuantity'] as num?)?.toDouble(),
        returnedQuantity: (map['returnedQuantity'] as num?)?.toDouble() ?? 0,
        returnId: map['returnId'] as String?,
        returnOf: map['returnOf'] as String?,
        closedBy: map['closedBy'] as String?,
        closedByName: map['closedByName'] as String?,
        closedAt: map['closedAt'] as Timestamp?,
      );
}
