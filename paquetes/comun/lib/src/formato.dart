/// Dinero, fechas y textos como se escriben en el Perú.
library;

String numero2(num v) {
  final c = (v.abs() * 100).round();
  final e = '${c ~/ 100}', d = (c % 100).toString().padLeft(2, '0');
  final b = StringBuffer();
  for (var i = 0; i < e.length; i++) {
    if (i > 0 && (e.length - i) % 3 == 0) b.write(',');
    b.write(e[i]);
  }
  return '${v < 0 && c > 0 ? '-' : ''}$b.$d';
}

/// "S/ 129.90"
String soles(num v) => 'S/ ${numero2(v)}';

/// Lee lo que escribe una persona: "129,90", "S/ 1,200.50". Devuelve null si no es un número.
double? leerMonto(String s) {
  var t = s.replaceAll(RegExp(r'[^0-9.,-]'), '');
  if (t.isEmpty) return null;
  if (t.contains(',') && t.contains('.')) {
    t = t.replaceAll(',', '');
  } else if (RegExp(r',\d{1,2}$').hasMatch(t)) {
    t = t.replaceAll(',', '.');
  } else {
    t = t.replaceAll(',', '');
  }
  return double.tryParse(t);
}

double redondear(num v) => (v * 100 + (v < 0 ? -1e-6 : 1e-6)).round() / 100;

const meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'set', 'oct', 'nov', 'dic'];
const diasSemana = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

/// Hora de Lima (UTC-5 todo el año), sin importar la zona del equipo.
DateTime aLima(DateTime d) => d.toUtc().subtract(const Duration(hours: 5));
DateTime ahoraLima() => aLima(DateTime.now());
DateTime hoyLima() {
  final a = ahoraLima();
  return DateTime.utc(a.year, a.month, a.day);
}

String dosDigitos(int n) => n.toString().padLeft(2, '0');

/// "28/12/2026"
String fecha(DateTime d) => '${dosDigitos(d.day)}/${dosDigitos(d.month)}/${d.year}';

/// "2026-12-28", como lo espera la base de datos.
String fechaIso(DateTime d) => '${d.year}-${dosDigitos(d.month)}-${dosDigitos(d.day)}';

/// "28 dic"
String fechaCorta(DateTime d) => '${d.day} ${meses[d.month - 1]}';

/// "el 2 ene" o "entre el 2 y el 4 ene", para decir cuándo debería llegar algo. Vacío si no hay fechas.
String entreDias(Object? desde, Object? hasta) {
  final a = DateTime.tryParse('$desde'), b = DateTime.tryParse('$hasta');
  if (a == null || b == null) return '';
  return a == b ? 'el ${fechaCorta(b)}' : 'entre el ${a.month == b.month ? a.day : fechaCorta(a)} y el ${fechaCorta(b)}';
}

/// Si ese día ya terminó en Perú.
bool yaPaso(Object? dia) { final d = DateTime.tryParse('$dia'); return d != null && hoyLima().isAfter(DateTime.utc(d.year, d.month, d.day)); }

/// "28 dic, 14:05" a partir de un instante de la base de datos.
String momento(Object? iso) {
  final d = DateTime.tryParse('$iso');
  if (d == null) return '';
  final l = aLima(d);
  return '${fechaCorta(l)}, ${dosDigitos(l.hour)}:${dosDigitos(l.minute)}';
}

String numeroComprobante(Object? serie, Object? numero) => '$serie-${'$numero'.padLeft(8, '0')}';

const nombresTipo = {'01': 'Factura', '03': 'Boleta', '07': 'Nota de crédito', '09': 'Guía de remisión', 'NV': 'Nota de venta'};
const nombresGasto = {
  'alquiler': 'Alquiler', 'sueldos': 'Sueldos', 'servicios': 'Luz, agua, internet', 'movilidad': 'Movilidad y envíos',
  'publicidad': 'Publicidad', 'insumos': 'Bolsas e insumos', 'impuestos': 'Impuestos', 'otros': 'Otros',
};
const nombresMedio = {
  'efectivo': 'Efectivo', 'yape': 'Yape', 'plin': 'Plin', 'tarjeta': 'Tarjeta',
  'transferencia': 'Transferencia', 'vale': 'Vale', 'adelanto': 'Adelanto', 'credito': 'Crédito', 'contraentrega': 'Al recibir', 'en_linea': 'Tarjeta o Yape en línea',
};
const nombresPublico = {'mujer': 'Mujer', 'hombre': 'Hombre', 'ninos': 'Niños', 'bebe': 'Bebé', 'unisex': 'Unisex'};
const nombresDocumento = {'1': 'DNI', '6': 'RUC', '4': 'Carné de extranjería', '7': 'Pasaporte', '0': 'Sin documento'};

/// El dígito que cierra un RUC del que ya se escribieron los otros diez.
String ultimoDigitoRuc(String diez) {
  const pesos = [5, 4, 3, 2, 7, 6, 5, 4, 3, 2];
  var suma = 0;
  for (var i = 0; i < 10; i++) { suma += (diez.codeUnitAt(i) - 48) * pesos[i]; }
  return '${(11 - suma % 11) % 10}';
}

/// El RUC completo, si solo falta el último dígito y lo escrito puede ser un RUC.
String? rucPorCompletar(String v) => RegExp(r'^(10|15|16|17|20)\d{8}$').hasMatch(v) ? v + ultimoDigitoRuc(v) : null;

/// Qué falta para que un documento esté completo (vacío si no hay nada que decir).
String faltanDigitos(String v, int largo) => v.isEmpty || v.length >= largo ? '' : v.length == largo - 1 ? 'Falta 1 dígito' : 'Faltan ${largo - v.length} dígitos';

/// Dígito verificador del RUC (módulo 11), igual que en la base de datos.
bool rucValido(String r) {
  if (!RegExp(r'^(10|15|16|17|20)\d{9}$').hasMatch(r)) return false;
  const p = [5, 4, 3, 2, 7, 6, 5, 4, 3, 2];
  var s = 0;
  for (var i = 0; i < 10; i++) {
    s += int.parse(r[i]) * p[i];
  }
  var d = 11 - s % 11;
  if (d == 10) d = 0;
  if (d == 11) d = 1;
  return '$d' == r[10];
}

bool documentoValido(String tipo, String n) => switch (tipo) {
  '6' => rucValido(n),
  '1' => RegExp(r'^\d{8}$').hasMatch(n),
  '4' || '7' => RegExp(r'^[A-Za-z0-9]{6,12}$').hasMatch(n),
  _ => true,
};

String sinTildes(String s) {
  const de = 'áéíóúüñÁÉÍÓÚÜÑ', a = 'aeiouunAEIOUUN';
  final b = StringBuffer();
  for (final c in s.split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : a[i]);
  }
  return b.toString();
}

/// Busca todas las palabras, sin importar tildes, mayúsculas ni el orden.
bool coincide(String texto, String consulta) {
  final t = sinTildes(texto).toLowerCase();
  return sinTildes(consulta).toLowerCase().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).every(t.contains);
}

/// "LA VICTORIA" → "La Victoria". Si ya tiene minúsculas, se deja como está.
String enTitulo(String s) => s == s.toUpperCase() ? s.toLowerCase().split(' ').map((p) => p.isEmpty || const {'de', 'del', 'y'}.contains(p) ? p : p[0].toUpperCase() + p.substring(1)).join(' ') : s;

/// "Alba & Retama" → "alba-retama"
String direccionWeb(String nombre) {
  final s = sinTildes(nombre).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return s.length > 40 ? s.substring(0, 40).replaceAll(RegExp(r'-+$'), '') : s;
}
