/// Prendas separadas con un adelanto: se guardan, se abonan por partes y se entregan al completar el pago.
library;

import 'package:comun/comun.dart';
import 'package:comun/separacion_pdf.dart';
import 'package:comun/descarga.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/cliente.dart';
import '../piezas/comunes.dart';
import '../piezas/emision.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import '../venta.dart';
import 'vender.dart' show cobrar;
import 'ventas.dart' show verComprobante;

double _saldo(Mapa x) => redondear(decimal(x['total']) - decimal(x['pagado']));
bool _vencio(Mapa x) => x['estado'] == 'abierta' && '${x['vence']}'.compareTo(fechaIso(hoyLima())) < 0;
String _dia(Object? iso) => fecha(DateTime.parse('${iso}T00:00:00Z'));

/// Pide los datos del cliente y el adelanto, y separa lo que hay en la cuenta.
Future<Mapa?> separarVenta(BuildContext c, Venta v) async {
  final s = Alcance.leer(c), total = v.total(0), minimo = redondear(total * entero(s.tienda!['separa_minimo'] ?? 0) / 100);
  final nombre = TextEditingController(text: '${v.cliente['tipo_doc']}' == '0' ? '' : '${v.cliente['nombre'] ?? ''}'), celular = TextEditingController(text: '${v.cliente['telefono'] ?? ''}'), deja = TextEditingController(text: minimo > 0 ? numero2(minimo) : ''), nota = TextEditingController();
  var vence = hoyLima().add(Duration(days: entero(s.tienda!['separa_dias'] ?? 15)));
  final monto = await abrirPanel<double>(c, titulo: 'Separar ${soles(total)}', ancho: 460, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) {
    final d = redondear(leerMonto(deja.text) ?? 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Las prendas quedan guardadas para el cliente. El comprobante se emite cuando termina de pagar y se las lleva.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 16),
      CampoTexto('Nombre del cliente', nombre, foco: true, max: 120), const SizedBox(height: 14), CampoTexto('Celular', celular, teclado: TextInputType.phone, max: 15, ayuda: 'Para avisarle antes de que venza'), const SizedBox(height: 14),
      CampoMonto('Deja ahora', deja, ayuda: minimo > 0 ? 'Mínimo ${soles(minimo)}' : null, alCambiar: (_) => pintar(() {})), const SizedBox(height: 14),
      CampoFecha('Se guarda hasta', vence, (x) => pintar(() => vence = x ?? vence)), const SizedBox(height: 14), CampoTexto('Nota (opcional)', nota, max: 300), const SizedBox(height: 16),
      Renglon('Le faltará', soles(redondear(total - d)), fuerte: true), const SizedBox(height: 14),
      FilledButton(onPressed: () {
        if (nombre.text.trim().length < 2) return avisar(c, 'Escribe el nombre del cliente.', mal: true);
        if (!RegExp(r'^(51)?9\d{8}$').hasMatch(celular.text.replaceAll(RegExp(r'\D'), ''))) return avisar(c, 'Escribe un celular de 9 dígitos.', mal: true);
        if (d < minimo) return avisar(c, 'El adelanto mínimo es ${soles(minimo)}.', mal: true);
        if (d >= total) return avisar(c, 'Con ese monto ya está pagado: usa Cobrar.', mal: true);
        Navigator.pop(c, d);
      }, child: Text(d > 0 ? 'Continuar con ${soles(d)}' : 'Separar sin adelanto')),
    ]);
  }));
  if (monto == null || !c.mounted) return null;
  Future<Mapa> guardar(List<Mapa> pagos) async => Mapa.from(await s.s.rpc('separar', {'p_tienda': s.id, 'p_items': v.items, 'p_pagos': pagos, 'p_datos': {
    'clave': v.clave, 'local_id': s.localId, 'nombre': nombre.text.trim(), 'telefono': celular.text, 'tipo_doc': v.cliente['tipo_doc'], 'num_doc': v.cliente['num_doc'], 'vence': fechaIso(vence), 'nota': nota.text}}) as Map);
  if (monto == 0) { Mapa? r; await intentar(c, () async => r = await guardar(const [])); return r; }
  return (await cobrar(c, total: monto, si: 'Recibir y separar', alCobrar: guardar))?.$1;
}

/// Lo que se separó, con su constancia y el mensaje para el cliente.
Future<void> mostrarSeparada(BuildContext c, Mapa x, {String titulo = 'Prendas separadas'}) => abrirPanel(c, titulo: titulo, ancho: 440, cuerpo: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
  Aviso('Separación ${x['numero']} de ${x['nombre']}, guardada hasta el ${_dia(x['vence'])}.', clase: 'bien'), const SizedBox(height: 14),
  Renglon('Total', soles(decimal(x['total']))), Renglon('Pagado', soles(decimal(x['pagado']))), Renglon('Le falta', soles(_saldo(x)), fuerte: true), const SizedBox(height: 16),
  Wrap(spacing: 10, runSpacing: 10, children: [OutlinedButton(onPressed: () => imprimirSeparacion(c, '${x['id']}'), child: const Text('Imprimir constancia')), OutlinedButton(onPressed: () => _wa(c, x, 'separacion', 'Enviar constancia'), child: const Text('Enviar por WhatsApp')), FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Listo'))]),
]));

Future<Mapa> _completa(Sesion s, String id) async => (await s.s.leer('separaciones', campos: '*,separacion_items(*),separacion_abonos(*)', iguales: {'id': id})).first;

Future<void> imprimirSeparacion(BuildContext c, String id) => intentar(c, () async {
  final s = Alcance.leer(c), x = await _completa(s, id);
  try { final f = await disenoTicket(s); imprimirPdf(await separacionPdf(x, tienda: '${s.tienda!['nombre']}', direccion: '${s.local?['direccion'] ?? s.tienda!['direccion'] ?? ''}', letras: f.letras, diseno: f.diseno, logo: f.logo)); } catch (_) { throw ErrorServidor('No se pudo armar la constancia. Intenta de nuevo.'); }
});

Future<void> _wa(BuildContext c, Mapa x, String clave, String titulo) async {
  final s = Alcance.leer(c), d = x['separacion_items'] == null ? await _completa(s, '${x['id']}') : x;
  if (!c.mounted) return;
  await mandarWhatsapp(c, titulo: titulo, celular: '${x['telefono'] ?? ''}', mensaje: s.redactarWa(clave, {'cliente': '${x['nombre']}'.split(' ').first, 'total': soles(decimal(x['total'])), 'pagado': soles(decimal(x['pagado'])), 'saldo': soles(_saldo(x)), 'fecha': _dia(x['vence']),
    'detalle': [for (final i in listaDe(d['separacion_items'])) '${i['cantidad']} × ${i['descripcion']}, talla ${i['talla']} ${'${i['color']}'.toLowerCase()}'].join('\n')}));
}

class PantallaSeparaciones extends StatefulWidget {
  const PantallaSeparaciones({super.key});
  @override
  State<PantallaSeparaciones> createState() => _PantallaSeparacionesState();
}

class _PantallaSeparacionesState extends State<PantallaSeparaciones> {
  String ver = 'abierta', busca = '';
  int vuelta = 0;
  void _otra() { if (mounted) setState(() => vuelta++); }

  @override
  Widget build(BuildContext context) => Pantalla(titulo: 'Separaciones', nota: 'Prendas guardadas con un adelanto. Se separan desde Vender.', hijos: [
    Wrap(spacing: 14, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [Opciones(ver, const {'abierta': 'Abiertas', 'entregada': 'Entregadas', 'cancelada': 'Canceladas'}, (v) => setState(() { ver = v; vuelta++; })), Buscador('Buscar cliente', (x) => setState(() => busca = x), ancho: 260)]), const SizedBox(height: 16),
    Leer<List<Mapa>>(vuelta: vuelta, que: (s) => s.s.leer('separaciones', campos: '*,separacion_items(*),separacion_abonos(*)', iguales: {'tienda_id': s.id, 'estado': ver}, orden: ver == 'abierta' ? 'vence' : 'updated_at', desc: ver != 'abierta', limite: 200), ver: (_, todas, _) {
      final l = [for (final x in todas) if (coincide('${x['nombre']} ${x['telefono']} ${x['num_doc']} ${x['numero']}', busca)) x];
      if (l.isEmpty) return Hoja(hijo: Vacio(silueta: 'vestido', texto: ver == 'abierta' ? (busca.isEmpty ? 'No hay prendas separadas. En Vender, arma la cuenta y toca «Separar con adelanto».' : 'Nadie con ese nombre.') : 'Aquí no hay nada todavía.'));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (ver == 'abierta') Padding(padding: const EdgeInsets.only(bottom: 14), child: Text('Por cobrar ${soles(redondear(l.fold(0.0, (a, x) => a + _saldo(x))))}, ya dejaron ${soles(redondear(l.fold(0.0, (a, x) => a + decimal(x['pagado']))))}', style: const TextStyle(color: Tinte.tenue))),
        Campos([for (final x in l) _Separacion(x, _otra, key: ValueKey(x['id']))], minimo: 380, separa: 16),
      ]);
    }),
  ]);
}

class _Separacion extends StatelessWidget {
  const _Separacion(this.x, this.otra, {super.key});
  final Mapa x;
  final VoidCallback otra;

  Future<void> _abonar(BuildContext c) async {
    final s = Alcance.leer(c), monto = TextEditingController(), falta = _saldo(x);
    final m = await abrirPanel<double>(c, titulo: 'Recibir un abono', ancho: 400, cuerpo: (_) => Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Renglon('Le falta', soles(falta), fuerte: true), const SizedBox(height: 12), CampoMonto('Deja ahora', monto, foco: true), const SizedBox(height: 18),
      FilledButton(onPressed: () { final n = redondear(leerMonto(monto.text) ?? 0); n <= 0 || n > falta ? avisar(c, 'Escribe un monto de hasta ${soles(falta)}.', mal: true) : Navigator.pop(c, n); }, child: const Text('Continuar')),
    ])));
    if (m == null || !c.mounted) return;
    final r = await cobrar(c, total: m, si: 'Recibir abono', alCobrar: (pagos) async => Mapa.from(await s.s.rpc('abonar_separacion', {'p_id': x['id'], 'p_pagos': pagos}) as Map));
    if (r == null) return;
    otra();
    if (c.mounted) await mostrarSeparada(c, r.$1, titulo: 'Abono recibido');
  }

  Future<void> _entregar(BuildContext c) async {
    final s = Alcance.leer(c), falta = _saldo(x);
    var tipo = s.personal ? 'NV' : '${x['tipo_doc']}' == '6' ? '01' : '03';
    var cliente = <String, dynamic>{'tipo_doc': '${x['tipo_doc']}', 'num_doc': x['num_doc'] == '-' ? '' : x['num_doc'], 'nombre': x['nombre'], 'telefono': x['telefono']};
    final sigue = await abrirPanel<bool>(c, titulo: 'Entregar la separación ${x['numero']}', ancho: 480, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (s.personal) const Text('Nota de venta', style: TextStyle(fontWeight: FontWeight.w600)) else Opciones(tipo, const {'03': 'Boleta', '01': 'Factura', 'NV': 'Nota de venta'}, (t) => pintar(() => tipo = t)), const SizedBox(height: 14),
      CamposCliente(inicial: cliente, soloRuc: tipo == '01', alCambiar: (y) => cliente = {...y, 'telefono': x['telefono'], if ('${y['tipo_doc']}' == '0') 'nombre': x['nombre']}), const SizedBox(height: 16),
      Renglon('Total', soles(decimal(x['total']))), Renglon('Ya pagó', soles(decimal(x['pagado']))), Renglon('Falta', soles(falta), fuerte: true), const SizedBox(height: 16),
      FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('Continuar, ${soles(falta)}')),
    ])));
    if (sigue != true || !c.mounted) return;
    final r = await cobrar(c, total: falta, si: 'Cobrar y entregar', credito: s.vendeAlCredito && '${cliente['tipo_doc']}' != '0', alCobrar: (pagos) async => Mapa.from(await s.s.rpc('entregar_separacion', {'p_id': x['id'], 'p_datos': {'tipo': tipo, 'cliente': cliente}, 'p_pagos': pagos}) as Map));
    if (r == null || !c.mounted) return;
    s.refrescarPrendas().ignore();
    await mostrarEmitido(c, r.$1, vuelto: r.$2, celular: '${x['telefono'] ?? ''}', titulo: 'Prendas entregadas');
    otra();
  }

  Future<void> _cancelar(BuildContext c) async {
    final s = Alcance.leer(c), motivo = TextEditingController(), pagado = decimal(x['pagado']);
    var devolver = pagado > 0 ? 'efectivo' : 'nada';
    final r = await abrirPanel<Mapa>(c, titulo: '¿Cancelar la separación ${x['numero']}?', ancho: 460, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Las prendas vuelven a la venta.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
      if (pagado > 0) ...[Text('¿Qué pasa con los ${soles(pagado)} que dejó?', style: const TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8), Opciones(devolver, const {'efectivo': 'Efectivo', 'yape': 'Yape', 'plin': 'Plin', 'transferencia': 'Transferencia', 'vale': 'Un vale', 'nada': 'Se queda en la tienda'}, (v) => pintar(() => devolver = v)), const SizedBox(height: 14)],
      CampoTexto('Motivo', motivo, max: 200), const SizedBox(height: 18),
      BotonEspera('Cancelar separación', peligro: true, alTocar: () async { final y = Mapa.from(await s.s.rpc('cancelar_separacion', {'p_id': x['id'], 'p_motivo': motivo.text, 'p_devolver': devolver}) as Map); if (c.mounted) Navigator.pop(c, y); }),
    ])));
    if (r == null || !c.mounted) return;
    s.refrescarPrendas().ignore();
    otra();
    avisar(c, r['vale'] == null ? 'Separación cancelada' : 'Separación cancelada. Vale ${r['vale']} por ${soles(pagado)}');
    if (r['vale'] != null) await mandarWhatsapp(c, titulo: 'Enviar el vale', celular: '${x['telefono'] ?? ''}', mensaje: s.redactarWa('vale', {'cliente': '${x['nombre']}'.split(' ').first, 'total': soles(pagado), 'codigo': '${r['vale']}'}));
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.leer(context), abierta = x['estado'] == 'abierta', vencio = _vencio(x), abonos = listaDe(x['separacion_abonos'])..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
    return Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: Text('${x['nombre']}', style: titular(19))), Estado(vencio ? 'Venció' : const {'abierta': 'Guardada', 'entregada': 'Entregada', 'cancelada': 'Cancelada'}[x['estado']]!, vencio ? 'mal' : const {'abierta': 'info', 'entregada': 'bien', 'cancelada': 'mal'}[x['estado']]!)]), const SizedBox(height: 3),
      Text('N.° ${x['numero']}, ${x['telefono'] ?? ''}${s.variosLocales ? ', ${s.nombreLocal(x['local_id'])}' : ''}', style: const TextStyle(color: Tinte.tenue, fontSize: 14)), if (abierta) Text('Hasta el ${_dia(x['vence'])}', style: TextStyle(color: vencio ? Tinte.mal : Tinte.tenue, fontSize: 14)), const Divider(height: 24),
      for (final i in listaDe(x['separacion_items'])) Renglon('${i['cantidad']} × ${i['descripcion']}, talla ${i['talla']} ${'${i['color']}'.toLowerCase()}', soles(decimal(i['total']))), Renglon('Total', soles(decimal(x['total'])), fuerte: true),
      for (final a in abonos) Renglon('${decimal(a['monto']) < 0 ? 'Devuelto' : 'Dejó'} el ${momento(a['created_at'])}, ${nombresMedio[a['medio']]!.toLowerCase()}', soles(decimal(a['monto']).abs()), color: Tinte.tenue),
      if (abierta) Renglon('Le falta', soles(_saldo(x)), fuerte: true),
      if ('${x['nota'] ?? x['motivo'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${x['motivo'] ?? x['nota']}', style: const TextStyle(color: Tinte.tenue))), const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (abierta && s.activa) ...[FilledButton(onPressed: () => _entregar(context), child: const Text('Entregar')), OutlinedButton(onPressed: () => _abonar(context), child: const Text('Recibir abono'))],
        if (abierta) OutlinedButton.icon(onPressed: () => _wa(context, x, 'separacion_vence', 'Recordar al cliente'), icon: const IconoWhatsapp(t: 19, color: Color(0xFF1B7F4B)), label: const Text('Recordar')),
        if (x['comprobante_id'] != null) OutlinedButton(onPressed: () => verComprobante(context, '${x['comprobante_id']}'), child: const Text('Ver comprobante')),
        OutlinedButton(onPressed: () => imprimirSeparacion(context, '${x['id']}'), child: const Text('Constancia')),
        if (abierta && s.activa && s.esAdmin) TextButton(style: TextButton.styleFrom(foregroundColor: Tinte.mal), onPressed: () => _cancelar(context), child: const Text('Cancelar')),
      ]),
    ]));
  }
}
