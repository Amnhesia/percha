/// Pedidos que llegan de la web: confirmar el pago, preparar, avisar por WhatsApp y entregar.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/cliente.dart';
import '../piezas/comunes.dart';
import '../piezas/emision.dart';
import '../sesion.dart';
import '../tema.dart';
import 'vender.dart' show cobrar;
import 'ventas.dart' show verComprobante;

class PantallaPedidos extends StatefulWidget {
  const PantallaPedidos({super.key});
  @override
  State<PantallaPedidos> createState() => _PantallaPedidosState();
}

class _PantallaPedidosState extends State<PantallaPedidos> {
  String ver = 'curso';
  int vuelta = 0;
  void _otra() { if (mounted) setState(() => vuelta++); }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Pantalla(titulo: 'Pedidos de la web', nota: 'Los nuevos aparecen solos y suenan.', hijos: [
      Opciones(ver, const {'curso': 'En curso', 'entregado': 'Entregados', 'cancelado': 'Cancelados'}, (v) => setState(() { ver = v; vuelta++; })), const SizedBox(height: 16),
      Leer<List<Mapa>>(vuelta: '$vuelta/${s.vueltaPedidos}', que: (s) => s.s.leer('pedidos', campos: '*,pedido_items(*),reservas(cantidad)', iguales: {'tienda_id': s.id, if (ver != 'curso') 'estado': ver}, filtros: [if (ver == 'curso') ('estado', 'in', '(nuevo,preparando,listo,enviado)')], orden: 'created_at', desc: ver != 'curso', limite: 200), ver: (_, l, _) {
        if (l.isEmpty) return Hoja(hijo: Vacio(silueta: 'vestido', texto: ver != 'curso' ? 'Aquí no hay pedidos todavía.' : (s.enLinea ? 'No hay pedidos en curso. Comparte el enlace de tu web para recibir el primero.' : 'Cuando publiques tu web, los pedidos llegarán aquí.'), accion: s.enLinea && ver == 'curso' ? OutlinedButton.icon(onPressed: () => copiar(context, s.enlaceWeb(), 'Enlace copiado'), icon: const Icon(Icons.copy, size: 19), label: const Text('Copiar el enlace de mi web')) : null));
        const orden = ['nuevo', 'preparando', 'listo', 'enviado', 'entregado', 'cancelado'];
        final x = [...l]; if (ver == 'curso') x.sort((a, b) => orden.indexOf('${a['estado']}').compareTo(orden.indexOf('${b['estado']}')));
        return Campos([for (final p in x) _Pedido(p, _otra, key: ValueKey(p['id']))], minimo: 380, separa: 16);
      }),
    ]);
  }
}

/// Si las prendas siguen guardadas para este pedido, y hasta cuándo.
class _Reserva extends StatelessWidget {
  const _Reserva(this.p);
  final Mapa p;
  @override
  Widget build(BuildContext context) {
    final guardado = listaDe(p['reservas']).isNotEmpty, hasta = p['reserva_hasta'], limite = p['estado'] == 'nuevo' && hasta != null;
    return Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [
      Icon(guardado ? Icons.bookmark_added_outlined : Icons.bookmark_remove_outlined, size: 19, color: guardado ? Tinte.bien : Tinte.alerta), const SizedBox(width: 7),
      Expanded(child: Text(guardado ? 'Prendas guardadas${limite ? ' hasta ${momento(hasta)}' : ' para este pedido'}' : 'La reserva venció: las prendas volvieron a la venta', style: TextStyle(fontSize: 14, color: guardado ? Tinte.tenue : Tinte.alerta))),
    ]));
  }
}

class _Pedido extends StatelessWidget {
  const _Pedido(this.p, this.otra, {super.key});
  final Mapa p;
  final VoidCallback otra;

  /// A una persona se le saluda por su nombre; a una empresa, por el completo.
  String get _saludo => p['tipo_doc'] == '6' ? '${p['nombre']}' : '${p['nombre']}'.split(' ').first;
  Map<String, String?> _datos(Sesion s) => {'cliente': _saludo, 'pedido': '${p['numero']}', 'total': soles(decimal(p['total'])), 'enlace': s.enlaceWeb('pedido/${p['token']}'), 'direccion': s.datosWeb().direccionCompleta, 'horario': s.web['horario'] as String?};
  Future<void> _wa(BuildContext c, String clave, String titulo) { final s = Alcance.leer(c); return mandarWhatsapp(c, titulo: titulo, celular: '${p['telefono']}', mensaje: s.redactarWa(clave, _datos(s))); }

  Future<void> _mover(BuildContext c, String estado, {String? motivo}) async {
    final s = Alcance.leer(c);
    if (!await intentar(c, () => s.s.rpc('mover_pedido', {'p_id': p['id'], 'p_estado': estado, 'p_motivo': motivo}))) return;
    s.contarPedidos().ignore();
    if (!c.mounted) return;
    final clave = const {'listo': 'pedido_listo', 'enviado': 'pedido_enviado', 'entregado': 'pedido_entregado'}[estado];
    if (clave != null) await _wa(c, clave, 'Avisar a $_saludo');
    otra();
  }

  /// Confirma el pago: emite boleta o factura con lo que se pidió.
  Future<void> _cobrar(BuildContext c) async {
    final s = Alcance.leer(c);
    var tipo = s.personal ? 'NV' : '${p['tipo_doc']}' == '6' ? '01' : '03';
    var cliente = <String, dynamic>{'tipo_doc': '${p['tipo_doc']}', 'num_doc': p['num_doc'] == '-' ? '' : p['num_doc'], 'nombre': p['nombre'], 'telefono': p['telefono'], 'correo': p['correo']};
    final sigue = await abrirPanel<bool>(c, titulo: 'Comprobante del pedido ${p['numero']}', ancho: 480, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (p['pago_at'] != null) Aviso('El pago ya llegó${p['pago_de'] == null ? '' : ', de ${p['pago_de']}'}.', clase: 'bien') else if ('${p['operacion'] ?? ''}'.isNotEmpty) Aviso('El cliente informó la operación ${p['operacion']} por ${nombresMedio[p['metodo_pago']]}. Revisa que el dinero haya llegado.', clase: 'info') else if (p['metodo_pago'] != 'contraentrega') Aviso('El cliente eligió ${nombresMedio[p['metodo_pago']]} y todavía no informa su operación.'), const SizedBox(height: 14),
      if (s.personal) const Text('Nota de venta', style: TextStyle(fontWeight: FontWeight.w600)) else Opciones(tipo, const {'03': 'Boleta', '01': 'Factura', 'NV': 'Nota de venta'}, (t) => pintar(() => tipo = t)), const SizedBox(height: 14),
      CamposCliente(inicial: cliente, buscarAlAbrir: true, soloRuc: tipo == '01', alCambiar: (x) => cliente = {...x, 'telefono': p['telefono'], 'correo': '${x['correo'] ?? ''}'.isEmpty ? p['correo'] : x['correo'], if ('${x['tipo_doc']}' == '0') 'nombre': p['nombre']}), const SizedBox(height: 18),
      FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('Continuar, ${soles(decimal(p['total']))}')),
    ])));
    if (sigue != true || !c.mounted) return;
    final medio = const {'contraentrega': 'efectivo', 'en_linea': 'tarjeta'}[p['metodo_pago']] ?? '${p['metodo_pago']}';
    final r = await cobrar(c, total: decimal(p['total']), si: 'Confirmar pago y emitir', credito: s.vendeAlCredito && '${cliente['tipo_doc']}' != '0', medio: medio, alCobrar: (pagos) async => Mapa.from(await s.s.rpc('cobrar_pedido', {'p_id': p['id'], 'p_datos': {'tipo': tipo, 'cliente': cliente}, 'p_pagos': [for (final x in pagos) {...x, if ('${x['referencia']}'.isEmpty && p['operacion'] != null) 'referencia': p['operacion']}]}) as Map));
    if (r == null || !c.mounted) return;
    s.refrescarPrendas().ignore();
    s.contarPedidos().ignore();
    await mostrarEmitido(c, r.$1, vuelto: r.$2, celular: '${p['telefono']}', titulo: 'Pago confirmado');
    if (c.mounted) await _wa(c, 'pedido_confirmado', 'Confirmar el pago al cliente');
    otra();
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.leer(context), estado = '${p['estado']}', pagado = p['comprobante_id'] != null, envio = p['entrega'] == 'envio', cerrado = estado == 'entregado' || estado == 'cancelado';
    final direccion = [p['direccion'], p['distrito']].whereType<String>().where((x) => x.isNotEmpty).join(', ');
    return Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: Text('Pedido ${p['numero']}', style: titular(20))), Estado(nombresPedido[estado]!, estado)]), const SizedBox(height: 2),
      Text(momento(p['created_at']), style: const TextStyle(color: Tinte.tenue, fontSize: 14)), const SizedBox(height: 12),
      Dos('${p['nombre']}', '${p['telefono']}${p['num_doc'] == '-' ? '' : ', ${nombresDocumento[p['tipo_doc']]} ${p['num_doc']}'}'), const SizedBox(height: 10),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(envio ? Icons.local_shipping_outlined : Icons.storefront_outlined, size: 20, color: Tinte.tenue), const SizedBox(width: 8), Expanded(child: Text(envio ? '${p['zona']}: $direccion${'${p['referencia'] ?? ''}'.isEmpty ? '' : ' (${p['referencia']})'}' : 'Recoge en la tienda'))]), const Divider(height: 24),
      for (final i in listaDe(p['pedido_items'])) Renglon('${i['cantidad']} × ${i['descripcion']}, talla ${i['talla']} ${'${i['color']}'.toLowerCase()}', soles(decimal(i['total']))),
      if (envio) Renglon('Envío', decimal(p['costo_envio']) == 0 ? 'Gratis' : soles(decimal(p['costo_envio']))), if (decimal(p['descuento']) > 0) Renglon([if (p['promocion'] != null) '${p['promocion']}', if (p['cupon'] != null) 'Cupón ${p['cupon']}'].join(' y '), 'Incluye −${soles(decimal(p['descuento']))}'), Renglon('Total', soles(decimal(p['total'])), fuerte: true),
      if (!pagado && !cerrado) _Reserva(p),
      if (p['pago_at'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Aviso('Pago recibido el ${momento(p['pago_at'])}${p['pago_de'] == null ? '' : ', de ${p['pago_de']}'}.${pagado || p['pago_aviso'] == null ? '' : ' ${p['pago_aviso']}.'}', clase: pagado ? 'bien' : 'alerta')),
      if ('${p['nota'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Nota: ${p['nota']}', style: const TextStyle(color: Tinte.tenue))), const SizedBox(height: 10),
      if (pagado) Aviso('Pagado con comprobante emitido.', clase: 'bien', accion: TextButton(onPressed: () => verComprobante(context, p['comprobante_id'] as String), child: const Text('Ver')))
      else if (estado == 'cancelado') Aviso('Cancelado: ${p['motivo_cancelacion'] ?? ''}', clase: 'mal')
      else if (p['pago_at'] == null) Aviso('${p['metodo_pago'] == 'contraentrega' ? 'Paga al recibir' : 'Paga con ${nombresMedio[p['metodo_pago']]}'}. ${'${p['operacion'] ?? ''}'.isEmpty ? (p['metodo_pago'] == 'contraentrega' ? '' : 'Aún no informa su pago.') : 'Informó la operación ${p['operacion']}.'}', clase: '${p['operacion'] ?? ''}'.isEmpty ? 'alerta' : 'info'),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (s.activa && !cerrado) ...[
          if (!pagado) FilledButton(onPressed: () => _cobrar(context), child: Text(p['pago_at'] == null ? 'Confirmar pago' : 'Emitir comprobante')),
          if (estado == 'nuevo' && !pagado) OutlinedButton(onPressed: () => _mover(context, 'preparando'), child: const Text('Preparar')),
          if (const ['nuevo', 'preparando'].contains(estado)) OutlinedButton(onPressed: () => _mover(context, envio ? 'enviado' : 'listo'), child: Text(envio ? 'Ya salió' : 'Está listo')),
          if (pagado) FilledButton(onPressed: () => _mover(context, 'entregado'), child: const Text('Entregado')),
        ],
        OutlinedButton.icon(onPressed: () => !pagado && !cerrado ? _wa(context, 'pedido_pendiente', 'Escribir al cliente') : _wa(context, const {'listo': 'pedido_listo', 'enviado': 'pedido_enviado', 'entregado': 'pedido_entregado'}[estado] ?? 'pedido_confirmado', 'Escribir al cliente'), icon: const IconoWhatsapp(t: 19, color: Color(0xFF1B7F4B)), label: const Text('WhatsApp')),
        if (envio && !cerrado) OutlinedButton(onPressed: () => s.abrir(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent('$direccion, Perú')}')), child: const Text('Mapa')),
        if (s.activa && !pagado && !cerrado) TextButton(style: TextButton.styleFrom(foregroundColor: Tinte.mal), onPressed: () async { final m = await pedirTexto(context, titulo: '¿Cancelar el pedido ${p['numero']}?', etiqueta: 'Motivo', si: 'Cancelar pedido', ayuda: 'El cliente lo verá en el seguimiento.', peligro: true); if (m != null && context.mounted) await _mover(context, 'cancelado', motivo: m); }, child: const Text('Cancelar')),
      ]),
    ]));
  }
}
