import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';

/// Un cambio registrado en el historial del inventario.
class Movement {
  final DateTime? date;
  final String type;
  final String product;
  final String user;
  final Map<String, dynamic> details;

  const Movement({
    required this.date,
    required this.type,
    required this.product,
    required this.user,
    this.details = const {},
  });

  /// Lista del más nuevo al más viejo, a partir del reporte agrupado.
  static List<Movement> fromReport(Map<String, dynamic> report, String lang) {
    final grouped = report['movementData'] as Map? ?? const {};
    final movements = [
      for (final MapEntry(key: product, value: events) in grouped.entries)
        for (final event in events as List)
          Movement(
            date: (event['timestamp'] as dynamic)?.toDate() as DateTime?,
            type: '${event['eventType'] ?? ''}',
            product: '$product',
            user:
                '${event['user'] ?? AppStrings.translate(lang, 'pdf_system_user')}',
            details: Map<String, dynamic>.from(event['details'] as Map? ?? {}),
          ),
    ];
    return movements..sort((a, b) => _millis(b).compareTo(_millis(a)));
  }

  /// Reporte agrupado por producto, como lo esperan el PDF y el CSV.
  static Map<String, dynamic> toReport(List<Movement> movements) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final movement in movements) {
      grouped.putIfAbsent(movement.product, () => []).add({
        'timestamp': switch (movement.date) {
          final date? => Timestamp.fromDate(date),
          null => null,
        },
        'eventType': movement.type,
        'details': movement.details,
        'user': movement.user,
      });
    }
    return {'movementData': grouped, 'totalEvents': movements.length};
  }

  static int _millis(Movement movement) =>
      movement.date?.millisecondsSinceEpoch ?? 0;

  /// Cuánto cambió el stock; null si el movimiento no es de stock.
  num? get stockChange => switch (type) {
        'STOCK_CHANGE' ||
        'STOCK_TAKE' ||
        'AREA_WITHDRAWAL' ||
        'TRANSFER_SENT' ||
        'TRANSFER_RECEIVED' ||
        'TRANSFER_CANCELLED' ||
        // Solo si al editar la ficha se cambió la cantidad.
        'ITEM_EDITED' =>
          details['diff'] as num?,
        'WASTE_OR_BREAKAGE' => switch (details['quantity']) {
            final num lost => -lost,
            _ => null,
          },
        'ITEM_CREATED' => details['initialQuantity'] as num?,
        _ => null,
      };

  static String typeLabel(String type, String lang) {
    final key = switch (type) {
      'ITEM_CREATED' || 'INVENTORY_ITEM_CREATED' => 'movement_created',
      'ITEM_EDITED' || 'INVENTORY_UPDATED' => 'movement_edited',
      'ITEM_DELETED' => 'movement_deleted',
      'STOCK_CHANGE' => 'movement_stock',
      'STOCK_TAKE' => 'movement_count',
      'WASTE_OR_BREAKAGE' => 'movement_waste',
      'AREA_WITHDRAWAL' => 'movement_withdrawal',
      'EQUIPMENT_TRANSFER' => 'movement_transfer',
      'MAINTENANCE_REPORTED' => 'movement_maintenance',
      'CLEANING_DONE' => 'tab_cleaning',
      'TRANSFER_SENT' => 'movement_sent',
      'TRANSFER_RECEIVED' => 'movement_received',
      'TRANSFER_CANCELLED' => 'movement_send_cancelled',
      _ => null,
    };
    return key == null ? type : AppStrings.translate(lang, key);
  }

  String describe(String lang) {
    String t(String key, [Map<String, Object?>? params]) =>
        AppStrings.translate(lang, key, params);
    String number(Object? value) =>
        value is num ? formatQuantity(value) : '${value ?? '-'}';
    String signed(Object? value) =>
        value is num && value > 0 ? '+${number(value)}' : number(value ?? 0);

    switch (type) {
      case 'ITEM_CREATED':
        return t('event_item_created',
            {'qty': number(details['initialQuantity'] ?? 0)});
      case 'ITEM_EDITED':
        return t('event_item_edited');
      case 'ITEM_DELETED':
        return t('event_item_deleted');
      case 'STOCK_CHANGE':
      case 'STOCK_TAKE':
        return t(
          type == 'STOCK_TAKE' ? 'event_stock_take' : 'event_stock_change',
          {
            'diff': signed(details['diff']),
            'finalQty': number(details['final']),
          },
        );
      case 'WASTE_OR_BREAKAGE':
        final reason = '${details['reason'] ?? ''}';
        return t('event_waste', {
          'qty': number(details['quantity'] ?? 0),
          'reason': reason.isEmpty
              ? t('no_reason')
              : HospitalityPresets.wasteReasonLabel(reason, lang),
        });
      case 'AREA_WITHDRAWAL':
        return t('event_withdrawal', {'area': details['area'] ?? '-'});
      case 'EQUIPMENT_TRANSFER':
        return t('event_transfer', {
          'target': details['toLocation'] ??
              details['toStation'] ??
              t('other_sector'),
        });
      case 'MAINTENANCE_REPORTED':
        return t('event_maintenance', {
          'status': details['status'] ?? t('maintenance_default'),
          'notes': details['notes'] ?? '',
        });
      case 'CLEANING_DONE':
        return t('event_cleaning', {
          'user': details['completedBy'] ?? '-',
          'zone':
              HospitalityPresets.stationLabel('${details['zone'] ?? ''}', lang),
        });
      case 'TRANSFER_SENT':
        return t('event_sent', {'venue': details['venue']});
      case 'TRANSFER_RECEIVED':
        final sent = details['sent'] as num? ?? 0;
        final returned = details['returned'] as num? ?? 0;
        final missing = sent - returned - (details['diff'] as num? ?? 0);
        final text =
            t(missing > 0 ? 'event_received_short' : 'event_received', {
          'venue': details['venue'],
          if (missing > 0) ...{
            'sent': number(sent),
            'missing': number(missing),
          },
        });
        return returned > 0
            ? '$text · ${t('transfer_returned', {'qty': number(returned)})}'
            : text;
      case 'TRANSFER_CANCELLED':
        return t('event_send_cancelled', {'venue': details['venue']});
      case 'INVENTORY_UPDATED':
        return t('event_inventory_updated');
      default:
        return t('event_other', {'type': type});
    }
  }
}
