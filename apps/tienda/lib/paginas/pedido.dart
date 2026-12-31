import 'dart:async';

import 'package:comun/comun.dart';
import 'package:comun/comprobante_pdf.dart' deferred as pdf;
import 'package:comun/descarga.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../control.dart';
import '../culqi_nulo.dart' if (dart.library.js_interop) '../culqi_web.dart';
import '../marco_web.dart';
import 'avance_shalom.dart';
import 'shalom.dart';

/// Seguimiento del pedido: cuánto se pagó, con qué código, el comprobante y dónde va. Se actualiza solo.
class PaginaPedido extends StatefulWidget {
  const PaginaPedido(this.token, {super.key});
  final String token;
  @override
  State<PaginaPedido> createState() => _PaginaPedidoState();
}

class _PaginaPedidoState extends State<PaginaPedido> {
  Mapa? p;
  bool cargando = true, _ruc = false;
  String? error;
  Timer? reloj;
  AppLifecycleListener? vuelve;
  int _consulta = 0, _recibida = 0;
  bool _leyendo = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reloj != null) return;
    // Cada 5 segundos mientras se espera un pago o el comprobante; si no, cada 20.
    var n = 0;
    reloj = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_leyendo || WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden) return;
      if (!_pendiente && p?['comprobante'] != null && p?['courier'] == 'shalom' && p?['estado'] == 'entregado') return;
      if (_pendiente || ++n % 4 == 0) leer();
    });
    vuelve = AppLifecycleListener(onResume: leer);          // al volver de Yape se mira al instante
    leer();
  }

  bool get _pendiente {
    final x = p, comp = x?['comprobante'] as Map?;
    if (x == null || x['estado'] == 'cancelado') return false;
    if (x['pagado'] != true) return x['automatico'] == true;
    return comp == null ? x['comprobante_espera'] != true : comp['estado'] == 'emitido';
  }

  @override
  void dispose() { reloj?.cancel(); vuelve?.dispose(); super.dispose(); }

  Future<void> leer() async {
    final c = context.getInheritedWidgetOfExactType<Alcance>()!.notifier!;
    final consulta = ++_consulta;
    _leyendo = true;
    try {
      final r = await c.rpc('pedido_publico', {'p_token': widget.token});
      if (!mounted || consulta < _recibida) return;
      _recibida = consulta;
      final antes = p, x = r == null ? null : Mapa.from(r as Map);
      c.envioActual = x != null && x['courier'] == 'shalom' && x['pagado'] == true && x['estado'] != 'cancelado' && x['comprobante_token'] is String
          ? (comprobante: x['comprobante_token'] as String, pedido: widget.token, resumen: SeguimientoShalom.pedido(x).datos)
          : null;
      setState(() { p = x; cargando = false; error = null; });
      if (x == null) return;
      final llego = decimal(x['abonado']) - decimal(antes?['abonado']);
      if (antes != null && llego > 0) avisar(context, 'Recibimos tu pago de ${soles(llego)}');
      // La factura sale con la razón social de SUNAT: se consulta una vez, antes de que llegue el pago.
      if (!_ruc && x['tipo_doc'] == '6' && x['ruc_existe'] == null && x['comprobante'] == null) {
        _ruc = true;
        try { await c.funcion('percha-consulta-documento', {'pedido': widget.token}); if (mounted) await leer(); } catch (_) {/* sale con la que escribió el comprador */}
      }
    } on ErrorServidor catch (e) {
      if (mounted && consulta == _consulta) setState(() { cargando = false; error = e.mensaje; });
    } on FormatException {
      if (mounted && consulta == _consulta) setState(() { cargando = false; error = 'No pudimos actualizar tu pedido.'; });
    } finally {
      if (consulta == _consulta) _leyendo = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), s = c.estilo, d = c.datos;
    if (d == null) return MarcoWeb(titulo: 'Tu pedido', hijo: const SizedBox());
    final x = p;
    if (x == null) return MarcoWeb(titulo: 'Tu pedido', hijo: Text(cargando ? 'Buscando tu pedido' : error ?? 'No encontramos este pedido. Revisa que el enlace esté completo.', style: s.cuerpo(t: 18)));
    final estado = '${x['estado']}', cancelado = estado == 'cancelado', pagado = x['pagado'] == true, metodo = '${x['metodo_pago']}', empresa = x['tipo_doc'] == '6', envio = x['entrega'] == 'envio', shalom = x['courier'] == 'shalom', envioShalom = x['envio'] as Map?;
    final total = decimal(x['total']), abonado = decimal(x['abonado']), falta = x['falta'] == null ? total : decimal(x['falta']), ahora = x['parte'] == null ? falta : decimal(x['parte']), enlace = c.enlace('pedido/${widget.token}');
    String aviso() => redactar('pago', {'tienda': d.nombre, 'cliente': '${x['nombre']}', 'total': soles(ahora), 'pedido': '${x['numero']}', 'enlace': enlace}, propios: d.mensajes);
    final seguimiento = shalom ? SeguimientoShalom.pedido(x) : null;
    final llego = estado == 'enviado' && seguimiento?.paso == 2;
    final resumen = cancelado ? 'Motivo: ${x['motivo_cancelacion']}' : !pagado ? (abonado > 0 ? 'Recibimos ${soles(abonado)}. Te faltan ${soles(falta)}.' : shalom && estado == 'enviado' ? '${envioShalom?['rastreo'] == 'entregado' ? 'Shalom ya entregó tu pedido' : 'Tu pedido ya ${llego ? 'está en la agencia' : 'salió por Shalom'}'}. Falta tu pago.' : metodo == 'contraentrega' ? 'Pagas ${soles(total)} al recibirlo.' : 'Falta tu pago para confirmarlo.')
        : seguimiento?.entregado == true ? 'Tu pedido fue entregado. Gracias por tu compra.'
        : seguimiento?.incidencia == true ? 'Tu pago está completo. Estamos revisando tu envío.'
        : llego ? 'Tu pedido ya está en la agencia. Recógelo con ${envioShalom!['clave'] == null ? 'el documento de quien recoge' : 'el documento de quien recoge y tu clave'}.'
        : switch (estado) { 'listo' => 'Tu pago está completo y tu pedido te espera en la tienda.', 'enviado' => 'Tu pago está completo y tu pedido va en camino.', 'entregado' => 'Tu pedido fue entregado. Gracias por tu compra.', _ => 'Tu pago está completo. Estamos preparando tu pedido.' };
    return MarcoWeb(titulo: 'Pedido ${x['numero']}', mensaje: aviso, hijo: Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(header: true, child: Text(cancelado ? 'Tu pedido fue cancelado' : '${empresa ? 'Gracias' : 'Gracias, ${x['nombre']}'}. Pedido N.° ${x['numero']}', style: s.titulo('L', disponible: 700))), const SizedBox(height: 10),
      Semantics(liveRegion: true, child: Text(resumen, style: s.cuerpo(t: 17))),
      if (cancelado && abonado > 0) Padding(padding: const EdgeInsets.only(top: 14), child: _Nota('Habías pagado ${soles(abonado)}. Escríbenos si todavía no te los devolvemos.', Icons.info_outline)),
      if (!cancelado && !pagado && x['reservado'] != null) Padding(padding: const EdgeInsets.only(top: 18), child: _Nota(x['reservado'] == true ? 'Tus prendas están guardadas${estado == 'nuevo' && x['reserva_hasta'] != null ? ' hasta el ${momento(x['reserva_hasta'])}' : ''}.' : 'El tiempo para guardar tus prendas terminó. Escríbenos antes de pagar para confirmar que siguen disponibles.', x['reservado'] == true ? Icons.bookmark_added_outlined : Icons.info_outline)),
      if (empresa && x['ruc_existe'] == false && x['comprobante'] == null && !cancelado) Padding(padding: const EdgeInsets.only(top: 14), child: _Nota('El RUC ${x['documento']} no figura en SUNAT. Escríbenos el correcto para darte tu factura.', Icons.error_outline)),
      if (x['pago'] != null && metodo != 'contraentrega') _CuadroPago(token: widget.token, x: x, ahora: ahora, falta: falta, aviso: aviso, alCambiar: leer),
      if (seguimiento != null && !cancelado && (pagado || envioShalom != null))
        _EnvioShalom(token: widget.token, x: x, seguimiento: seguimiento, sinConexion: error != null, alCambiar: leer,
          actualizar: () { if (!_leyendo) leer(); }),
      _Enlace(enlace: enlace, numero: '${x['numero']}'),
      const SizedBox(height: 34), Semantics(header: true, child: Text('Estado de tu compra', style: s.titulo('S'))), const SizedBox(height: 16),
      _Pasos(x: x, d: d, cancelado: cancelado),
      const SizedBox(height: 30), Semantics(header: true, child: Text('Lo que pediste', style: s.titulo('S'))), const SizedBox(height: 10),
      for (final i in listaDe(x['items'])) _Prenda(i, d),
      if (shalom) _Fila('Envío por Shalom', x['flete_destino'] == true ? (seguimiento!.entregado ? 'Pago en agencia' : 'Lo pagas al recoger') : decimal(x['costo_envio']) > 0 ? soles(decimal(x['costo_envio'])) : 'Gratis')
      else if (envio) _Fila('Envío, ${x['zona']}', decimal(x['costo_envio']) > 0 ? soles(decimal(x['costo_envio'])) : 'Gratis'),
      if (decimal(x['descuento']) > 0) _Fila('Descuento ya incluido${[x['promocion'], if (x['cupon'] != null) 'cupón ${x['cupon']}'].nonNulls.map((n) => ', $n').join()}', '−${soles(decimal(x['descuento']))}'),
      const Divider(height: 22), Row(children: [Expanded(child: Text('Total', style: s.cuerpo(t: 18, peso: 700))), Text(soles(total), style: s.cuerpo(t: 20, peso: 700))]),
      const SizedBox(height: 18),
      if (shalom) ...[Text(seguimiento!.entregado ? 'Agencia de entrega' : 'Lo recoge ${x['recibe']?['nombre'] ?? 'la persona que indicaste'}, con documento ${x['recibe']?['documento'] ?? ''}, en:', style: s.cuerpo(color: s.tenue)), const SizedBox(height: 8), FichaAgencia.pedido(x['agencia'] as Map)]
      else Text(envio ? 'Lo enviamos a ${x['direccion']}, ${x['distrito']}.' : 'Lo recoges en ${d.direccionCompleta}. ${d.web['horario'] ?? ''}', style: s.cuerpo(color: s.tenue)),
    ]))));
  }
}

class _Nota extends StatelessWidget {
  const _Nota(this.texto, this.icono);
  final String texto;
  final IconData icono;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context).estilo;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icono, color: s.primario), const SizedBox(width: 10), Expanded(child: Text(texto, style: s.cuerpo(t: 16)))]);
  }
}

class _Fila extends StatelessWidget {
  const _Fila(this.nombre, this.valor);
  final String nombre, valor;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context).estilo;
    return Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Text(nombre, style: s.cuerpo())), const SizedBox(width: 12), Text(valor, style: s.cuerpo(peso: 600))]));
  }
}

class _Prenda extends StatelessWidget {
  const _Prenda(this.i, this.d);
  final Mapa i;
  final DatosTienda d;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context).estilo, prenda = d.prendas.where((p) => p.variantes.any((v) => v.id == i['variante_id'])).firstOrNull;
    return Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
      if (prenda != null) ...[ClipRRect(borderRadius: BorderRadius.circular(s.tema.esquinas.clamp(0, 10).toDouble()), child: SizedBox(width: 58, height: 70, child: ImagenPrenda(prenda, color: '${i['color']}', fondo: s.suave))), const SizedBox(width: 14)],
      Expanded(child: Text('${i['cantidad']} × ${i['descripcion']}, talla ${i['talla']}, ${'${i['color']}'.toLowerCase()}', style: s.cuerpo())), const SizedBox(width: 12), Text(soles(decimal(i['total'])), style: s.cuerpo(peso: 600)),
    ]));
  }
}

/// El enlace de esta página, a la vista: con él se vuelve a ver el estado desde cualquier celular.
class _Enlace extends StatelessWidget {
  const _Enlace({required this.enlace, required this.numero});
  final String enlace, numero;
  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), s = c.estilo;
    return Container(margin: const EdgeInsets.only(top: 28), padding: const EdgeInsets.all(20), width: double.infinity, decoration: BoxDecoration(border: Border.all(color: s.linea, width: 1.5), borderRadius: s.radio), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Enlace de tu compra', style: s.cuerpo(t: 18, peso: 700)), const SizedBox(height: 4),
      Text('Ábrelo cuando quieras para ver el estado en detalle. No necesitas cuenta y se actualiza solo.', style: s.cuerpo(t: 15, color: s.tenue)), const SizedBox(height: 10),
      SelectableText(enlace, maxLines: 2, style: s.cuerpo(t: 15, color: s.primario)), const SizedBox(height: 12),
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.icon(onPressed: () { Clipboard.setData(ClipboardData(text: enlace)); avisar(context, 'Enlace copiado'); }, icon: const Icon(Icons.link, size: 20), label: const Text('Copiar enlace')),
        OutlinedButton.icon(onPressed: () => c.abrir(enlaceWhatsapp('Mi pedido N.° $numero en ${c.datos!.nombre}:\n$enlace')), icon: IconoWhatsapp(t: 20, color: s.texto), label: const Text('Guardarlo en mi WhatsApp')),
      ]),
    ]));
  }
}

/// Los datos del ticket de Shalom: con el número y el código se rastrea; con la clave se recoge.
class _EnvioShalom extends StatelessWidget {
  const _EnvioShalom({required this.token, required this.x, required this.seguimiento, required this.sinConexion, required this.alCambiar, required this.actualizar});
  final VoidCallback actualizar;
  final String token;
  final Future<void> Function() alCambiar;
  final Mapa x;
  final SeguimientoShalom seguimiento;
  final bool sinConexion;
  Map get envio => x['envio'] as Map? ?? const {};

  /// El pedido se cierra con su comprobante emitido, y cuando el paquete ya pudo llegar.
  bool get _puedeCerrar { final salio = DateTime.tryParse('${(x['pasos'] as Map?)?['enviado']}'); return x['estado'] == 'enviado' && x['comprobante'] != null && (envio['llego_at'] != null || salio != null && DateTime.now().difference(salio).inHours >= 24); }

  Future<void> _recogido(BuildContext context, Control c) async {
    final si = await showDialog<bool>(context: context, builder: (d) => AlertDialog(backgroundColor: c.estilo.fondo, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: c.estilo.radio), title: Text('¿Ya tienes tu paquete?', style: c.estilo.titulo('S')), content: const Text('Confírmalo solo cuando lo tengas en tus manos. Tu pedido quedará como entregado.'), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Todavía no')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sí, lo tengo'))]));
    if (si != true) return;
    try { await c.rpc('pedido_recogido', {'p_token': token}); if (context.mounted) avisar(context, 'Gracias por avisarnos'); await alCambiar(); } on ErrorServidor catch (e) { if (context.mounted) avisar(context, e.mensaje); }
  }

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), s = c.estilo, movimientos = listaDe(envio['eventos']);
    final pagado = x['pagado'] == true, clave = pagado ? envio['clave'] : null;
    final falta = decimal(x['falta'] ?? x['total']);
    Widget dato(String n, String v, {bool grande = false}) => Padding(padding: const EdgeInsets.only(right: 28, top: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(n, style: s.cuerpo(t: 14, color: s.tenue)),
      Row(mainAxisSize: MainAxisSize.min, children: [Text(v, style: s.cuerpo(t: grande ? 30 : 22, peso: 700)), IconButton(tooltip: 'Copiar $n', onPressed: () { Clipboard.setData(ClipboardData(text: v)); avisar(context, 'Copiado'); }, icon: const Icon(Icons.copy, size: 18))]),
    ]));
    return Container(margin: const EdgeInsets.only(top: 28), padding: const EdgeInsets.all(22), width: double.infinity, decoration: BoxDecoration(color: s.suave, borderRadius: s.radio), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AvanceShalom(seguimiento, s, sinConexion: sinConexion),
      if (!seguimiento.entregado && envio.isNotEmpty) Wrap(children: [
        if (envio['orden'] != null) dato('N.° de orden', '${envio['orden']}'),
        if (envio['codigo'] != null) dato('Código de orden', '${envio['codigo']}'),
      ]),
      if (movimientos.isNotEmpty) ...[
        const SizedBox(height: 16), Text('Movimientos', style: s.cuerpo(peso: 700)),
        for (final (i, m) in movimientos.indexed) Padding(padding: const EdgeInsets.only(top: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 18, height: 24, margin: const EdgeInsets.only(right: 10), alignment: Alignment.center, child: Icon(i == 0 ? Icons.radio_button_checked : Icons.circle, size: i == 0 ? 18 : 8, color: i == 0 ? s.primario : s.tenue)),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${m['texto']}', style: s.cuerpo(peso: i == 0 ? 600 : 400)), if ('${m['lugar'] ?? ''}'.isNotEmpty || m['cuando'] != null) Text([if ('${m['lugar'] ?? ''}'.isNotEmpty) '${m['lugar']}', if (m['cuando'] != null) momento(m['cuando'])].join(', '), style: s.cuerpo(t: 14, color: s.tenue))])),
        ])),
        const SizedBox(height: 6),
      ] else if (!seguimiento.entregado && envio['rastreo'] == 'registrado') Padding(padding: const EdgeInsets.only(top: 12), child: Text('Aquí verás cada movimiento de tu paquete en cuanto Shalom lo informe.', style: s.cuerpo(t: 15, color: s.tenue))),
      if (!seguimiento.entregado) ...[
      const SizedBox(height: 10), Wrap(spacing: 10, runSpacing: 10, children: [
        if (_puedeCerrar) FilledButton.icon(onPressed: () => _recogido(context, c), icon: const Icon(Icons.check, size: 20), label: const Text('Ya lo recogí')),
        OutlinedButton.icon(onPressed: actualizar, icon: const Icon(Icons.refresh, size: 18), label: const Text('Actualizar envío')),
      ]),
      if (clave != null) ...[dato('Clave de recojo', '$clave', grande: true), Text('Dásela solo a quien va a recoger, y únicamente en la agencia.', style: s.cuerpo(t: 15))]
      else if (envio['con_clave'] == true) Padding(padding: const EdgeInsets.only(top: 14), child: _Nota('Te faltan ${soles(falta)}. Cuando completes el pago verás aquí tu clave de recojo: sin ella Shalom no entrega el paquete.', Icons.lock_outline)),
      if (x['flete_destino'] == true) Padding(padding: const EdgeInsets.only(top: 10), child: Text('El envío se lo pagas a Shalom al recoger.', style: s.cuerpo(t: 15))),
      ],
    ]));
  }
}

/// Cada paso con su hora: recibido, pagos con su código, comprobante, preparación y entrega.
class _Pasos extends StatelessWidget {
  const _Pasos({required this.x, required this.d, required this.cancelado});
  final Mapa x;
  final DatosTienda d;
  final bool cancelado;

  static String _lineaPago(Map a) {
    final quien = '${a['nombre'] ?? ''}', cod = '${a['codigo'] ?? ''}', celular = a['medio'] == 'yape' || a['medio'] == 'plin';
    return '${soles(decimal(a['monto']))} con ${nombresMedio[a['medio']] ?? a['medio']}${quien.isEmpty ? '' : ', de $quien'}${a['cuando'] == null ? '' : ', ${momento(a['cuando'])}'}${cod.isEmpty ? '' : '\n${celular ? 'Código de seguridad' : 'Operación'} $cod'}';
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context).estilo, pasos = x['pasos'] as Map? ?? const {}, estado = '${x['estado']}', envio = x['entrega'] == 'envio', pagado = x['pagado'] == true, total = decimal(x['total']), abonado = decimal(x['abonado']), abonos = listaDe(x['abonos']);
    final comp = x['comprobante'] as Map?, token = x['comprobante_token'], alRecibir = x['metodo_pago'] == 'contraentrega', documento = comp != null ? '${nombresTipo[comp['tipo']] ?? 'Comprobante'} ${numeroComprobante(comp['serie'], comp['numero'])}' : x['tipo_doc'] == '6' ? 'Factura' : d.personal ? 'Nota de venta' : 'Boleta';
    final orden = ['nuevo', 'preparando', envio ? 'enviado' : 'listo', 'entregado'], actual = orden.indexOf(estado);
    final sunat = switch (comp?['estado']) { 'aceptado' => 'Aceptada por SUNAT', 'emitido' => 'Se está enviando a SUNAT', 'rechazado' => 'La tienda la está corrigiendo', 'anulando' || 'anulado' => 'Anulada', _ => null };

    final pago = [
      _Paso(pagado ? 'Pago confirmado' : abonado > 0 ? 'Pago por partes' : alRecibir ? 'Pago al recibir' : 'Pago pendiente', hecho: pagado, medio: abonado > 0, cuando: pagado ? x['pago_at'] : null, hijo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (abonado > 0 && !pagado) ...[
          const SizedBox(height: 8), Semantics(label: 'Pagado ${soles(abonado)} de ${soles(total)}', child: ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: (abonado / total).clamp(0, 1), minHeight: 9, color: s.primario, backgroundColor: s.linea))), const SizedBox(height: 6),
          Text('${soles(abonado)} de ${soles(total)}. Faltan ${soles(total - abonado)}.', style: s.cuerpo(t: 15, peso: 700)),
        ],
        for (final a in abonos) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_lineaPago(a), style: s.cuerpo(t: 15, color: s.tenue))),
        if (pagado && !cancelado) _TicketPago(x, d.nombre),
      ])),
      _Paso(comp == null && pagado ? 'Comprobante pendiente de emisión' : documento, hecho: comp != null, medio: pagado, cuando: comp?['cuando'], hijo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text([
          if (comp == null && !cancelado) pagado ? 'Verás tu ${documento.toLowerCase()} aquí en cuanto la tienda la emita.' : 'Podrás consultar tu comprobante aquí después del pago.',
          if (sunat != null) '$sunat${comp?['prueba'] == true ? ' (de prueba, sin valor tributario)' : ''}.',
          if (x['tipo_doc'] == '6') 'A nombre de ${x['nombre']}, RUC ${x['documento']}.' else if (x['documento'] != null) 'Con tu DNI ${x['documento']}.',
        ].join(' '), style: s.cuerpo(t: 15, color: s.tenue)),
        if (token != null) Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton.icon(onPressed: () => context.go('/cpe/$token'), icon: const Icon(Icons.receipt_long_outlined, size: 20), label: const Text('Ver comprobante'))),
      ])),
    ];
    final lista = [
      _Paso('Pedido recibido', hecho: true, cuando: x['created_at']),
      if (!alRecibir) ...pago,
      if (!cancelado) ...[
        _Paso('En preparación', hecho: actual >= 1, cuando: pasos['preparando'], texto: actual == 1 ? 'Estamos separando tus prendas.' : null),
        if (x['courier'] == 'shalom') ...[
          _Paso('Enviado por Shalom', hecho: actual >= 2, cuando: pasos['enviado'], texto: actual == 2 && x['envio']?['llego_at'] == null ? 'Va a la agencia ${x['agencia']?['nombre']}. Te avisaremos cuando llegue.' : null),
          _Paso('En la agencia', hecho: actual >= 3 || x['envio']?['llego_at'] != null, cuando: x['envio']?['llego_at'], texto: actual == 2 && x['envio']?['llego_at'] != null && !const ['entregado', 'problema'].contains(x['envio']?['rastreo']) ? 'Recógelo dentro de 48 horas: después Shalom cobra por guardarlo.' : null),
        ] else envio ? _Paso('En camino', hecho: actual >= 2, cuando: pasos['enviado'], texto: actual == 2 ? 'Va a ${x['direccion']}, ${x['distrito']}.' : null)
            : _Paso('Listo para recoger', hecho: actual >= 2, cuando: pasos['listo'], texto: actual == 2 ? 'En ${d.direccionCompleta}. ${d.web['horario'] ?? ''}'.trim() : null),
        if (alRecibir) ...pago,
        _Paso('Entregado', hecho: actual >= 3, cuando: pasos['entregado']),
      ] else _Paso('Cancelado', hecho: true, cuando: pasos['cancelado']),
    ];
    final ultimo = lista.lastIndexWhere((e) => e.hecho);
    return Column(children: [for (final (i, e) in lista.indexed) e.dibujar(s, fin: i == lista.length - 1, fuerte: i == ultimo, sigue: i < lista.length - 1 && lista[i + 1].hecho)]);
  }
}

class _TicketPago extends StatefulWidget {
  const _TicketPago(this.pedido, this.tienda);
  final Mapa pedido;
  final String tienda;
  @override
  State<_TicketPago> createState() => _TicketPagoState();
}

class _TicketPagoState extends State<_TicketPago> {
  bool preparando = false;
  Future<void> _descargar() async {
    setState(() => preparando = true);
    try {
      await pdf.loadLibrary();
      final normal = await rootBundle.load('packages/comun/letras/Archivo-Regular.ttf');
      final negrita = await rootBundle.load('packages/comun/letras/Archivo-Bold.ttf');
      if (!mounted) return;
      final pedido = widget.pedido, ruta = context.getInheritedWidgetOfExactType<Alcance>()?.notifier?.datos?.logo;
      Uint8List? logo;
      if (ruta != null && !ruta.endsWith('.webp')) {
        try { final r = await http.get(Uri.parse(Archivos.url(ruta))).timeout(const Duration(seconds: 8)); if (r.statusCode == 200) logo = r.bodyBytes; } catch (_) {/* sin logo igual sirve */}
      }
      final b = await pdf.ticketPagoPdf(pedido, widget.tienda, letras: pdf.LetrasPdf(normal, negrita), logo: logo);
      if (mounted) descargar(b, 'ticket-${pedido['numero']}.pdf', 'application/pdf');
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo preparar el ticket. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => preparando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton.icon(
    onPressed: preparando ? null : _descargar, icon: const Icon(Icons.download_outlined, size: 20), label: Text(preparando ? 'Preparando ticket' : 'Ticket de pago')));
}

class _Paso {
  const _Paso(this.titulo, {required this.hecho, this.medio = false, this.cuando, this.texto, this.hijo});
  final String titulo;
  final bool hecho, medio;
  final Object? cuando;
  final String? texto;
  final Widget? hijo;

  Widget dibujar(Estilo s, {required bool fin, required bool fuerte, required bool sigue}) => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    SizedBox(width: 28, child: Column(children: [
      Icon(hecho ? Icons.check_circle : medio ? Icons.timelapse : Icons.radio_button_unchecked, color: hecho || medio ? s.primario : s.linea, size: 26, semanticLabel: hecho ? 'Hecho' : medio ? 'En curso' : 'Pendiente'),
      if (!fin) Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 3), color: sigue ? s.primario : s.linea)),
    ])), const SizedBox(width: 12),
    Expanded(child: Padding(padding: EdgeInsets.only(bottom: fin ? 0 : 18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [Text(titulo, style: s.cuerpo(t: 17, peso: fuerte ? 700 : 500, color: hecho || medio ? null : s.tenue)), if (cuando != null) Text(momento(cuando), style: s.cuerpo(t: 14, color: s.tenue))]),
      if (texto != null) Text(texto!, style: s.cuerpo(t: 15, color: s.tenue)),
      ?hijo,
    ]))),
  ]));
}

/// Cuánto pagar ahora, cómo, y dónde escribir el código si no se reconoció solo.
class _CuadroPago extends StatefulWidget {
  const _CuadroPago({required this.token, required this.x, required this.ahora, required this.falta, required this.aviso, required this.alCambiar});
  final String token;
  final Mapa x;
  final double ahora, falta;
  final String Function() aviso;
  final Future<void> Function() alCambiar;
  @override
  State<_CuadroPago> createState() => _CuadroPagoState();
}

class _CuadroPagoState extends State<_CuadroPago> {
  final op = TextEditingController(), paga = TextEditingController(), parte = TextEditingController();
  late final monto = TextEditingController(text: numero2(widget.ahora));
  bool eligiendo = false, corrigiendo = false, ocupado = false;
  String? error;

  @override
  void didUpdateWidget(_CuadroPago a) { super.didUpdateWidget(a); if (a.ahora != widget.ahora) monto.text = numero2(widget.ahora); }
  @override
  void dispose() { for (final t in [op, paga, parte, monto]) { t.dispose(); } super.dispose(); }

  Future<void> _hacer(Future<Object?> Function() f) async {
    setState(() { ocupado = true; error = null; });
    try { await f(); await widget.alCambiar(); if (mounted) setState(() { eligiendo = corrigiendo = false; }); } on ErrorServidor catch (e) { if (mounted) setState(() => error = e.mensaje); }
    if (mounted) setState(() => ocupado = false);
  }

  Future<void> _partir(Control c, double? m) async {
    if (m != null && (m < 1 || m > widget.falta)) return setState(() => error = m < 1 ? 'Cada parte debe ser de S/ 1.00 o más' : 'Solo faltan ${soles(widget.falta)}');
    await _hacer(() => c.rpc('pagar_parte', {'p_token': widget.token, 'p_monto': m}));
  }

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), s = c.estilo, d = c.datos!, x = widget.x, pago = Mapa.from(x['pago'] as Map), metodo = '${x['metodo_pago']}', solo = x['automatico'] == true, partes = x['por_partes'] == true && widget.falta > 1, linea = metodo == 'en_linea';
    final informo = '${x['operacion'] ?? ''}'.isNotEmpty && !corrigiendo, enParte = widget.ahora < widget.falta;

    final porPartes = !partes ? const <Widget>[] : [
      if (enParte) Padding(padding: const EdgeInsets.only(bottom: 10), child: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [Text('Es una parte: después te faltarán ${soles(widget.falta - widget.ahora)}.', style: s.cuerpo(t: 15)), TextButton(onPressed: ocupado ? null : () => _partir(c, null), child: const Text('Pagar todo'))]))
      else if (!eligiendo) Align(alignment: Alignment.centerLeft, child: TextButton.icon(style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)), onPressed: () => setState(() => eligiendo = true), icon: const Icon(Icons.pie_chart_outline, size: 19), label: const Text('Pagar por partes'))),
      if (eligiendo && !enParte) Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Elige cuánto pagas ahora. Al completar el total podrás descargar tu ticket de pago.', style: s.cuerpo(t: 15)), const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(controller: parte, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Pago ahora', prefixText: 'S/ ', isDense: true))), const SizedBox(width: 10),
          FilledButton(onPressed: ocupado ? null : () { final m = leerMonto(parte.text); m == null ? setState(() => error = 'Escribe cuánto vas a pagar ahora') : _partir(c, m); }, child: const Text('Usar este monto')),
        ]),
      ])),
    ];
    Widget copia(String t, double n, [String antes = '']) => Row(children: [Flexible(child: Text('$antes$t', style: s.cuerpo(t: n, peso: 700))), IconButton(tooltip: 'Copiar', onPressed: () { Clipboard.setData(ClipboardData(text: t)); avisar(context, 'Copiado'); }, icon: const Icon(Icons.copy, size: 20))]);
    final fallo = error == null ? null : Padding(padding: const EdgeInsets.only(bottom: 10), child: Semantics(liveRegion: true, child: Text(error!, style: s.cuerpo(t: 15, peso: 600, color: Theme.of(context).colorScheme.error))));

    if (linea) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [PagoEnLinea(token: widget.token, pago: pago, total: widget.ahora, numero: '${x['numero']}', alPagar: widget.alCambiar), if (pago['culqi'] != null) ...[const SizedBox(height: 8), ...porPartes, ?fallo]]);
    return Container(margin: const EdgeInsets.only(top: 28), padding: const EdgeInsets.all(22), width: double.infinity, decoration: BoxDecoration(color: s.suave, borderRadius: s.radio), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Paga ${soles(widget.ahora)} ${metodo == 'transferencia' ? 'por transferencia' : 'con ${nombresMedio[metodo]}'}', style: s.titulo('S')), const SizedBox(height: 8),
      ...porPartes, ?fallo,
      if (metodo == 'transferencia') for (final q in leerCuentas(pago['destino'])) Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (q.banco.isNotEmpty) Text(q.banco, style: s.cuerpo(peso: 600)), if (q.numero.isNotEmpty) copia(q.numero, q.banco.isEmpty && q.numero.length > 30 ? 17 : 22), if (q.cci.isNotEmpty) copia(q.cci, 17, 'CCI '),
      ]))
      else copia('${pago['destino']}', 22),
      if (pago['titular'] != null) Text('A nombre de ${pago['titular']}', style: s.cuerpo()),
      if (metodo != 'transferencia' || '${pago['numero'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(metodo == 'transferencia' ? 'También puedes enviarlo al celular ${pago['numero']} desde la app de tu banco o billetera.' : 'También sirve desde la app de tu banco: elige enviar a un celular y pon este número.', style: s.cuerpo(t: 15, color: s.tenue))),
      if (pago['qr'] != null) Padding(padding: const EdgeInsets.only(top: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 250, height: 250, padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)), child: Image.network(Archivos.url('${pago['qr']}'), fit: BoxFit.contain, semanticLabel: 'QR para pagar con ${nombresMedio[metodo]}', errorBuilder: (_, _, _) => const Center(child: Text('El QR no cargó. Paga con el número de arriba.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF333333)))))), const SizedBox(height: 8),
        Text('En el mismo celular: guarda el QR, abre tu app, toca escanear y elige la imagen de tu galería.', style: s.cuerpo(t: 15, color: s.tenue)),
        TextButton.icon(onPressed: () => c.abrir(Uri.parse(Archivos.url('${pago['qr']}'))), icon: const Icon(Icons.download_outlined, size: 20), label: const Text('Abrir el QR para guardarlo')),
      ])),
      const SizedBox(height: 16),
      if (solo) Padding(padding: const EdgeInsets.only(bottom: 14), child: Row(children: [SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: s.primario)), const SizedBox(width: 12), Expanded(child: Text('Paga el monto exacto y se confirma solo en unos segundos. Puedes pagar tú u otra persona.', style: s.cuerpo(peso: 600)))])),
      if (informo) Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [Text('Recibimos tu número ${x['operacion']}. Estamos confirmando el pago.', style: s.cuerpo(peso: 600)), TextButton(onPressed: () => setState(() { corrigiendo = true; op.text = '${x['operacion']}'; }), child: const Text('Corregir'))])
      else ...[
        Text(solo ? '¿Ya pagaste y no se confirma? Escribe el ${metodo == 'transferencia' ? 'número de operación' : 'código de seguridad'} que te salió al pagar.' : 'Cuando pagues, escribe el número de operación o el código de seguridad.', style: s.cuerpo(t: 15)), const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (partes) ...[SizedBox(width: 118, child: TextField(controller: monto, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Pagaste', prefixText: 'S/ ', isDense: true))), const SizedBox(width: 10)],
          Expanded(child: TextField(controller: op, decoration: const InputDecoration(labelText: 'Código u operación', isDense: true))),
        ]), const SizedBox(height: 10),
        TextField(controller: paga, decoration: const InputDecoration(labelText: 'Quién pagó, si fue otra persona', isDense: true)), const SizedBox(height: 12),
        FilledButton(onPressed: ocupado ? null : () {
          final m = leerMonto(monto.text);
          if (partes && (m == null || m < 1 || m > widget.falta)) return setState(() => error = m != null && m > widget.falta ? 'Solo faltan ${soles(widget.falta)}: revisa cuánto pagaste' : 'Escribe cuánto pagaste');
          _hacer(() => c.rpc('informar_pago_pedido', {'p_token': widget.token, 'p_operacion': op.text, 'p_paga': paga.text.trim(), if (partes) 'p_monto': m}));
        }, child: const Text('Ya pagué')),
      ],
      if (d.whatsapp != null) Padding(padding: const EdgeInsets.only(top: 12), child: OutlinedButton.icon(onPressed: () => c.escribir(widget.aviso()), icon: IconoWhatsapp(t: 20, color: s.texto), label: const Text('Enviar la captura por WhatsApp'))),
    ]));
  }
}

/// Pagar al instante con tarjeta (en la ventana de Culqi) o con el código de aprobación de Yape.
class PagoEnLinea extends StatefulWidget {
  const PagoEnLinea({super.key, required this.token, required this.pago, required this.total, required this.numero, required this.alPagar});
  final String token, numero;
  final Mapa pago;
  final double total;
  final Future<void> Function() alPagar;
  @override
  State<PagoEnLinea> createState() => _PagoEnLineaState();
}

class _PagoEnLineaState extends State<PagoEnLinea> {
  final celular = TextEditingController(), codigo = TextEditingController();
  bool yape = false, pagando = false;
  String? error;
  @override
  void dispose() { celular.dispose(); codigo.dispose(); super.dispose(); }

  Future<void> _pagar() async {
    final c = Alcance.de(context), k = widget.pago['culqi'] as Map, centimos = (widget.total * 100).round();
    setState(() { pagando = true; error = null; });
    try {
      final Mapa d;
      if (yape) { d = {'tipo': 'yape', 'celular': celular.text, 'codigo': codigo.text}; }
      else {
        final t = await tokenTarjeta(llave: '${k['llave']}', centimos: centimos, correo: '${k['correo'] ?? ''}', titulo: 'Pedido ${widget.numero}');
        if (t == null) { if (mounted) setState(() => pagando = false); return; }
        d = {'tipo': 'tarjeta', 'fuente': t};
      }
      await c.funcion('percha-culqi', {'accion': 'pagar', 'token': widget.token, 'centimos': centimos, ...d});
      await widget.alPagar();
    } on ErrorServidor catch (e) { error = e.mensaje; await widget.alPagar(); } catch (e) { error = '$e'.replaceFirst('Exception: ', ''); }
    if (mounted) setState(() => pagando = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context).estilo, k = widget.pago['culqi'] as Map?;
    return Container(margin: const EdgeInsets.only(top: 28), padding: const EdgeInsets.all(22), width: double.infinity, decoration: BoxDecoration(color: s.suave, borderRadius: s.radio), child: k == null ? Text('El pago en línea no está disponible ahora. Escríbenos para pagar de otra forma.', style: s.cuerpo()) : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Paga ${soles(widget.total)}', style: s.titulo('S')), const SizedBox(height: 14),
      if (k['pruebas'] == true) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Modo de pruebas: no uses una tarjeta de verdad.', style: s.cuerpo(peso: 700, color: s.primario))),
      SegmentedButton<bool>(showSelectedIcon: false, segments: const [ButtonSegment(value: false, label: Text('Tarjeta')), ButtonSegment(value: true, label: Text('Yape'))], selected: {yape}, onSelectionChanged: pagando ? null : (v) => setState(() { yape = v.first; error = null; })), const SizedBox(height: 16),
      if (yape) ...[
        Text('En tu app Yape, abre el menú y toca «Código de aprobación». Cambia cada pocos minutos.', style: s.cuerpo(t: 15)), const SizedBox(height: 12),
        TextField(controller: celular, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Celular de tu Yape')), const SizedBox(height: 12),
        TextField(controller: codigo, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Código de aprobación (6 dígitos)')), const SizedBox(height: 16),
      ] else Padding(padding: const EdgeInsets.only(bottom: 16), child: Text('Se abre la ventana segura de Culqi. La tienda no ve tu tarjeta.', style: s.cuerpo(t: 15))),
      if (error != null) Padding(padding: const EdgeInsets.only(bottom: 14), child: Semantics(liveRegion: true, child: Text(error!, style: s.cuerpo(peso: 600, color: Theme.of(context).colorScheme.error)))),
      FilledButton(onPressed: pagando ? null : _pagar, child: Text(pagando ? 'Confirmando tu pago' : 'Pagar ${soles(widget.total)}')),
    ]));
  }
}
