/// Lo que deben los clientes por ventas al crédito: cuotas, abonos y recordatorios.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/emision.dart';
import '../sesion.dart';
import '../tema.dart';
import 'vender.dart' show cobrar;
import 'ventas.dart' show verComprobante;

double debeDe(Mapa k) => redondear(decimal(k['monto']) - decimal(k['pagado']) - decimal(k['descontado']));
DateTime _dia(Object? iso) => DateTime.parse('${iso}T00:00:00Z');

/// Cuánto falta de cada cuota: lo pagado cubre primero la más antigua.
List<(Mapa, double)> faltaPorCuota(Mapa k) {
  var cubre = decimal(k['pagado']) + decimal(k['descontado']);
  return [for (final q in listaDe(k['credito_cuotas'])..sort((a, b) => entero(a['numero']).compareTo(entero(b['numero'])))) () {
    final m = decimal(q['monto']), usa = cubre < m ? cubre : m;
    cubre = redondear(cubre - usa);
    return (q, redondear(m - usa));
  }()];
}

double vencidoDe(Mapa k) => redondear(faltaPorCuota(k).where((x) => _dia(x.$1['vence']).isBefore(hoyLima())).fold(0.0, (a, x) => a + x.$2));

class PantallaPorCobrar extends StatefulWidget {
  const PantallaPorCobrar({super.key});
  @override
  State<PantallaPorCobrar> createState() => _PantallaPorCobrarState();
}

class _PantallaPorCobrarState extends State<PantallaPorCobrar> {
  String ver = 'abierto', busca = '';
  int vuelta = 0;
  void _otra() { if (mounted) setState(() => vuelta++); }

  @override
  Widget build(BuildContext context) => Pantalla(titulo: 'Por cobrar', nota: 'Ventas al crédito. En Vender, registra el documento del cliente y elige «Al crédito» al cobrar.', hijos: [
    Wrap(spacing: 14, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [Opciones(ver, const {'abierto': 'Deben', 'pagado': 'Pagadas', 'anulado': 'Anuladas'}, (v) => setState(() { ver = v; vuelta++; })), Buscador('Buscar cliente', (x) => setState(() => busca = x), ancho: 260)]), const SizedBox(height: 16),
    Leer<List<Mapa>>(vuelta: vuelta, que: (s) => s.s.leer('creditos', campos: '*,credito_cuotas(*),credito_abonos(*),comprobantes(tipo,serie,numero,cliente_num_doc)', iguales: {'tienda_id': s.id, 'estado': ver}, orden: 'created_at', desc: true, limite: 300), ver: (_, todas, _) {
      final l = [for (final k in todas) if (coincide('${k['nombre']} ${k['telefono']} ${(k['comprobantes'] as Map?)?['cliente_num_doc']} ${(k['comprobantes'] as Map?)?['numero']}', busca)) k];
      if (ver == 'abierto') l.sort((a, b) => vencidoDe(b).compareTo(vencidoDe(a)));
      if (l.isEmpty) return Hoja(hijo: Vacio(silueta: 'camisa', texto: ver == 'abierto' ? (busca.isEmpty ? 'Nadie te debe.' : 'Nadie con ese nombre.') : 'Aquí no hay nada todavía.'));
      final debe = redondear(l.fold(0.0, (a, k) => a + debeDe(k))), vencido = redondear(l.fold(0.0, (a, k) => a + vencidoDe(k)));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (ver == 'abierto') Padding(padding: const EdgeInsets.only(bottom: 14), child: Text('Te deben ${soles(debe)}${vencido > 0 ? ', de eso ${soles(vencido)} ya venció' : ''}.', style: const TextStyle(color: Tinte.tenue))),
        Campos([for (final k in l) _Deuda(k, _otra, key: ValueKey(k['id']))], minimo: 380, separa: 16),
      ]);
    }),
  ]);
}

class _Deuda extends StatelessWidget {
  const _Deuda(this.k, this.otra, {super.key});
  final Mapa k;
  final VoidCallback otra;

  Future<void> _cobrar(BuildContext c) async {
    final s = Alcance.leer(c), debe = debeDe(k), toca = faltaPorCuota(k).where((x) => x.$2 > 0).firstOrNull?.$2 ?? debe, monto = TextEditingController(text: numero2(toca));
    final m = await abrirPanel<double>(c, titulo: 'Cobrar a ${enTitulo('${k['nombre']}')}', ancho: 400, cuerpo: (_) => Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Renglon('Debe', soles(debe), fuerte: true), const SizedBox(height: 12), CampoMonto('Paga ahora', monto, foco: true), const SizedBox(height: 18),
      FilledButton(onPressed: () { final n = redondear(leerMonto(monto.text) ?? 0); n <= 0 || n > debe ? avisar(c, 'Escribe un monto de hasta ${soles(debe)}.', mal: true) : Navigator.pop(c, n); }, child: const Text('Continuar')),
    ])));
    if (m == null || !c.mounted) return;
    final r = await cobrar(c, total: m, si: 'Registrar el pago', alCobrar: (pagos) async => Mapa.from(await s.s.rpc('abonar_credito', {'p_id': k['id'], 'p_pagos': pagos}) as Map));
    if (r == null || !c.mounted) return;
    otra();
    avisar(c, debeDe(r.$1) <= 0 ? 'Terminó de pagar' : 'Pago registrado. Le falta ${soles(debeDe(r.$1))}');
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.leer(context), v = k['comprobantes'] as Map?, abierto = k['estado'] == 'abierto', vencido = vencidoDe(k), cuotas = faltaPorCuota(k), sigue = cuotas.where((x) => x.$2 > 0).firstOrNull?.$1;
    final doc = v == null ? '' : '${nombresTipo['${v['tipo']}']!.toLowerCase()} ${numeroComprobante(v['serie'], v['numero'])}', abonos = listaDe(k['credito_abonos'])..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
    return Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: Text(enTitulo('${k['nombre']}'), style: titular(19))), Estado(!abierto ? (k['estado'] == 'pagado' ? 'Pagada' : 'Anulada') : vencido > 0 ? 'Vencida' : 'Al día', !abierto ? (k['estado'] == 'pagado' ? 'bien' : 'mal') : vencido > 0 ? 'mal' : 'info')]), const SizedBox(height: 3),
      Text([doc, '${k['telefono'] ?? ''}'].where((x) => x.isNotEmpty).join(', '), style: const TextStyle(color: Tinte.tenue, fontSize: 14)), const Divider(height: 24),
      for (final (q, falta) in cuotas) Renglon('${cuotas.length > 1 ? 'Cuota ${q['numero']}, vence' : 'Vence'} el ${fecha(_dia(q['vence']))}', falta <= 0 ? 'Pagada' : soles(falta), color: falta <= 0 ? Tinte.bien : abierto && _dia(q['vence']).isBefore(hoyLima()) ? Tinte.mal : null),
      for (final a in abonos) Renglon('Pagó el ${momento(a['created_at'])}, ${nombresMedio[a['medio']]!.toLowerCase()}', soles(decimal(a['monto'])), color: Tinte.tenue),
      if (decimal(k['descontado']) > 0) Renglon('Descontado por devolución', soles(decimal(k['descontado'])), color: Tinte.tenue),
      if (abierto) Renglon('Debe', soles(debeDe(k)), fuerte: true) else if (k['vale'] != null) Renglon('Lo pagado quedó en el vale', '${k['vale']}'), const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (abierto && s.activa) FilledButton(onPressed: () => _cobrar(context), child: const Text('Cobrar')),
        if (abierto) OutlinedButton.icon(onPressed: () => mandarWhatsapp(context, titulo: 'Recordar el pago', celular: k['telefono'] as String?, mensaje: s.redactarWa('cobranza', {'cliente': enTitulo('${k['nombre']}'), 'saldo': soles(debeDe(k)), 'documento': doc, 'fecha': sigue == null ? null : fecha(_dia(sigue['vence'])), 'yape': '${s.web['yape'] ?? s.web['plin'] ?? ''}'})), icon: const IconoWhatsapp(t: 19, color: Color(0xFF1B7F4B)), label: const Text('Recordar')),
        OutlinedButton(onPressed: () => verComprobante(context, '${k['comprobante_id']}'), child: const Text('Ver venta')),
      ]),
    ]));
  }
}
