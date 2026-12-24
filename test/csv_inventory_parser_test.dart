import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/csv_inventory_parser.dart';

void main() {
  const parse = CsvInventoryParser.parse;
  List<ParsedCsvItem> file(List<int> bytes) =>
      CsvInventoryParser.parseFile(Uint8List.fromList(bytes));
  Matcher fails(CsvFileProblem problem) => throwsA(
      isA<CsvFileException>().having((e) => e.problem, 'problem', problem));

  test('acepta coma, punto y coma y tabulación', () {
    for (final text in [
      'Arroz,"2,5",kg,1',
      'Arroz;2,5;kg;1',
      'Arroz\t2,5\tkg\t1',
      'sep=;\r\nNombre;Stock;Unidad;Minimo\r\nArroz;2,5;kg;1\r\n',
    ]) {
      final item = parse(text).single;
      expect((
        item.name,
        item.quantity,
        item.unit,
        item.minStock
      ), (
        'Arroz',
        2.5,
        'kg',
        1
      ), reason: text);
    }
  });

  test('reconoce los títulos en los cinco idiomas y en otro orden', () {
    for (final header in [
      'Categoría;Producto;Cantidad;Stock mín.;Precio',
      'Category;Name;Quantity;Min stock;Price',
      'Kategorie;Bezeichnung;Menge;Mindestbestand;Preis',
      'Categoria;Nome;Quantità;Scorta min.;Prezzo',
      'Catégorie;Nom;Quantité;Stock min.;Prix',
    ]) {
      final item = parse('$header\nSecos;Arroz;4;2;1,5').single;
      expect(
        (item.name, item.categoryName, item.quantity, item.minStock, item.cost),
        ('Arroz', 'Secos', 4, 2, 1.5),
        reason: header,
      );
    }
  });

  test('sin títulos, la primera fila es un producto', () {
    expect(parse('Arroz,1\nSal,2').map((item) => item.name), ['Arroz', 'Sal']);
    expect(parse('Name\nArroz').single.name, 'Arroz');
  });

  test('un nombre que es un número no cambia', () {
    expect(parse('0012,3').single.name, '0012');
  });

  test('entiende miles y monedas', () {
    for (final (text, value) in [
      ('1.200,50', 1200.5),
      ('1,200.50', 1200.5),
      ("1'200.50", 1200.5),
      ('CHF 12.50', 12.5),
      ('Fr. 12.50', 12.5),
      ('Fr. 12,50', 12.5),
      ('Fr. 12', 12),
      ('.5', 0.5),
      ('1.200.000', 1200000),
      ('0,75', 0.75),
    ]) {
      expect(parse('Arroz;1;kg;1;$text').single.cost, value, reason: text);
    }
  });

  test('entiende el tipo en otros idiomas', () {
    for (final (text, type) in [
      ('utensil', ItemType.utensil),
      ('Utensilio / Vajilla', ItemType.utensil),
      ('Geräte / Technik', ItemType.equipment),
      ('Équipement', ItemType.equipment),
      ('Pulizia / Chimico', ItemType.cleaning),
      ('Insumo', ItemType.consumable),
    ]) {
      expect(parse('Nombre;Tipo\nX;$text').single.itemType, type, reason: text);
    }
  });

  test('lee bien los acentos de cada programa', () {
    const text = 'Nombre;Stock\nJamón ibérico;1';
    final utf16 = [
      0xFF, 0xFE, //
      for (final unit in text.codeUnits) ...[unit & 0xFF, unit >> 8],
    ];
    for (final bytes in [
      utf8.encode(text),
      utf8.encode('\uFEFF$text'),
      latin1.encode(text),
      utf16,
    ]) {
      expect(file(bytes).single.name, 'Jamón ibérico');
    }
  });

  test('explica por qué un archivo no sirve', () {
    expect(() => file([0x50, 0x4B, 3, 4]), fails(CsvFileProblem.excel));
    expect(() => file([0xD0, 0xCF, 0x11, 0xE0]), fails(CsvFileProblem.excel));
    expect(() => file([1, 0, 2]), fails(CsvFileProblem.notText));
    expect(() => file([]), fails(CsvFileProblem.noProducts));
    expect(() => file(utf8.encode('Stock;Unidad\n3;kg')),
        fails(CsvFileProblem.noProducts));
    expect(() => file(Uint8List(CsvInventoryParser.maxFileBytes + 1)),
        fails(CsvFileProblem.tooBig));
  });

  test('la plantilla descargada se puede volver a importar', () {
    for (final lang in ['es', 'en', 'de']) {
      final items = file(CsvInventoryParser.templateFile(lang));
      expect(items, hasLength(3));
      expect(items.first.name, 'Harina 0000');
      expect(items.first.cost, 1200);
    }
  });
}
