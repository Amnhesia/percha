/// Pedidos que llegan de la web: confirmar el pago, preparar, avisar por WhatsApp y entregar.
library;

import 'package:comun/comun.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/cliente.dart';
import '../piezas/comunes.dart';
import '../piezas/emision.dart';
import '../sesion.dart';
import '../tema.dart';
import 'pagos.dart' show enContacto;
import 'vender.dart' show cobrar;
import 'ventas.dart' show verComprobante;

class PantallaPedidos extends StatefulWidget {
  const PantallaPedidos({super.key});
  @override
  State<PantallaPedidos> createState() => _PantallaPedidosState();
}

class _PantallaPedidosState extends State<PantallaPedidos> {
  String ver = 'curso';
  int vuelta = 0, cantidad = 50, avisos = 20;
  void _otra() { if (mounted) setState(() => vuelta++); }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Pantalla(titulo: 'Pedidos de la web', nota: 'Los nuevos aparecen solos y suenan.', hijos: [
      Opciones(ver, const {'curso': 'En curso', 'entregado': 'Entregados', 'cancelado': 'Cancelados'}, (v) => setState(() { ver = v; cantidad = 50; avisos = 20; vuelta++; })), const SizedBox(height: 16),
      Leer<(List<Mapa>, List<Mapa>)>(vuelta: '$vuelta/${s.vueltaPedidos}', que: (s) async { final r = await Future.wait([s.s.leer('pedidos', campos: '*,pedido_items(*),reservas(cantidad),pedido_pagos(*)', iguales: {'tienda_id': s.id, if (ver != 'curso') 'estado': ver}, filtros: [if (ver == 'curso') ('estado', 'in', '(nuevo,preparando,listo,enviado)')], orden: 'created_at', desc: ver != 'curso', limite: cantidad + 1),
        if (ver == 'curso' && s.web['shalom'] == true) s.s.leer('avisos_envio', campos: 'id,texto,lectura,recibido_at,pedido_id', iguales: {'tienda_id': s.id, 'estado': 'por_reconocer'}, orden: 'recibido_at', desc: true, limite: avisos + 1)]); return (r[0], r.length > 1 ? r[1] : <Mapa>[]); }, ver: (_, d, _) {
        final l = d.$1.take(cantidad).toList(), mas = d.$1.length > cantidad;
        if (l.isEmpty && d.$2.isEmpty) return Hoja(hijo: Vacio(silueta: 'vestido', texto: ver != 'curso' ? 'Aquí no hay pedidos todavía.' : (s.enLinea ? 'No hay pedidos en curso. Comparte el enlace de tu web para recibir el primero.' : 'Cuando publiques tu web, los pedidos llegarán aquí.'), accion: s.enLinea && ver == 'curso' ? OutlinedButton.icon(onPressed: () => copiar(context, s.enlaceWeb(), 'Enlace copiado'), icon: const Icon(Icons.copy, size: 19), label: const Text('Copiar el enlace de mi web')) : null));
        const orden = ['nuevo', 'preparando', 'listo', 'enviado', 'entregado', 'cancelado'];
        final x = [...l]; if (ver == 'curso') x.sort((a, b) => orden.indexOf('${a['estado']}').compareTo(orden.indexOf('${b['estado']}')));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (ver == 'curso' && s.web['shalom'] == true && (mas || l.any((p) => p['courier'] == 'shalom' && p['estado'] == 'enviado')))
            Leer<List<Mapa>>(vuelta: '$vuelta/${s.vueltaPedidos}', que: (s) => s.s.leer('telefonos_pago',
              campos: 'shalom_at', iguales: {'tienda_id': s.id, 'activo': true}), ver: (_, celulares, _) {
              final contactos = celulares.map((f) => f['shalom_at']).nonNulls;
              if (contactos.isEmpty || contactos.any(enContacto)) return const SizedBox.shrink();
              return const Padding(padding: EdgeInsets.only(bottom: 16), child: Aviso(
                'Hace más de 45 minutos que Percha Cobros no confirma la lectura de Shalom. Revisa la conexión y los permisos del celular. Puedes marcar la llegada a mano.'));
            }),
          if (d.$2.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 16), child: _AvisosShalom(d.$2.take(avisos).toList(), l, _otra, mas)),
          if (d.$2.length > avisos) OutlinedButton(onPressed: () => setState(() { avisos += 20; vuelta++; }), child: const Text('Ver más avisos de Shalom')),
          if (x.isNotEmpty) Campos([for (final p in x) _Pedido(p, _otra, key: ValueKey(p['id']))], minimo: 380, separa: 16),
          if (mas) Padding(padding: const EdgeInsets.only(top: 16), child: OutlinedButton(
            onPressed: () => setState(() { cantidad += 50; vuelta++; }), child: const Text('Ver más pedidos'))),
        ]);
      }),
    ]);
  }
}

/// Lo que avisó Shalom y no se supo de qué pedido era: se elige con un toque.
class _AvisosShalom extends StatelessWidget {
  const _AvisosShalom(this.avisos, this.pedidos, this.otra, this.hayMas);
  final bool hayMas;
  final List<Mapa> avisos, pedidos;
  final VoidCallback otra;

  Future<void> _elegir(BuildContext c, Mapa a) async {
    final s = Alcance.leer(c);
    // Si hay más páginas, basta con los datos de los envíos abiertos para elegir.
    var candidatos = pedidos;
    if (hayMas) {
      final ok = await intentar(c, () async {
        candidatos = await s.s.leer('pedidos', campos: 'id,numero,nombre,courier,estado,envio_orden,envio_at,agencia',
          iguales: {'tienda_id': s.id, 'courier': 'shalom', 'estado': 'enviado'}, orden: 'envio_at', desc: true);
      });
      if (!ok || !c.mounted) return;
    }
    var filtro = '';
    final van = [for (final p in candidatos) if (p['courier'] == 'shalom' && p['estado'] == 'enviado' && p['envio_at'] != null) p]..sort((x, y) => (x['id'] == a['pedido_id'] ? 0 : 1) - (y['id'] == a['pedido_id'] ? 0 : 1));
    var dice = a['lectura'] == 'registrado' ? 'en_camino' : a['lectura'] as String?;
    final hecho = await abrirPanel<bool>(c, titulo: '¿De qué pedido es este aviso?', ancho: 500, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('«${a['texto']}»'), const SizedBox(height: 18), const Text('Qué dice', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8),
      Opciones<String?>(dice, const {'en_camino': 'Va en camino', 'llego': 'Llegó a la agencia', 'entregado': 'Ya se entregó', 'problema': 'Hay un problema'}, (v) => pintar(() => dice = v)), const SizedBox(height: 18),
      Text(van.isEmpty ? 'No tienes pedidos enviados por Shalom.' : 'Toca el pedido', style: const TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8),
      if (van.length > 10) Padding(padding: const EdgeInsets.only(bottom: 12), child: TextField(
        decoration: const InputDecoration(labelText: 'Buscar por orden, pedido o nombre', prefixIcon: Icon(Icons.search)),
        onChanged: (v) => pintar(() => filtro = v.trim().toLowerCase()))),
      for (final p in van) if ('${p['envio_orden']} ${p['numero']} ${p['nombre']}'.toLowerCase().contains(filtro)) Padding(padding: const EdgeInsets.only(bottom: 10), child: OutlinedButton(style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.all(14)), onPressed: () async {
        if (dice == null) return avisar(c, 'Elige primero qué dice el aviso.', mal: true);
        if (await intentar(c, () => s.s.rpc('resolver_aviso', {'p_id': a['id'], 'p_pedido': p['id'], 'p_lectura': dice})) && c.mounted) Navigator.pop(c, true);
      }, child: Dos('Pedido ${p['numero']}, ${p['nombre']}', 'Orden ${p['envio_orden']}, agencia ${(p['agencia'] as Map?)?['nombre'] ?? ''}. Enviado el ${momento(p['envio_at'])}'))),
    ])));
    if (hecho == true && c.mounted) { avisar(c, 'Pedido actualizado'); otra(); }
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.leer(context);
    return Hoja(titulo: 'Avisos de Shalom por reconocer', nota: 'Llegaron a tu celular y no se sabe de qué pedido son. Se borran solos en 7 días.', relleno: 0, hijo: Padding(padding: const EdgeInsets.only(top: 10), child: Column(children: [
      for (final a in avisos) Fila(celdas: [Dos('${a['texto']}', momento(a['recibido_at'])), Wrap(spacing: 8, runSpacing: 4, children: [
        FilledButton(onPressed: s.activa ? () => _elegir(context, a) : null, child: const Text('Elegir pedido')), TextButton(onPressed: () async { if (await intentar(context, () => s.s.rpc('resolver_aviso', {'p_id': a['id']}), listo: 'Aviso descartado')) otra(); }, child: const Text('Descartar')),
      ])]),
    ])));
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

/// Lo recibido: cuánto va, quién pagó cada parte y su código de seguridad.
class _Pagos extends StatelessWidget {
  const _Pagos(this.p, {required this.abonado, required this.falta, this.alQuitar});
  final Mapa p;
  final double abonado, falta;
  final void Function(Mapa)? alQuitar;
  @override
  Widget build(BuildContext context) {
    final l = [for (final g in listaDe(p['pedido_pagos'])) if (g['con_comprobante'] == null || g['con_comprobante'] == p['comprobante_id']) g]..sort((a, b) => '${a['cuando']}'.compareTo('${b['cuando']}'));
    final completo = p['pago_at'] != null || p['comprobante_id'] != null;
    if (l.isEmpty && p['pago_at'] == null) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!completo) ...[
        Text('Pagó ${soles(abonado)} de ${soles(decimal(p['total']))}. Faltan ${soles(falta)}.', style: const TextStyle(fontWeight: FontWeight.w700)), const SizedBox(height: 7),
        ClipRRect(borderRadius: BorderRadius.circular(5), child: LinearProgressIndicator(value: decimal(p['total']) <= 0 ? 0 : (abonado / decimal(p['total'])).clamp(0, 1), minHeight: 8, semanticsLabel: 'Parte pagada')),
      ] else Text(p['pago_at'] == null ? 'Pago' : 'Pago completo, ${momento(p['pago_at'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
      for (final g in l) Row(children: [
        Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Dos('${soles(decimal(g['monto']))} con ${nombresMedio[g['medio']] ?? g['medio']}${'${g['nombre'] ?? ''}'.isEmpty ? '' : ', de ${g['nombre']}'}', [momento(g['cuando']), if ('${g['codigo'] ?? ''}'.isNotEmpty) '${g['medio'] == 'yape' || g['medio'] == 'plin' ? 'código' : 'operación'} ${g['codigo']}'].join(', ')))),
        if (alQuitar != null && g['cargo_id'] == null) IconButton(tooltip: 'Quitar este pago', onPressed: () => alQuitar!(g), icon: const Icon(Icons.close, size: 19)),
      ]),
      if (p['comprobante_id'] == null && p['pago_aviso'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Aviso('${p['pago_aviso']}.')),
    ]));
  }
}

class _Pedido extends StatelessWidget {
  const _Pedido(this.p, this.otra, {super.key});
  final Mapa p;
  final VoidCallback otra;

  /// A una persona se le saluda por su nombre; a una empresa, por el completo.
  String get _saludo => p['tipo_doc'] == '6' ? '${p['nombre']}' : '${p['nombre']}'.split(' ').first;
  double get _abonado => decimal(p['pagado']);
  double get _falta => redondear(decimal(p['total']) - _abonado);
  Map<String, String?> _datos(Sesion s) => {'cliente': _saludo, 'pedido': '${p['numero']}', 'total': soles(decimal(p['total'])), 'pagado': soles(_abonado), 'saldo': soles(_falta), 'enlace': s.enlaceWeb('pedido/${p['token']}'), 'direccion': s.datosWeb().direccionCompleta, 'horario': s.web['horario'] as String?};
  Future<void> _wa(BuildContext c, String clave, String titulo) { final s = Alcance.leer(c); return mandarWhatsapp(c, titulo: titulo, celular: '${p['telefono']}', mensaje: s.redactarWa(clave, _datos(s))); }

  // ---------- Shalom ----------
  bool get _shalom => p['courier'] == 'shalom';
  Mapa get _agencia => Mapa.from(p['agencia'] as Map? ?? const {});
  String get _lugar => {for (final k in ['distrito', 'provincia', 'departamento']) if ('${_agencia[k] ?? ''}'.isNotEmpty) '${_agencia[k]}'}.join(', ');
  bool get _pagado => p['comprobante_id'] != null || p['pago_at'] != null;

  /// Lo último que informó el rastreo automático.
  String? get _rastreo {
    final u = listaDe(p['envio_eventos']).firstOrNull;
    if (p['envio_rastreo'] == 'registrado') return 'Rastreo automático activado, todavía sin movimientos.';
    return u == null ? null : 'Shalom: ${[u['texto'], if ('${u['lugar'] ?? ''}'.isNotEmpty) u['lugar'], if (u['cuando'] != null) momento(u['cuando'])].join(', ')}';
  }

  /// Cuándo debería llegar, y si ya se pasó. Sin una fecha estimada, se avisa a los 5 días.
  String? get _llegada => p['estado'] != 'enviado' || p['envio_llego_at'] != null || entreDias(p['envio_desde'], p['envio_hasta']).isEmpty ? null : 'Debería llegar ${entreDias(p['envio_desde'], p['envio_hasta'])}.';
  bool get _demora => p['estado'] == 'enviado' && p['envio_at'] != null && p['envio_llego_at'] == null && p['envio_aviso'] == null && (p['envio_hasta'] != null ? yaPaso(p['envio_hasta']) : DateTime.now().difference(DateTime.parse('${p['envio_at']}')).inDays >= 5);

  /// Lo que pide el formulario de Shalom, listo para pegar.
  String get _paraShalom => [
    'Agencia: ${_agencia['nombre']}${_lugar.isEmpty ? '' : ' ($_lugar)'}', if ('${_agencia['direccion'] ?? ''}'.isNotEmpty) 'Dirección: ${_agencia['direccion']}', 'Recoge: ${p['recibe_nombre']}', 'Documento: ${p['recibe_doc']}', 'Celular: ${p['telefono']}',
    'Paga el envío: ${p['flete_destino'] == true ? 'quien recoge' : 'la tienda'}', 'Contenido: ropa, ${listaDe(p['pedido_items']).fold(0, (a, i) => a + entero(i['cantidad']))} prendas',
  ].join('\n');

  Future<void> _waShalom(BuildContext c, Mapa e, {required bool llego}) {
    final s = Alcance.leer(c);
    return mandarWhatsapp(c, titulo: llego ? 'Avisar que ya llegó' : 'Avisar a $_saludo', celular: '${p['telefono']}', mensaje: s.redactarWa(llego ? 'shalom_llego' : 'shalom_enviado', {..._datos(s), 'agencia': '${_agencia['nombre']}${_lugar.isEmpty ? '' : ', $_lugar'}', 'direccion': _agencia['direccion'] as String?,
      'orden': '${e['envio_orden']}', 'codigo': '${e['envio_codigo']}', 'clave': _pagado ? e['envio_clave'] as String? : null, 'saldo': _pagado ? null : soles(_falta)}));
  }

  /// Se anota lo que dice el ticket de Shalom. También sirve para corregirlo.
  Future<void> _enviarShalom(BuildContext c) async {
    final s = Alcance.leer(c), primera = p['envio_at'] == null, orden = TextEditingController(text: '${p['envio_orden'] ?? ''}'), codigo = TextEditingController(text: '${p['envio_codigo'] ?? ''}'), clave = TextEditingController(text: '${p['envio_clave'] ?? ''}');
    final hecho = await abrirPanel<bool>(c, titulo: 'Envío por Shalom del pedido ${p['numero']}', ancho: 480, cuerpo: (_) => Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Registra el paquete en Shalom y escribe aquí lo que sale en tu ticket.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(onPressed: () { Clipboard.setData(ClipboardData(text: _paraShalom)); avisar(c, 'Datos copiados'); }, icon: const Icon(Icons.copy, size: 18), label: const Text('Copiar datos')),
        OutlinedButton.icon(onPressed: () => s.abrir(Uri.parse('https://pro.shalom.pe/')), icon: const Icon(Icons.open_in_new, size: 18), label: const Text('Abrir Shalom Pro')),
      ]), const SizedBox(height: 16),
      CampoTexto('N.° de orden', orden, teclado: TextInputType.number, max: 12, formatos: soloDigitos, foco: true), const SizedBox(height: 14),
      CampoTexto('Código de orden', codigo, max: 8, pista: 'C7P9'), const SizedBox(height: 14),
      CampoTexto('Clave de recojo', clave, teclado: TextInputType.number, max: 4, formatos: soloDigitos, ayuda: 'Los 4 dígitos que creaste en Shalom. ${_pagado ? 'El cliente la verá en su pedido.' : 'El cliente la verá cuando complete su pago.'}'), const SizedBox(height: 18),
      BotonEspera(primera ? 'Marcar como enviado' : 'Guardar', alTocar: () async {
        if (clave.text.isEmpty && primera && !await confirmar(c, titulo: '¿Seguir sin la clave de recojo?', texto: 'Sin ella tu cliente no puede recoger. Tendrás que dársela tú.', si: 'Seguir sin clave')) return;
        if (!c.mounted) return;
        if (await intentar(c, () => s.s.rpc('registrar_envio', {'p_id': p['id'], 'p_orden': orden.text, 'p_codigo': codigo.text, 'p_clave': clave.text})) && c.mounted) Navigator.pop(c, true);
      }),
    ])));
    if (hecho != true || !c.mounted) return;
    s.contarPedidos().ignore();
    s.s.funcion('rastreo', {'accion': 'revisar', 'tienda_id': s.id}).ignore();          // si tiene rastreo automático, empieza ya
    if (primera) { await _waShalom(c, {'envio_orden': orden.text, 'envio_codigo': codigo.text.toUpperCase()}, llego: false); } else { avisar(c, 'Envío corregido'); }
    otra();
  }

  Future<void> _llego(BuildContext c) async {
    if (!await intentar(c, () => Alcance.leer(c).s.rpc('envio_llego', {'p_id': p['id']})) || !c.mounted) return;
    await _waShalom(c, p, llego: true);
    otra();
  }

  Future<void> _mover(BuildContext c, String estado, {String? motivo}) async {
    final s = Alcance.leer(c);
    if (!await intentar(c, () => s.s.rpc('mover_pedido', {'p_id': p['id'], 'p_estado': estado, 'p_motivo': motivo}))) return;
    s.contarPedidos().ignore();
    if (!c.mounted) return;
    final clave = const {'listo': 'pedido_listo', 'enviado': 'pedido_enviado', 'entregado': 'pedido_entregado'}[estado];
    if (clave != null) await _wa(c, clave, 'Avisar a $_saludo');
    otra();
  }

  /// Una parte que llegó por otro lado: efectivo, transferencia, o un Yape que el celular no avisó.
  Future<void> _parte(BuildContext c, {bool completo = false}) async {
    final s = Alcance.leer(c), monto = TextEditingController(), ref = TextEditingController(text: '${p['operacion'] ?? ''}');
    var medio = const {'contraentrega': 'efectivo', 'en_linea': 'tarjeta'}[p['metodo_pago']] ?? '${p['metodo_pago']}';
    if (p['parte'] != null) monto.text = numero2(decimal(p['parte']));
    if (completo) monto.text = numero2(_falta);
    Mapa? comp;
    final hecho = await abrirPanel<bool>(c, titulo: 'Anotar un pago del pedido ${p['numero']}', ancho: 460, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Faltan ${soles(_falta)} de ${soles(decimal(p['total']))}. ${s.web['emision_automatica'] == false ? 'Al completar el pago, podrás emitir el comprobante desde el pedido.' : 'El comprobante sale solo cuando se complete.'}', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
      CampoTexto('Cuánto pagó', monto, foco: true, prefijo: 'S/ ', teclado: const TextInputType.numberWithOptions(decimal: true)), const SizedBox(height: 14),
      Opciones(medio, {for (final m in const ['efectivo', 'yape', 'plin', 'transferencia', 'tarjeta']) m: nombresMedio[m]!}, (m) => pintar(() => medio = m)), const SizedBox(height: 14),
      if (medio != 'efectivo') Padding(padding: const EdgeInsets.only(bottom: 14), child: CampoTexto(medio == 'yape' || medio == 'plin' ? 'Código de seguridad' : 'Número de operación', ref, max: 40, ayuda: 'El cliente lo verá en su pedido.')),
      BotonEspera('Anotar pago', alTocar: () async {
        final m = leerMonto(monto.text);
        if (m == null || m <= 0) return avisar(c, 'Escribe cuánto pagó.', mal: true);
        if (redondear(m) > _falta) return avisar(c, 'Solo faltan ${soles(_falta)}.', mal: true);
        if (await intentar(c, () async { final r = await s.s.rpc('registrar_parte', {'p_id': p['id'], 'p_medio': medio, 'p_monto': redondear(m), 'p_ref': medio == 'efectivo' ? null : ref.text.trim()}); if (r is Map) comp = Mapa.from(r); }) && c.mounted) Navigator.pop(c, true);
      }),
    ])));
    if (hecho != true || !c.mounted) return;
    s.contarPedidos().ignore();
    s.refrescarCaja().ignore();
    if (comp != null) { s.refrescarPrendas().ignore(); await mostrarEmitido(c, comp!, celular: '${p['telefono']}', titulo: 'Pago completo'); } else { avisar(c, 'Pago anotado'); }
    otra();
  }

  Future<void> _quitar(BuildContext c, Mapa g) async {
    final s = Alcance.leer(c);
    if (!await confirmar(c, titulo: '¿Quitar este pago de ${soles(decimal(g['monto']))}?', texto: g['pago_id'] != null ? 'Volverá a «Por reconocer», en Yape, Plin y bancos, para que elijas de quién es.' : 'El pedido volverá a mostrar ese monto como pendiente.', si: 'Quitar', peligro: true) || !c.mounted) return;
    if (await intentar(c, () => s.s.rpc('quitar_parte', {'p_id': g['id']}), listo: 'Pago quitado')) { s.contarPedidos().ignore(); s.refrescarCaja().ignore(); otra(); }
  }

  /// Confirma el pago: emite boleta o factura con lo que se pidió.
  Future<void> _cobrar(BuildContext c) async {
    final s = Alcance.leer(c);
    if (p['pago_at'] == null && s.web['emision_automatica'] == false) return _parte(c, completo: true);
    var tipo = s.personal ? 'NV' : '${p['tipo_doc']}' == '6' ? '01' : '03';
    var cliente = <String, dynamic>{'tipo_doc': '${p['tipo_doc']}', 'num_doc': p['num_doc'] == '-' ? '' : p['num_doc'], 'nombre': p['razon_social'] ?? p['nombre'], 'telefono': p['telefono'], 'correo': p['correo']};
    final sigue = await abrirPanel<bool>(c, titulo: 'Comprobante del pedido ${p['numero']}', ancho: 480, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (p['pago_at'] != null) Aviso('El pago ya está completo${p['pago_de'] == null ? '' : ', de ${p['pago_de']}'}.', clase: 'bien') else if (_abonado > 0) Aviso('Ya se recibieron ${soles(_abonado)}. Faltan ${soles(_falta)}.', clase: 'info') else if ('${p['operacion'] ?? ''}'.isNotEmpty) Aviso('El cliente informó la operación ${p['operacion']} por ${nombresMedio[p['metodo_pago']]}. Revisa que el dinero haya llegado.', clase: 'info') else if (p['metodo_pago'] != 'contraentrega') Aviso('El cliente eligió ${nombresMedio[p['metodo_pago']]} y todavía no informa su operación.'), const SizedBox(height: 14),
      if (s.personal) const Text('Nota de venta', style: TextStyle(fontWeight: FontWeight.w600)) else Opciones(tipo, const {'03': 'Boleta', '01': 'Factura', 'NV': 'Nota de venta'}, (t) => pintar(() => tipo = t)), const SizedBox(height: 14),
      CamposCliente(inicial: cliente, buscarAlAbrir: true, soloRuc: tipo == '01', alCambiar: (x) => cliente = {...x, 'telefono': p['telefono'], 'correo': '${x['correo'] ?? ''}'.isEmpty ? p['correo'] : x['correo'], if ('${x['tipo_doc']}' == '0') 'nombre': p['nombre']}), const SizedBox(height: 18),
      FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(p['pago_at'] != null ? 'Emitir comprobante' : 'Continuar, ${soles(_falta)}')),
    ])));
    if (sigue != true || !c.mounted) return;
    if (p['pago_at'] != null) {          // el dinero ya está: no se vuelve a preguntar cómo pagó
      Mapa? comp;
      if (!await intentar(c, () async => comp = Mapa.from(await s.s.rpc('cobrar_pedido', {'p_id': p['id'], 'p_datos': {'tipo': tipo, 'cliente': cliente}, 'p_pagos': <Mapa>[]}) as Map)) || !c.mounted) return;
      s.refrescarPrendas().ignore();
      s.contarPedidos().ignore();
      await mostrarEmitido(c, comp!, celular: '${p['telefono']}', titulo: 'Comprobante emitido');
      return otra();
    }
    final medio = const {'contraentrega': 'efectivo', 'en_linea': 'tarjeta'}[p['metodo_pago']] ?? '${p['metodo_pago']}';
    final r = await cobrar(c, total: _falta, si: 'Confirmar pago y emitir', credito: s.vendeAlCredito && '${cliente['tipo_doc']}' != '0', medio: medio, alCobrar: (pagos) async => Mapa.from(await s.s.rpc('cobrar_pedido', {'p_id': p['id'], 'p_datos': {'tipo': tipo, 'cliente': cliente}, 'p_pagos': [for (final x in pagos) {...x, if ('${x['referencia']}'.isEmpty && p['operacion'] != null) 'referencia': p['operacion']}]}) as Map));
    if (r == null || !c.mounted) return;
    s.refrescarPrendas().ignore();
    s.contarPedidos().ignore();
    await mostrarEmitido(c, r.$1, vuelto: r.$2, celular: '${p['telefono']}', titulo: 'Pago confirmado');
    if (c.mounted) await _wa(c, 'pedido_confirmado', 'Confirmar el pago al cliente');
    otra();
  }

  Future<void> _compartirComprobante(BuildContext c) async {
    final s = Alcance.leer(c);
    await intentar(c, () async {
      final docs = await s.s.leer('comprobantes',
        campos: 'id,pedido_id,tienda_id,tipo,serie,numero,total,estado,cliente_nombre,cliente_tipo_doc,token',
        iguales: {'id': p['comprobante_id'], 'tienda_id': s.id, 'pedido_id': p['id']}, limite: 1);
      final doc = docs.firstOrNull;
      if (doc == null || doc['token'] == null || !const ['registrado', 'emitido', 'aceptado'].contains(doc['estado'])) {
        if (c.mounted) avisar(c, 'El comprobante no está disponible para enviar. Actualiza el pedido.', mal: true);
        return;
      }
      if (c.mounted) await enviarComprobante(c, doc, celular: p['telefono'] as String?);
    });
  }

  Widget _ficha(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.local_shipping_outlined, size: 20, color: Tinte.tenue), const SizedBox(width: 8), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Shalom, agencia ${_agencia['nombre']}', style: const TextStyle(fontWeight: FontWeight.w600)), if (_lugar.isNotEmpty) Text(_lugar), if ('${_agencia['direccion'] ?? ''}'.isNotEmpty) Text('${_agencia['direccion']}', style: const TextStyle(color: Tinte.tenue, fontSize: 14)), const SizedBox(height: 4),
      Text('Recoge ${p['recibe_nombre']}, ${p['recibe_doc']}'),
      if (p['envio_at'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Orden ${p['envio_orden']}, código ${p['envio_codigo']}${p['envio_clave'] == null ? '' : ', clave ${p['envio_clave']}'}${p['envio_llego_at'] == null ? '' : '. En la agencia desde el ${momento(p['envio_llego_at'])}'}', style: const TextStyle(fontWeight: FontWeight.w600))),
      if (_rastreo != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_rastreo!, style: const TextStyle(fontSize: 14, color: Tinte.tenue))),
      if (_llegada != null && !_demora) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_llegada!, style: const TextStyle(fontSize: 14, color: Tinte.tenue))),
      if (_demora) const Padding(padding: EdgeInsets.only(top: 8), child: Aviso('Ya debería haber llegado. Toca «Rastrear» para comprobarlo en Shalom.')),
      if (p['envio_aviso'] != null && p['estado'] == 'enviado') Padding(padding: const EdgeInsets.only(top: 8), child: Aviso('${p['envio_aviso']}.')),
      if (!const ['entregado', 'cancelado'].contains(p['estado'])) Wrap(children: [
        if (p['envio_at'] == null) TextButton(onPressed: () { Clipboard.setData(ClipboardData(text: _paraShalom)); avisar(context, 'Datos copiados'); }, child: const Text('Copiar datos para Shalom'))
        else ...[TextButton(onPressed: () => _enviarShalom(context), child: const Text('Corregir envío')), TextButton(onPressed: () => Alcance.leer(context).abrir(Uri.parse('https://shalom.com.pe/rastrea')), child: const Text('Rastrear'))],
      ]),
    ]))]),
  ]);

  @override
  Widget build(BuildContext context) {
    final s = Alcance.leer(context), estado = '${p['estado']}', pagado = p['comprobante_id'] != null, envio = p['entrega'] == 'envio', cerrado = estado == 'entregado' || estado == 'cancelado';
    final direccion = [p['direccion'], p['distrito']].whereType<String>().where((x) => x.isNotEmpty).join(', ');
    return Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: Text('Pedido ${p['numero']}', style: titular(20))), Estado(nombresPedido[estado]!, estado)]), const SizedBox(height: 2),
      Text(momento(p['created_at']), style: const TextStyle(color: Tinte.tenue, fontSize: 14)), const SizedBox(height: 12),
      Dos('${p['razon_social'] ?? p['nombre']}', '${p['telefono']}${p['num_doc'] == '-' ? '' : ', ${nombresDocumento[p['tipo_doc']]} ${p['num_doc']}'}'), const SizedBox(height: 10),
      if (_shalom) _ficha(context) else Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(envio ? Icons.local_shipping_outlined : Icons.storefront_outlined, size: 20, color: Tinte.tenue), const SizedBox(width: 8), Expanded(child: Text(envio ? '${p['zona']}: $direccion${'${p['referencia'] ?? ''}'.isEmpty ? '' : ' (${p['referencia']})'}' : 'Recoge en la tienda'))]), const Divider(height: 24),
      for (final i in listaDe(p['pedido_items'])) Renglon('${i['cantidad']} × ${i['descripcion']}, talla ${i['talla']} ${'${i['color']}'.toLowerCase()}', soles(decimal(i['total']))),
      if (envio) Renglon(_shalom ? 'Envío por Shalom' : 'Envío', p['flete_destino'] == true ? 'Lo paga al recoger' : decimal(p['costo_envio']) == 0 ? 'Gratis' : soles(decimal(p['costo_envio']))), if (decimal(p['descuento']) > 0) Renglon([if (p['promocion'] != null) '${p['promocion']}', if (p['cupon'] != null) 'Cupón ${p['cupon']}'].join(' y '), 'Incluye −${soles(decimal(p['descuento']))}'), Renglon('Total', soles(decimal(p['total'])), fuerte: true),
      if (!pagado && !cerrado) _Reserva(p),
      _Pagos(p, abonado: _abonado, falta: _falta, alQuitar: s.activa && s.esAdmin && !pagado && !cerrado ? (g) => _quitar(context, g) : null),
      if ('${p['nota'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Nota: ${p['nota']}', style: const TextStyle(color: Tinte.tenue))), const SizedBox(height: 10),
      if (pagado) Aviso('Pagado con comprobante emitido.', clase: 'bien', accion: TextButton(onPressed: () => verComprobante(context, p['comprobante_id'] as String), child: const Text('Ver')))
      else if (estado == 'cancelado') Aviso('Cancelado: ${p['motivo_cancelacion'] ?? ''}.${_abonado > 0 ? ' Había pagado ${soles(_abonado)}: devuélvelos si todavía no lo haces.' : ''}', clase: 'mal')
      else if (p['pago_at'] == null) Aviso('${p['metodo_pago'] == 'contraentrega' ? 'Paga al recibir' : 'Paga con ${nombresMedio[p['metodo_pago']]}'}. ${'${p['operacion'] ?? ''}'.isEmpty ? (p['metodo_pago'] == 'contraentrega' ? '' : _abonado > 0 ? 'Espera el resto.' : 'Aún no informa su pago.') : 'Informó ${p['parte'] == null ? '' : '${soles(decimal(p['parte']))} con '}la operación ${p['operacion']}.'}', clase: '${p['operacion'] ?? ''}'.isEmpty ? 'alerta' : 'info'),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (pagado && estado != 'cancelado') OutlinedButton.icon(
          onPressed: () => _compartirComprobante(context), icon: const IconoWhatsapp(t: 19, color: Color(0xFF1B7F4B)),
          label: const Text('Comprobante por WhatsApp')),
        if (s.activa && !cerrado) ...[
          if (!pagado) FilledButton(onPressed: () => _cobrar(context), child: Text(p['pago_at'] != null ? 'Emitir comprobante' : _abonado > 0 ? 'Cobrar ${soles(_falta)}' : 'Confirmar pago')),
          if (!pagado && p['pago_at'] == null) OutlinedButton(onPressed: () => _parte(context), child: const Text('Anotar una parte')),
          if (estado == 'nuevo' && !pagado) OutlinedButton(onPressed: () => _mover(context, 'preparando'), child: const Text('Preparar')),
          if (_shalom) ...[
            if (const ['nuevo', 'preparando'].contains(estado)) OutlinedButton.icon(onPressed: () => _enviarShalom(context), icon: const Icon(Icons.local_shipping_outlined, size: 19), label: const Text('Enviar por Shalom')),
            if (estado == 'enviado' && p['envio_at'] != null && p['envio_llego_at'] == null) OutlinedButton(onPressed: () => _llego(context), child: const Text('Llegó a la agencia')),
          ] else if (const ['nuevo', 'preparando'].contains(estado)) OutlinedButton(onPressed: () => _mover(context, envio ? 'enviado' : 'listo'), child: Text(envio ? 'Ya salió' : 'Está listo')),
          if (pagado) FilledButton(onPressed: () => _mover(context, 'entregado'), child: const Text('Entregado')),
        ],
        OutlinedButton.icon(onPressed: () => _shalom && estado == 'enviado' && p['envio_at'] != null ? _waShalom(context, p, llego: p['envio_llego_at'] != null) : !pagado && !cerrado ? _wa(context, p['pago_at'] != null ? 'pedido_confirmado' : _abonado > 0 ? 'pedido_parte' : 'pedido_pendiente', 'Escribir al cliente') : _wa(context, const {'listo': 'pedido_listo', 'enviado': 'pedido_enviado', 'entregado': 'pedido_entregado'}[estado] ?? 'pedido_confirmado', 'Escribir al cliente'), icon: const IconoWhatsapp(t: 19, color: Color(0xFF1B7F4B)), label: Text(_shalom && estado == 'enviado' && p['envio_llego_at'] != null ? 'Avisar que llegó' : 'WhatsApp')),
        if (envio && !_shalom && !cerrado) OutlinedButton(onPressed: () => s.abrir(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent('$direccion, Perú')}')), child: const Text('Mapa')),
        if (s.activa && !pagado && !cerrado) TextButton(style: TextButton.styleFrom(foregroundColor: Tinte.mal), onPressed: () async { final m = await pedirTexto(context, titulo: '¿Cancelar el pedido ${p['numero']}?', etiqueta: 'Motivo', si: 'Cancelar pedido', ayuda: 'El cliente lo verá en el seguimiento.${_abonado > 0 ? ' Ya pagó ${soles(_abonado)}: tendrás que devolverlos.' : ''}', peligro: true); if (m != null && context.mounted) await _mover(context, 'cancelado', motivo: m); }, child: const Text('Cancelar')),
      ]),
    ]));
  }
}
