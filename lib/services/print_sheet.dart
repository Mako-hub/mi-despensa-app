import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Columna de una planilla impresa. [flex] es su ancho relativo.
class PrintColumn {
  final String label;
  final double flex;
  final bool alignEnd;

  /// Queda vacía en todas las filas, para escribir a mano.
  final bool blank;

  const PrintColumn(this.label, {this.flex = 1, this.alignEnd = false})
      : blank = false;

  const PrintColumn.blank(this.label, {this.flex = 1})
      : alignEnd = false,
        blank = true;
}

/// Tabla de una [PrintSheet]. Las filas no traen las columnas vacías, que van
/// siempre al final; lo que no tiene dato es null.
class PrintSection {
  final String? title;
  final String? note;
  final List<PrintColumn> columns;
  final List<List<String?>> rows;
  final String? total;

  const PrintSection({
    this.title,
    this.note,
    required this.columns,
    required this.rows,
    this.total,
  });
}

/// Planilla para imprimir. [note] aclara qué se está viendo (filtros, totales).
class PrintSheet {
  static const _maxPortraitColumns = 7;

  final String title;
  final String? note;
  final List<PrintSection> sections;

  const PrintSheet({required this.title, this.note, required this.sections});

  bool get landscape =>
      sections.any((section) => section.columns.length > _maxPortraitColumns);
}

const _replacements = {
  0x2010: '-', 0x2011: '-', 0x2012: '-', 0x2013: '-', 0x2014: '-', //
  0x2212: '-', 0x2018: "'", 0x2019: "'", 0x201C: '"', 0x201D: '"',
  0x201E: '"', 0x2026: '...', 0x2022: '·', 0x20AC: 'EUR', 0x0152: 'OE',
  0x0153: 'oe', 0x2009: ' ', 0x202F: ' ', 0x200B: '',
};

/// La letra del PDF solo tiene los caracteres de Europa occidental: el resto
/// se cambia por su equivalente, o por "?".
String printableText(String text) => String.fromCharCodes([
      for (final rune in text.runes)
        if (_replacements[rune] case final replacement?)
          ...replacement.runes
        // Acentos sueltos, que quedan después de su letra.
        else if (rune < 0x300 || rune > 0x36F)
          rune <= 0xFF ? rune : 0x3F,
    ]);

/// Recorta los textos larguísimos: una fila más alta que la hoja no se puede
/// partir y el armado del PDF no terminaría nunca.
String clipText(String text) {
  const maxLines = 6;
  const maxLength = 300;
  final trimmed = text.trim();
  final lines = trimmed.split('\n');
  final short = lines.take(maxLines).join('\n');
  if (short.length <= maxLength) {
    return lines.length > maxLines ? '$short...' : short;
  }
  return '${short.substring(0, maxLength)}...';
}

/// Arma [sheet] en A4 y blanco y negro.
Future<Uint8List> buildSheetPdf(
  PrintSheet sheet, {
  required String restaurantName,
  required String lang,
  DateTime? now,
}) {
  const maxPages = 1000;
  final date = DateFormat.yMd(lang).add_Hm().format(now ?? DateTime.now());
  final note = sheet.note ?? '';
  final small = _style(8.5);
  final document = pw.Document()
    ..addPage(
      pw.MultiPage(
        maxPages: maxPages,
        pageFormat:
            sheet.landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: _text(
                  '$restaurantName · ${sheet.title} · $date',
                  small,
                  maxLines: 1,
                ),
              ),
              _text(
                AppStrings.translate(lang, 'print_page', {
                  'page': context.pageNumber,
                  'total': context.pagesCount,
                }),
                small,
              ),
            ],
          ),
        ),
        build: (_) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Expanded(child: _text(sheet.title, _style(18, bold: true))),
              pw.SizedBox(width: 12),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  _text(restaurantName, _style(11, bold: true)),
                  _text(date, _style(10)),
                ],
              ),
            ],
          ),
          pw.Divider(thickness: 1.5, height: 12),
          if (note.isNotEmpty) _text(note, _style(10)),
          for (final section in sheet.sections) ..._buildSection(section),
        ],
      ),
    );
  return document.save();
}

pw.TextStyle _style(double size, {bool bold = false}) => pw.TextStyle(
      fontSize: size,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );

pw.Widget _text(String text, pw.TextStyle style, {int? maxLines}) =>
    pw.Text(printableText(clipText(text)), style: style, maxLines: maxLines);

List<pw.Widget> _buildSection(PrintSection section) {
  // Para no dejar el título solo al pie de la hoja.
  const titleFreeSpace = 90.0;
  // Alto cómodo para escribir a mano.
  const writableHeight = 24.0;
  // Tope para que la fila siempre entre en una hoja.
  const maxCellLines = 12;
  final title = section.title ?? '';
  final note = section.note ?? '';
  final total = section.total ?? '';
  final columns = section.columns;
  final blanks = columns.where((column) => column.blank).length;
  final alignments = {
    for (final (index, column) in columns.indexed)
      index:
          column.alignEnd ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
  };
  return [
    if (title.isNotEmpty) pw.NewPage(freeSpace: titleFreeSpace),
    pw.SizedBox(height: 10),
    // El total va arriba: al final podría quedar solo en la hoja siguiente.
    if (title.isNotEmpty || total.isNotEmpty)
      pw.Row(
        children: [
          pw.Expanded(child: _text(title, _style(12, bold: true))),
          _text(total, _style(11, bold: true)),
        ],
      ),
    if (note.isNotEmpty) _text(note, _style(9)),
    pw.SizedBox(height: 4),
    pw.TableHelper.fromTextArray(
      border: pw.TableBorder.all(width: 0.5),
      headerStyle: _style(9, bold: true),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      cellHeight: blanks > 0 ? writableHeight : 0,
      headerHeight: 0,
      cellAlignments: alignments,
      headerAlignments: alignments,
      columnWidths: {
        for (final (index, column) in columns.indexed)
          index: pw.FlexColumnWidth(column.flex),
      },
      headers: [for (final column in columns) printableText(column.label)],
      data: [
        for (final row in section.rows)
          [
            for (final value in row)
              _text(
                value == null || value.trim().isEmpty ? '-' : value,
                _style(9),
                maxLines: maxCellLines,
              ),
            for (var i = 0; i < blanks; i++) '',
          ],
      ],
    ),
  ];
}
