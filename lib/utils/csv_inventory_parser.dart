import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/utils/validators.dart';

class ParsedCsvItem {
  final String name;
  final double quantity;
  final String unit;
  final double minStock;
  final double? cost;
  final String? locationName;
  final String? categoryName;
  final ItemType itemType;
  final String? station;
  final String? subLocation;

  const ParsedCsvItem({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.minStock,
    this.cost,
    this.locationName,
    this.categoryName,
    this.itemType = ItemType.consumable,
    this.station,
    this.subLocation,
  });
}

/// Por qué no se pudo usar un archivo. [key] es el texto que lo explica.
enum CsvFileProblem {
  excel('csv_file_excel'),
  notText('csv_file_not_text'),
  tooBig('csv_file_too_big'),
  noProducts('csv_file_no_products');

  final String key;

  const CsvFileProblem(this.key);
}

class CsvFileException implements Exception {
  final CsvFileProblem problem;

  const CsvFileException(this.problem);
}

enum _Column {
  name,
  stock,
  unit,
  min,
  cost,
  location,
  category,
  type,
  station,
  shelf,
}

class CsvInventoryParser {
  static const String sampleTemplate =
      'Nombre,Stock,Unidad,Minimo,Costo,Ubicacion,Categoria,Tipo,Estacion,Sububicacion\n'
      'Harina 0000,25,kg,10,1200,Depósito seco,Secos,consumable,Pastelería,Rack A Estante 2\n'
      'Olla Acero 20L,4,u,2,45000,Cocina,Batería,utensil,Cocina caliente,Bajo mesada 1\n'
      'Desengrasante Industrial,3,L,2,3800,Depósito seco,Químicos,cleaning,Limpieza / Bacha,Estante químico';

  /// Unos veinte mil productos.
  static const int maxFileBytes = 2 * 1024 * 1024;

  /// Títulos aceptados, sin acentos, espacios ni signos.
  static const Map<_Column, Set<String>> _titles = {
    _Column.name: {
      'nombre', 'producto', 'articulo', 'nombredelproducto', 'descripcion', //
      'name', 'product', 'productname', 'item', 'itemname', 'description',
      'produkt', 'produktname', 'artikel', 'artikelname', 'bezeichnung',
      'nome', 'prodotto', 'nomeprodotto', 'articolo', 'descrizione',
      'nom', 'produit', 'nomduproduit', 'article', 'designation',
    },
    _Column.stock: {
      'stock', 'cantidad', 'existencia', 'existencias', 'stockactual', //
      'quantity', 'qty', 'currentstock',
      'menge', 'bestand', 'lagerbestand', 'anzahl',
      'quantita', 'scorta', 'scorte', 'giacenza',
      'quantite', 'qte', 'stockactuel',
    },
    _Column.unit: {
      'unidad', 'unidades', 'unidaddemedida', 'unit', 'units', 'uom', //
      'einheit', 'mengeneinheit', 'unita', 'unitadimisura', 'unite', 'unites',
    },
    _Column.min: {
      'minimo', 'min', 'stockminimo', 'stockmin', 'minimum', 'minstock', //
      'minimumstock', 'mindestbestand', 'mindestmenge', 'minbestand',
      'scortaminima', 'scortamin', 'quantitaminima', 'stockminimum',
      'stockminimal', 'quantiteminimale',
    },
    _Column.cost: {
      'costo', 'coste', 'costounitario', 'precio', 'preciounitario', //
      'cost', 'unitcost', 'price', 'unitprice', 'purchaseprice',
      'kosten', 'preis', 'einkaufspreis', 'stuckpreis', 'einzelpreis',
      'prezzo', 'prezzounitario', 'cout', 'coutunitaire', 'prix',
      'prixunitaire', 'prixdachat',
    },
    _Column.location: {
      'ubicacion', 'deposito', 'location', 'storage', 'lagerort', 'standort', //
      'posizione', 'ubicazione', 'emplacement',
    },
    _Column.category: {
      'categoria', 'rubro', 'category', 'kategorie', 'warengruppe', //
      'categorie',
    },
    _Column.type: {
      'tipo', 'tipodearticulo', 'type', 'itemtype', 'typ', 'artikeltyp', //
      'art', 'tipoarticolo', 'typedarticle',
    },
    _Column.station: {
      'estacion', 'sector', 'station', 'posten', 'bereich', 'stazione', //
      'settore', 'reparto', 'poste', 'secteur',
    },
    _Column.shelf: {
      'sububicacion', 'estante', 'sublocation', 'shelf', 'unterlagerort', //
      'regal', 'fach', 'sottoposizione', 'scaffale', 'ripiano',
      'sousemplacement', 'etagere',
    },
  };

  /// Con qué empieza cada tipo de artículo, en los cinco idiomas.
  static const Map<ItemType, List<String>> _types = {
    ItemType.utensil: ['utensil', 'ustensile', 'vajilla', 'geschirr'],
    ItemType.equipment: ['equip', 'gerat', 'attrezzatur'],
    ItemType.cleaning: ['clean', 'limpieza', 'reinigung', 'pulizia', 'nettoya'],
  };

  /// Texto de un archivo, venga de Excel, Sheets o el Bloc de notas.
  static String decode(Uint8List bytes) {
    if (bytes.length > maxFileBytes) {
      throw const CsvFileException(CsvFileProblem.tooBig);
    }
    bool startsWith(List<int> mark) =>
        bytes.length >= mark.length &&
        mark.indexed.every((entry) => bytes[entry.$1] == entry.$2);
    // Un .xlsx es un ZIP; el .xls viejo tiene su propia marca.
    if (startsWith(const [0x50, 0x4B, 0x03, 0x04]) ||
        startsWith(const [0xD0, 0xCF, 0x11, 0xE0])) {
      throw const CsvFileException(CsvFileProblem.excel);
    }
    if (startsWith(const [0xFF, 0xFE])) return _utf16(bytes, Endian.little);
    if (startsWith(const [0xFE, 0xFF])) return _utf16(bytes, Endian.big);
    if (bytes.contains(0)) {
      throw const CsvFileException(CsvFileProblem.notText);
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return _windows1252(bytes);
    }
  }

  static String _utf16(Uint8List bytes, Endian endian) {
    final data = ByteData.sublistView(bytes);
    return String.fromCharCodes([
      for (var i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, endian),
    ]);
  }

  /// El "CSV" común de Excel en Windows. Solo difiere de Latin-1 en estos.
  static String _windows1252(Uint8List bytes) {
    const special = {
      0x80: 0x20AC, 0x85: 0x2026, 0x8A: 0x0160, 0x8C: 0x0152, //
      0x91: 0x2018, 0x92: 0x2019, 0x93: 0x201C, 0x94: 0x201D,
      0x96: 0x2013, 0x97: 0x2014, 0x9A: 0x0161, 0x9C: 0x0153,
    };
    return String.fromCharCodes([for (final b in bytes) special[b] ?? b]);
  }

  /// Los productos de un archivo; [CsvFileException] si no se puede usar.
  static List<ParsedCsvItem> parseFile(Uint8List bytes) {
    final items = parse(decode(bytes));
    if (items.isEmpty) {
      throw const CsvFileException(CsvFileProblem.noProducts);
    }
    return items;
  }

  static List<ParsedCsvItem> parse(String rawCsv) {
    var text = rawCsv
        .replaceFirst('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    // Excel deja a veces "sep=;" en el primer renglón.
    final hint = RegExp(r'^\s*"?sep=(.)"?[^\n]*\n', caseSensitive: false)
        .firstMatch(text);
    if (hint != null) text = text.substring(hint.end);
    if (text.trim().isEmpty) return const [];
    // Solo renglones: los tabuladores del principio son columnas vacías.
    text = text.replaceFirst(RegExp(r'^(?:[ \t]*\n)+'), '').trimRight();

    final rows = CsvToListConverter(
      eol: '\n',
      fieldDelimiter: hint?.group(1) ?? _delimiterOf(text),
      shouldParseNumbers: false,
    ).convert<String>(text);
    if (rows.isEmpty) return const [];

    final header = _headerOf(rows.first);
    final columns =
        header ?? {for (final column in _Column.values) column: column.index};
    return [
      for (final row in header == null ? rows : rows.skip(1))
        if (_itemOf(row, columns) case final item?) item,
    ];
  }

  /// El separador más usado en el primer renglón, sin contar lo que va entre
  /// comillas.
  static String _delimiterOf(String text) {
    final counts = {'\t': 0, ';': 0, ',': 0};
    var quoted = false;
    for (final char in text.split('')) {
      if (char == '"') quoted = !quoted;
      if (quoted) continue;
      if (char == '\n') break;
      if (counts[char] case final count?) counts[char] = count + 1;
    }
    if (counts['\t']! > 0) return '\t';
    // Empatados: "Arroz;2,5" usa la coma para los decimales.
    return counts[';']! > 0 && counts[';']! >= counts[',']! ? ';' : ',';
  }

  /// En qué posición está cada dato, o null si [row] ya es un producto.
  static Map<_Column, int>? _headerOf(List<String> row) {
    final found = <_Column, int>{};
    for (final (index, cell) in row.indexed) {
      final title =
          InventoryQuery.fold(cell).replaceAll(RegExp('[^a-z0-9]'), '');
      for (final MapEntry(key: column, value: titles) in _titles.entries) {
        if (titles.contains(title)) found.putIfAbsent(column, () => index);
      }
    }
    if (found.length > 1) return found;
    final onlyName = found.containsKey(_Column.name) ||
        InventoryQuery.fold(row.first).contains('nombre');
    if (!onlyName) return null;
    // Con los demás títulos desconocidos vale el orden de la plantilla.
    return row.length == 1 ||
            found[_Column.name] == null ||
            found[_Column.name] == 0
        ? {for (final column in _Column.values) column: column.index}
        : found;
  }

  static ParsedCsvItem? _itemOf(List<String> row, Map<_Column, int> columns) {
    String? cell(_Column column) {
      final index = columns[column];
      if (index == null || index >= row.length) return null;
      final value = row[index].trim();
      return value.isEmpty ? null : value;
    }

    final name = cell(_Column.name);
    if (name == null) return null;
    return ParsedCsvItem(
      name: name,
      quantity: _number(cell(_Column.stock)) ?? 0,
      unit: cell(_Column.unit) ?? 'Unidades',
      minStock: _number(cell(_Column.min)) ?? 0,
      cost: _number(cell(_Column.cost)),
      locationName: cell(_Column.location),
      categoryName: cell(_Column.category),
      itemType: _typeOf(cell(_Column.type)),
      station: cell(_Column.station),
      subLocation: cell(_Column.shelf),
    );
  }

  static ItemType _typeOf(String? raw) {
    if (raw == null) return ItemType.consumable;
    final text = InventoryQuery.fold(raw);
    for (final MapEntry(key: type, value: starts) in _types.entries) {
      if (starts.any(text.startsWith)) return type;
    }
    return InventoryItem.parseItemType(raw);
  }

  /// Acepta "1.200,50", "1,200.50", "1'200.50" y "CHF 12.50".
  static double? _number(String? raw) {
    if (raw == null) return null;
    var text = raw
        // "Fr. 12.50": el punto de la moneda no es parte del número.
        .replaceAll(RegExp(r'[A-Za-z]+\.?'), '')
        .replaceAll(RegExp(r'[^0-9.,\-]'), '');
    final comma = text.lastIndexOf(',');
    final dot = text.lastIndexOf('.');
    if (comma >= 0 && dot >= 0) {
      text = text.replaceAll(comma > dot ? '.' : ',', '');
    }
    // Repetido solo puede separar miles: "1.200.000".
    for (final mark in const ['.', ',']) {
      if (mark.allMatches(text).length > 1) text = text.replaceAll(mark, '');
    }
    return FormValidators.parseLocalizedDouble(text);
  }

  /// La plantilla como archivo que Excel abre en columnas y con acentos: fuera
  /// del inglés espera punto y coma.
  static Uint8List templateFile(String lang) => Uint8List.fromList(utf8.encode(
        '\uFEFF${lang == 'en' ? sampleTemplate : sampleTemplate.replaceAll(',', ';')}',
      ));
}
