import 'package:mi_despensa_app/models/data_models.dart';

/// Catálogos predeterminados orientados a cocinas de restaurantes y hoteles.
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

  static const List<String> wasteReasons = [
    'Vencido',
    'Quemado / Error de cocción',
    'Caído / Derrame',
    'Rotura de vajilla o equipo',
    'Devolución de cliente',
    'Consumo interno / Degustación',
  ];

  static const List<Map<String, String>> defaultCleaningTasks = [
    {
      'title': 'Lavado y sanitizado de bacha y mesadas',
      'zone': 'Limpieza / Bacha',
      'frequency': 'shift',
      'chemicalNotes': 'Detergente neutro + sanitizante diluido (usar guantes).',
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

  static String itemTypeLabel(ItemType type) {
    switch (type) {
      case ItemType.consumable:
        return 'Insumo';
      case ItemType.utensil:
        return 'Utensilio / Vajilla';
      case ItemType.equipment:
        return 'Equipamiento';
      case ItemType.cleaning:
        return 'Limpieza / Químico';
    }
  }

  static String equipmentStatusLabel(EquipmentStatus status) {
    switch (status) {
      case EquipmentStatus.available:
        return 'Operativo';
      case EquipmentStatus.inUse:
        return 'En uso / Prestado';
      case EquipmentStatus.maintenance:
        return 'En mantenimiento';
      case EquipmentStatus.retired:
        return 'Baja / Roto';
    }
  }

  static String cleaningFrequencyLabel(String frequency) {
    switch (frequency) {
      case 'shift':
        return 'Por turno';
      case 'daily':
        return 'Diario';
      case 'weekly':
        return 'Semanal';
      default:
        return frequency;
    }
  }
}
