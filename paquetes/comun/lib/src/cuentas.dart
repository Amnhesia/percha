/// Las cuentas bancarias de la tienda. Se guardan como texto, una por línea: «BCP: 191-1234567-0-12 | CCI 002-191-…».
library;

typedef Cuenta = ({String banco, String numero, String cci});

/// Los bancos que ofrece la lista. Los cuatro primeros son los que lee Percha Cobros en una transferencia.
const bancosPeru = ['BCP', 'Interbank', 'BBVA', 'Banco de la Nación', 'Scotiabank', 'BanBif'];

final _nueva = RegExp(r'^([^:|\d]{2,40}):\s*([^|]*?)\s*(?:\|\s*CCI\s+(.+))?$'), _suelta = RegExp(r'^(BCP|Interbank|BBVA|Banco de la Naci[oó]n|Scotiabank|BanBif)\b[^\d]{0,24}([\d][\d -]{6,28}\d)(?:[^\d]*CCI[^\d]*([\d][\d -]{16,28}\d))?\.?$', caseSensitive: false);

/// Entiende también lo escrito a mano antes de que hubiera una línea por banco. Lo que no reconoce sale tal cual, sin banco.
List<Cuenta> leerCuentas(Object? texto) => [
  for (final l in '${texto ?? ''}'.split('\n').map((x) => x.trim())) if (l.isNotEmpty) () {
    final m = _suelta.firstMatch(l) ?? _nueva.firstMatch(l);
    if (m == null) return (banco: '', numero: l, cci: '');
    final b = m[1]!.trim();
    return (banco: bancosPeru.firstWhere((x) => x.toLowerCase() == b.toLowerCase().replaceAll('nacion', 'nación'), orElse: () => b), numero: m[2]!.trim(), cci: (m[3] ?? '').trim());
  }(),
];

String? escribirCuentas(Iterable<Cuenta> l) {
  String limpio(String t) => t.replaceAll(RegExp(r'[|\n]'), ' ').trim();
  final r = [for (final c in l) if (limpio(c.numero).isNotEmpty || limpio(c.cci).isNotEmpty) '${c.banco.isEmpty ? '' : '${c.banco}: '}${limpio(c.numero)}${limpio(c.cci).isEmpty ? '' : ' | CCI ${limpio(c.cci)}'}'].join('\n');
  return r.isEmpty ? null : r;
}

/// El CCI tiene siempre 20 dígitos.
bool cciMal(String t) { final n = t.replaceAll(RegExp(r'\D'), '').length; return n != 0 && n != 20; }
