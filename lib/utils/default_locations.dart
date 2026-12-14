/// Ubicaciones de almacenamiento que se crean automáticamente al declarar
/// un establecimiento nuevo.
///
/// También se usan en el botón "Añadir sugeridas" para completar las
/// ubicaciones de establecimientos que ya existían.
const List<String> kDefaultLocationNames = [
  'Heladera',
  'Freezer',
  'Depósito seco',
  'Barra',
  'Cocina',
];

class DefaultLocationSpec {
  final String name;
  final bool isColdStorage;
  final double? minTempCelsius;
  final double? maxTempCelsius;

  const DefaultLocationSpec({
    required this.name,
    this.isColdStorage = false,
    this.minTempCelsius,
    this.maxTempCelsius,
  });
}

const List<DefaultLocationSpec> kDefaultLocationSpecs = [
  DefaultLocationSpec(
    name: 'Heladera',
    isColdStorage: true,
    minTempCelsius: 0,
    maxTempCelsius: 4,
  ),
  DefaultLocationSpec(
    name: 'Freezer',
    isColdStorage: true,
    minTempCelsius: -22,
    maxTempCelsius: -18,
  ),
  DefaultLocationSpec(name: 'Depósito seco'),
  DefaultLocationSpec(name: 'Barra'),
  DefaultLocationSpec(name: 'Cocina'),
];
