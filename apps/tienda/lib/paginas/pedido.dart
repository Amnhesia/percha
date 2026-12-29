import 'dart:async';

import 'package:comun/comun.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../control.dart';
import '../culqi_nulo.dart' if (dart.library.js_interop) '../culqi_web.dart';
import '../marco_web.dart';

/// Seguimiento del pedido. Se actualiza solo.
class PaginaPedido extends StatefulWidget {
  const PaginaPedido(this.token, {super.key});
  final String token;
  @override
  State<PaginaPedido> createState() => _PaginaPedidoState();
}

class _PaginaPedidoState extends State<PaginaPedido> {
  Mapa? p;
  bool cargando = true;
  String? error;
  Timer? reloj;
  final op = TextEditingController(), paga = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reloj != null) return;
    // Cada 5 segundos mientras el pago se confirma solo; si no, cada 20.
    var n = 0;
    reloj = Timer.periodic(const Duration(seconds: 5), (_) { if ((p?['automatico'] == true && p?['pagado'] != true) || ++n % 4 == 0) leer(); });
    leer();
  }

  @override
  void dispose() { reloj?.cancel(); op.dispose(); paga.dispose(); super.dispose(); }

  Future<void> leer() async {
    try {
      final r = await context.getInheritedWidgetOfExactType<Alcance>()!.notifier!.rpc('pedido_publico', {'p_token': widget.token});
      if (mounted) setState(() { p = r == null ? null : Mapa.from(r as Map); cargando = false; error = null; });
    } on ErrorServidor catch (e) {
      if (mounted) setState(() { cargando = false; if (p == null) error = e.mensaje; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), s = c.estilo, d = c.datos;
    if (d == null) return MarcoWeb(titulo: 'Tu pedido', hijo: const SizedBox());
    final x = p;
    if (x == null) return MarcoWeb(titulo: 'Tu pedido', hijo: Text(cargando ? 'Buscando tu pedido' : error ?? 'No encontramos este pedido. Revisa que el enlace esté completo.', style: s.cuerpo(t: 18)));
    final envio = x['entrega'] == 'envio', estado = '${x['estado']}', cancelado = estado == 'cancelado', pagado = x['pagado'] == true, pago = x['pago'] as Map?, metodo = '${x['metodo_pago']}';
    final pasos = [('nuevo', 'Recibido'), ('preparando', 'En preparación'), envio ? ('enviado', 'En camino') : ('listo', 'Listo para recoger'), ('entregado', 'Entregado')];
    final actual = pasos.indexWhere((e) => e.$1 == estado);
    String aviso() => redactar('pago', {'tienda': d.nombre, 'cliente': '${x['nombre']}', 'total': soles(decimal(x['total'])), 'pedido': '${x['numero']}', 'enlace': c.enlace('pedido/${widget.token}')}, propios: d.mensajes);
    return MarcoWeb(titulo: 'Pedido ${x['numero']}', mensaje: aviso, hijo: Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(cancelado ? 'Tu pedido fue cancelado' : 'Gracias, ${x['nombre']}. Pedido N.° ${x['numero']}', style: s.titulo('L', disponible: 700)), const SizedBox(height: 10),
      Text(cancelado ? 'Motivo: ${x['motivo_cancelacion']}' : 'Guarda este enlace: aquí verás cómo avanza.', style: s.cuerpo(t: 17)),
      if (!cancelado) Padding(padding: const EdgeInsets.only(top: 26), child: Column(children: [for (final (i, e) in pasos.indexed) Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(children: [
        Icon(i <= actual ? Icons.check_circle : Icons.radio_button_unchecked, color: i <= actual ? s.primario : s.linea, size: 26), const SizedBox(width: 12), Text(e.$2, style: s.cuerpo(t: 17, peso: i == actual ? 700 : 400, color: i <= actual ? null : s.tenue)),
      ]))])),
      if (!cancelado && !pagado) Padding(padding: const EdgeInsets.only(top: 18), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(x['reservado'] == true ? Icons.bookmark_added_outlined : Icons.info_outline, color: s.primario), const SizedBox(width: 10), Expanded(child: Text(x['reservado'] == true ? 'Tus prendas están guardadas${estado == 'nuevo' && x['reserva_hasta'] != null ? ' hasta el ${momento(x['reserva_hasta'])}' : ''}.' : 'El tiempo para guardar tus prendas terminó. Escríbenos antes de pagar para confirmar que siguen disponibles.', style: s.cuerpo(t: 16)))])),
      if (pago != null && metodo == 'en_linea') PagoEnLinea(token: widget.token, pago: Mapa.from(pago), total: decimal(x['total']), numero: '${x['numero']}', alPagar: leer),
      if (pago != null && metodo != 'contraentrega' && metodo != 'en_linea') Container(margin: const EdgeInsets.only(top: 28), padding: const EdgeInsets.all(22), width: double.infinity, decoration: BoxDecoration(color: s.suave, borderRadius: s.radio), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Paga ${soles(decimal(x['total']))} con ${nombresMedio[metodo]}', style: s.titulo('S')), const SizedBox(height: 8),
        Row(children: [Flexible(child: Text('${pago['destino']}', style: s.cuerpo(t: 22, peso: 700))), IconButton(tooltip: 'Copiar', onPressed: () { Clipboard.setData(ClipboardData(text: '${pago['destino']}')); avisar(context, 'Copiado'); }, icon: const Icon(Icons.copy, size: 20))]),
        if (pago['titular'] != null) Text('A nombre de ${pago['titular']}', style: s.cuerpo()),
        if (pago['qr'] != null) Padding(padding: const EdgeInsets.only(top: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 250, height: 250, padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)), child: Image.network(Archivos.url('${pago['qr']}'), fit: BoxFit.contain, semanticLabel: 'QR para pagar con ${nombresMedio[metodo]}', errorBuilder: (_, _, _) => const Center(child: Text('El QR no cargó. Paga con el número de arriba.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF333333)))))), const SizedBox(height: 8),
          Text('En el mismo celular: guarda el QR, abre tu app, toca escanear y elige la imagen de tu galería.', style: s.cuerpo(t: 15, color: s.tenue)),
          TextButton.icon(onPressed: () => c.abrir(Uri.parse(Archivos.url('${pago['qr']}'))), icon: const Icon(Icons.download_outlined, size: 20), label: const Text('Abrir el QR para guardarlo')),
        ])),
        const SizedBox(height: 16),
        if (x['automatico'] == true) Padding(padding: const EdgeInsets.only(bottom: 14), child: Row(children: [SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: s.primario)), const SizedBox(width: 12), Expanded(child: Text('Paga el monto exacto y se confirma solo en unos segundos. Puedes pagar tú u otra persona.', style: s.cuerpo(peso: 600)))])),
        if ('${x['operacion'] ?? ''}'.isNotEmpty) Text('Recibimos tu número ${x['operacion']}. Estamos confirmando el pago.', style: s.cuerpo(peso: 600))
        else ...[
          Text(x['automatico'] == true ? '¿Ya pagaste y no se confirma? Escribe el código de seguridad que te salió al pagar.' : 'Cuando pagues, escribe el número de operación o el código de seguridad.', style: s.cuerpo(t: 15)), const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: TextField(controller: op, decoration: const InputDecoration(labelText: 'Código o número de operación', isDense: true))), const SizedBox(width: 10), FilledButton(onPressed: () async {
            try { await c.rpc('informar_pago_pedido', {'p_token': widget.token, 'p_operacion': op.text, 'p_paga': paga.text.trim()}); await leer(); } on ErrorServidor catch (e) { if (context.mounted) avisar(context, e.mensaje); }
          }, child: const Text('Ya pagué'))]), const SizedBox(height: 10),
          TextField(controller: paga, decoration: const InputDecoration(labelText: 'Nombre de quien pagó, si fue otra persona', isDense: true)),
        ],
        if (d.whatsapp != null) Padding(padding: const EdgeInsets.only(top: 12), child: OutlinedButton.icon(onPressed: () => c.escribir(aviso()), icon: IconoWhatsapp(t: 20, color: s.texto), label: const Text('Enviar la captura por WhatsApp'))),
      ])),
      if (pagado) Padding(padding: const EdgeInsets.only(top: 24), child: Row(children: [Icon(Icons.verified_outlined, color: s.primario), const SizedBox(width: 10), Expanded(child: Text('Pago confirmado', style: s.cuerpo(peso: 700))), if (x['comprobante_token'] != null) OutlinedButton(onPressed: () => context.go('/cpe/${x['comprobante_token']}'), child: const Text('Ver comprobante'))])),
      const SizedBox(height: 30),
      for (final i in listaDe(x['items'])) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Text('${i['cantidad']} × ${i['descripcion']}, talla ${i['talla']}, ${'${i['color']}'.toLowerCase()}', style: s.cuerpo())), Text(soles(decimal(i['total'])), style: s.cuerpo(peso: 600))])),
      if (decimal(x['costo_envio']) > 0) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [Expanded(child: Text('Envío, ${x['zona']}', style: s.cuerpo())), Text(soles(decimal(x['costo_envio'])), style: s.cuerpo(peso: 600))])),
      const Divider(height: 22), Row(children: [Expanded(child: Text('Total', style: s.cuerpo(t: 18, peso: 700))), Text(soles(decimal(x['total'])), style: s.cuerpo(t: 20, peso: 700))]),
      const SizedBox(height: 18),
      Text(envio ? 'Lo enviamos a ${x['direccion']}, ${x['distrito']}.' : 'Lo recoges en ${d.direccionCompleta}. ${d.web['horario'] ?? ''}', style: s.cuerpo(color: s.tenue)),
    ]))));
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
    final c = Alcance.de(context), k = widget.pago['culqi'] as Map;
    setState(() { pagando = true; error = null; });
    try {
      final Mapa d;
      if (yape) { d = {'tipo': 'yape', 'celular': celular.text, 'codigo': codigo.text}; }
      else {
        final t = await tokenTarjeta(llave: '${k['llave']}', centimos: (widget.total * 100).round(), correo: '${k['correo'] ?? ''}', titulo: 'Pedido ${widget.numero}');
        if (t == null) { if (mounted) setState(() => pagando = false); return; }
        d = {'tipo': 'tarjeta', 'fuente': t};
      }
      await c.funcion('percha-culqi', {'accion': 'pagar', 'token': widget.token, ...d});
      await widget.alPagar();
    } on ErrorServidor catch (e) { error = e.mensaje; } catch (e) { error = '$e'.replaceFirst('Exception: ', ''); }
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
