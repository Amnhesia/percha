/// Importe en letras (leyenda 1000 de SUNAT): "CIENTO VEINTE CON 50/100 SOLES".
/// Misma lógica que `supabase/functions/_shared/sunat/letras.ts` (lo que va en el XML).
library;

const _unidades = ['', 'UNO', 'DOS', 'TRES', 'CUATRO', 'CINCO', 'SEIS', 'SIETE', 'OCHO', 'NUEVE', 'DIEZ',
  'ONCE', 'DOCE', 'TRECE', 'CATORCE', 'QUINCE', 'DIECISÉIS', 'DIECISIETE', 'DIECIOCHO', 'DIECINUEVE', 'VEINTE',
  'VEINTIUNO', 'VEINTIDÓS', 'VEINTITRÉS', 'VEINTICUATRO', 'VEINTICINCO', 'VEINTISÉIS', 'VEINTISIETE', 'VEINTIOCHO', 'VEINTINUEVE'];
const _decenas = ['', '', '', 'TREINTA', 'CUARENTA', 'CINCUENTA', 'SESENTA', 'SETENTA', 'OCHENTA', 'NOVENTA'];
const _centenas = ['', 'CIENTO', 'DOSCIENTOS', 'TRESCIENTOS', 'CUATROCIENTOS', 'QUINIENTOS', 'SEISCIENTOS',
  'SETECIENTOS', 'OCHOCIENTOS', 'NOVECIENTOS'];

String _hastaMil(int n, bool apocope) {
  if (n == 0) return '';
  if (n == 100) return 'CIEN';
  final c = n ~/ 100, r = n % 100;
  var resto = '';
  if (r > 0 && r < 30) {
    resto = _unidades[r];
  } else if (r >= 30) {
    resto = _decenas[r ~/ 10] + (r % 10 != 0 ? ' Y ${_unidades[r % 10]}' : '');
  }
  if (apocope) resto = resto.replaceFirst(RegExp(r'VEINTIUNO$'), 'VEINTIÚN').replaceFirst(RegExp(r'UNO$'), 'UN');
  return [_centenas[c], resto].where((x) => x.isNotEmpty).join(' ');
}

String _milesApocope(int n) {
  final miles = n ~/ 1000, resto = n % 1000;
  return [miles > 0 ? (miles == 1 ? 'MIL' : '${_hastaMil(miles, true)} MIL') : '', _hastaMil(resto, true)].where((x) => x.isNotEmpty).join(' ');
}

String enteroEnLetras(int n) {
  if (n == 0) return 'CERO';
  final millones = n ~/ 1000000, miles = (n % 1000000) ~/ 1000, resto = n % 1000;
  final partes = <String>[
    if (millones > 0) millones == 1 ? 'UN MILLÓN' : '${_milesApocope(millones)} MILLONES',
    if (miles > 0) miles == 1 ? 'MIL' : '${_hastaMil(miles, true)} MIL',
    if (resto > 0) _hastaMil(resto, false),
  ];
  return partes.join(' ');
}

String importeEnLetras(num total, String moneda) {
  final centimos = (total.abs() * 100).round();
  final entero = centimos ~/ 100, cent = centimos % 100;
  final nombre = moneda == 'USD' ? 'DÓLARES AMERICANOS' : (moneda == 'EUR' ? 'EUROS' : 'SOLES');
  return '${enteroEnLetras(entero)} CON ${cent.toString().padLeft(2, '0')}/100 $nombre';
}
