/// Monedas que se pueden elegir para un local, con su símbolo. Las que llevan
/// espacio lo tienen fijo, para que el importe no se corte en dos renglones.
const Map<String, String> currencySymbols = {
  'CHF': 'CHF\u00A0',
  'EUR': '€\u00A0',
  'USD': 'US\$\u00A0',
  'GBP': '£',
  'ARS': '\$',
  'BRL': 'R\$\u00A0',
  'MXN': '\$',
  'CLP': '\$',
  'COP': '\$',
  'PEN': 'S/\u00A0',
  'UYU': '\$U\u00A0',
};

/// Moneda del local activo. La fija AppConfigProvider al cambiar de local; es
/// global, como el idioma, porque también la usan los PDF y las impresiones.
abstract final class ActiveCurrency {
  static String? _code;

  /// null = el local todavía no eligió moneda.
  static String? get code => _code;

  static set code(String? value) =>
      _code = currencySymbols.containsKey(value) ? value : null;

  static String get symbol => currencySymbols[_code] ?? '\$';
}

/// [number], ya formateado, con el símbolo de la moneda del local.
String withCurrency(String number) => '${ActiveCurrency.symbol}$number';

/// Importe para los PDF de reportes, cuya letra no tiene el símbolo del euro.
String pdfMoney(double value) =>
    withCurrency(value.toStringAsFixed(2)).replaceAll('€', 'EUR');

/// Título de columna con la moneda, ej. "Costo unitario (CHF)".
String labelWithCurrency(String label) =>
    ActiveCurrency.code == null ? label : '$label (${ActiveCurrency.code})';

/// Opciones para elegir moneda: código (vacío = sin elegir) y texto.
Map<String, String> currencyOptions(String unsetLabel) => {
      '': unsetLabel,
      for (final MapEntry(key: code, value: symbol) in currencySymbols.entries)
        code: symbol.trim() == code ? code : '$code · ${symbol.trim()}',
    };
