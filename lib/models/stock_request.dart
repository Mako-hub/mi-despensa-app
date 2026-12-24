import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

enum RequestStatus { open, accepted, declined, cancelled }

/// Un local le pide un producto a otro de su empresa. Como en el envío, "from"
/// es el que tiene el stock y "to" el que lo necesita.
class StockRequest {
  final String id;
  final String fromVenueId;
  final String fromVenueName;
  final String toVenueId;
  final String toVenueName;
  final String productId;
  final String productName;
  final String unit;
  final double quantity;
  final String? note;
  final RequestStatus status;
  final String requestedBy;
  final String requestedByName;
  final Timestamp requestedAt;

  /// Envío con el que se aceptó.
  final String? transferId;
  final String? closedBy;
  final String? closedByName;
  final Timestamp? closedAt;

  const StockRequest({
    required this.id,
    required this.fromVenueId,
    required this.fromVenueName,
    required this.toVenueId,
    required this.toVenueName,
    required this.productId,
    required this.productName,
    required this.unit,
    required this.quantity,
    this.note,
    this.status = RequestStatus.open,
    required this.requestedBy,
    required this.requestedByName,
    required this.requestedAt,
    this.transferId,
    this.closedBy,
    this.closedByName,
    this.closedAt,
  });

  bool get isOpen => status == RequestStatus.open;

  /// Si a [venueId] le toca responderlo.
  bool isForVenue(String venueId) => fromVenueId == venueId;

  /// El otro local, visto desde [venueId].
  String otherVenueName(String venueId) =>
      isForVenue(venueId) ? toVenueName : fromVenueName;

  StockRequest close(
    RequestStatus status, {
    required String by,
    required String byName,
    String? transferId,
  }) =>
      fromMap({
        ...toMap(),
        'status': status.name,
        'closedBy': by,
        'closedByName': byName,
        'closedAt': Timestamp.now(),
        if (transferId != null) 'transferId': transferId,
      }, id);

  /// Lo que cambia al responderlo o cancelarlo.
  Map<String, dynamic> get closing => {
        'status': status.name,
        'closedBy': closedBy,
        'closedByName': closedByName,
        'closedAt': closedAt,
        if (transferId != null) 'transferId': transferId,
      };

  Map<String, dynamic> toMap() => {
        'fromVenueId': fromVenueId,
        'fromVenueName': fromVenueName,
        'toVenueId': toVenueId,
        'toVenueName': toVenueName,
        'venueIds': [fromVenueId, toVenueId],
        'productId': productId,
        'productName': productName,
        'unit': unit,
        'quantity': quantity,
        'note': note,
        'requestedBy': requestedBy,
        'requestedByName': requestedByName,
        'requestedAt': requestedAt,
        if (isOpen) 'status': status.name else ...closing,
      };

  static StockRequest fromMap(Map<String, dynamic> map, String id) =>
      StockRequest(
        id: id,
        fromVenueId: map['fromVenueId'] ?? '',
        fromVenueName: map['fromVenueName'] ?? '',
        toVenueId: map['toVenueId'] ?? '',
        toVenueName: map['toVenueName'] ?? '',
        productId: map['productId'] ?? '',
        productName: map['productName'] ?? '',
        unit: map['unit'] ?? '',
        quantity: (map['quantity'] as num?)?.toDouble() ?? 0,
        note: map['note'] as String?,
        status: RequestStatus.values.asNameMap()[map['status']] ??
            RequestStatus.cancelled,
        requestedBy: map['requestedBy'] ?? '',
        requestedByName: map['requestedByName'] ?? '',
        requestedAt: map['requestedAt'] as Timestamp? ?? Timestamp.now(),
        transferId: map['transferId'] as String?,
        closedBy: map['closedBy'] as String?,
        closedByName: map['closedByName'] as String?,
        closedAt: map['closedAt'] as Timestamp?,
      );
}
