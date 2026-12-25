import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';

/// Catálogos predeterminados orientados a cocinas de restaurantes y hoteles,
/// con etiquetas traducibles a ES / EN / DE / IT / FR conservando las claves
/// internas estables en Firestore.
class HospitalityPresets {
  HospitalityPresets._();

  static const List<String> stations = [
    'Cocina caliente',
    'Cuarto frío',
    'Parrilla / Fuegos',
    'Pastelería',
    'Barra / Café',
    'Salón / Office',
    'Limpieza / Bacha',
    'Depósito / Economato',
    'Banquetes / Eventos',
  ];

  static const Map<String, String> _stationKeys = {
    'Cocina caliente': 'station_hot_kitchen',
    'Cuarto frío': 'station_cold_room',
    'Parrilla / Fuegos': 'station_grill',
    'Pastelería': 'station_pastry',
    'Barra / Café': 'station_bar',
    'Salón / Office': 'station_dining',
    'Limpieza / Bacha': 'station_dishwashing',
    'Depósito / Economato': 'station_storage',
    'Banquetes / Eventos': 'station_events',
  };

  static String stationLabel(String station, [String? lang]) {
    final key = _stationKeys[station];
    if (key == null) return station;
    return AppStrings.translate(lang ?? AppStrings.currentLocaleCode, key);
  }

  static const List<String> wasteReasons = [
    'Vencido',
    'Quemado / Error de cocción',
    'Caído / Derrame',
    'Rotura de vajilla o equipo',
    'Devolución de cliente',
    'Consumo interno / Degustación',
  ];

  static const Map<String, String> _wasteReasonKeys = {
    'Vencido': 'waste_expired',
    'Quemado / Error de cocción': 'waste_burnt',
    'Caído / Derrame': 'waste_spill',
    'Rotura de vajilla o equipo': 'waste_breakage',
    'Devolución de cliente': 'waste_return',
    'Consumo interno / Degustación': 'waste_tasting',
  };

  static String wasteReasonLabel(String reason, [String? lang]) {
    final key = _wasteReasonKeys[reason];
    if (key == null) return reason;
    return AppStrings.translate(lang ?? AppStrings.currentLocaleCode, key);
  }

  static const List<Map<String, String>> defaultCleaningTasks = [
    {
      'title': 'Lavado y sanitizado de bacha y mesadas',
      'zone': 'Limpieza / Bacha',
      'frequency': 'shift',
      'chemicalNotes':
          'Detergente neutro + sanitizante diluido (usar guantes).',
    },
    {
      'title': 'Limpieza de filtros de campana y planchas',
      'zone': 'Cocina caliente',
      'frequency': 'daily',
      'chemicalNotes': 'Desengrasante alcalino en frío. No mezclar con cloro.',
    },
    {
      'title': 'Orden y limpieza de cámaras y heladeras',
      'zone': 'Cuarto frío',
      'frequency': 'daily',
      'chemicalNotes': 'Revisar rótulos FEFO y descartar vencidos.',
    },
    {
      'title': 'Sanitización de barra, licuadoras y cafetera',
      'zone': 'Barra / Café',
      'frequency': 'shift',
      'chemicalNotes': 'Purgado de lanzas y desinfección de tablas de garnish.',
    },
    {
      'title': 'Control de trampa de grasa y pisos de cocina',
      'zone': 'Limpieza / Bacha',
      'frequency': 'weekly',
      'chemicalNotes': 'Desengrasante industrial + enjuague abundante.',
    },
  ];

  static List<Map<String, String>> localizedCleaningTasks([String? lang]) {
    final l = lang ?? AppStrings.currentLocaleCode;
    return [
      {
        'title': AppStrings.translate(l, 'clean_task_1_title'),
        'zone': 'Limpieza / Bacha',
        'frequency': 'shift',
        'chemicalNotes': AppStrings.translate(l, 'clean_task_1_notes'),
      },
      {
        'title': AppStrings.translate(l, 'clean_task_2_title'),
        'zone': 'Cocina caliente',
        'frequency': 'daily',
        'chemicalNotes': AppStrings.translate(l, 'clean_task_2_notes'),
      },
      {
        'title': AppStrings.translate(l, 'clean_task_3_title'),
        'zone': 'Cuarto frío',
        'frequency': 'daily',
        'chemicalNotes': AppStrings.translate(l, 'clean_task_3_notes'),
      },
      {
        'title': AppStrings.translate(l, 'clean_task_4_title'),
        'zone': 'Barra / Café',
        'frequency': 'shift',
        'chemicalNotes': AppStrings.translate(l, 'clean_task_4_notes'),
      },
      {
        'title': AppStrings.translate(l, 'clean_task_5_title'),
        'zone': 'Limpieza / Bacha',
        'frequency': 'weekly',
        'chemicalNotes': AppStrings.translate(l, 'clean_task_5_notes'),
      },
    ];
  }

  static String itemTypeLabel(ItemType type, [String? lang]) {
    final l = lang ?? AppStrings.currentLocaleCode;
    switch (type) {
      case ItemType.consumable:
        return AppStrings.translate(l, 'type_consumable');
      case ItemType.utensil:
        return AppStrings.translate(l, 'type_utensil');
      case ItemType.equipment:
        return AppStrings.translate(l, 'type_equipment');
      case ItemType.cleaning:
        return AppStrings.translate(l, 'type_cleaning');
    }
  }

  static String equipmentStatusLabel(EquipmentStatus status, [String? lang]) {
    final l = lang ?? AppStrings.currentLocaleCode;
    switch (status) {
      case EquipmentStatus.available:
        return AppStrings.translate(l, 'equip_available');
      case EquipmentStatus.inUse:
        return AppStrings.translate(l, 'equip_in_use');
      case EquipmentStatus.maintenance:
        return AppStrings.translate(l, 'equip_maintenance');
      case EquipmentStatus.retired:
        return AppStrings.translate(l, 'equip_retired');
    }
  }

  /// La falla reportada, si está en el taller, y la ficha técnica.
  static String? equipmentNotes(InventoryItem item, [String? lang]) {
    final issue = item.issueNotes?.trim() ?? '';
    final notes = [
      if (issue.isNotEmpty)
        AppStrings.translate(lang ?? AppStrings.currentLocaleCode,
            'reported_issue_line', {'issue': issue}),
      item.technicalNotes?.trim() ?? '',
    ].where((line) => line.isNotEmpty).join('\n');
    return notes.isEmpty ? null : notes;
  }

  static const cleaningFrequencies = ['shift', 'daily', 'weekly', 'monthly'];

  static String cleaningFrequencyLabel(String frequency, [String? lang]) {
    final l = lang ?? AppStrings.currentLocaleCode;
    switch (frequency) {
      case 'shift':
        return AppStrings.translate(l, 'freq_shift');
      case 'daily':
        return AppStrings.translate(l, 'freq_daily');
      case 'weekly':
        return AppStrings.translate(l, 'freq_weekly');
      case 'monthly':
        return AppStrings.translate(l, 'freq_monthly');
      default:
        return frequency;
    }
  }
}
