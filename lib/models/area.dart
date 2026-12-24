/// Sector del local que usa stock: cocina, bar, desayuno.
class Area {
  final String id;
  final String name;

  const Area({required this.id, required this.name});

  Map<String, dynamic> toMap() => {'name': name};

  static Area fromMap(Map<String, dynamic> map, String id) =>
      Area(id: id, name: map['name'] ?? '');
}

/// Claves de los nombres que se ofrecen al empezar.
const suggestedAreaKeys = [
  'area_kitchen',
  'area_bar',
  'area_breakfast',
  'area_rooms',
  'area_events',
  'area_laundry',
  'area_maintenance',
];
