/// Comprobantes: estado en SUNAT, impresión, devoluciones, cambios y bajas.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../piezas/cliente.dart';
import '../piezas/comunes.dart';
import '../piezas/emision.dart';
import '../piezas/hoja_calculo.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import 'guias.dart' show guiaDe;
import 'caja.dart' show abrirCaja;

class PantallaVentas extends StatefulWidget {
  const PantallaVentas({super.key, this.filtro});
  final String? filtro;
  @override
  State<PantallaVentas> createState() => _PantallaVentasState();
}

class _PantallaVentasState extends State<PantallaVentas> {
  late String ver = widget.filtro ?? 'todos';
  late DateTime? desde = widget.filtro == null ? hoyLima().subtract(const Duration(days: 6)) : null;
  DateTime? hasta;
  String busca = '';
  int cuantas = 100, vuelta = 0;

  Future<List<Mapa>> _leer(Sesion s, {int? limite}) => s.s.leer('comprobantes', iguales: {
    'tienda_id': s.id, 'entorno': s.tienda!['sunat_entorno'], if (const ['01', '03', '07', 'NV'].contains(ver)) 'tipo': ver, if (const ['emitido', 'rechazado', 'anulado'].contains(ver)) 'estado': ver,
  }, filtros: [if (desde != null) ('fecha_emision', 'gte', fechaIso(desde!)), if (hasta != null) ('fecha_emision', 'lte', fechaIso(hasta!))], orden: 'created_at', desc: true, limite: limite ?? cuantas + 1);

  Future<void> _excel() async {
    final s = Alcance.leer(context), l = (await _leer(s, limite: 20000)).reversed;
    double n(Mapa c, String k) => (c['tipo'] == '07' ? -1 : 1) * (const ['anulado', 'rechazado'].contains(c['estado']) ? 0 : decimal(c[k]));
    exportarExcel('registro de ventas', [HojaXlsx('Ventas', const ['Fecha', 'Tipo', 'Serie', 'Número', 'Tipo doc.', 'Documento', 'Cliente', 'Gravado', 'Exonerado', 'IGV', 'ICBPER', 'Total', 'Estado', 'Modifica a', 'Motivo'], [
      for (final c in l) [fecha(DateTime.parse('${c['fecha_emision']}')), nombresTipo['${c['tipo']}'], c['serie'], entero(c['numero']), nombresDocumento['${c['cliente_tipo_doc']}'], c['cliente_num_doc'], c['cliente_nombre'], n(c, 'total_gravado'), n(c, 'total_exonerado'), n(c, 'total_igv'), n(c, 'total_icbper'), n(c, 'total'), nombresEstado[c['estado']], c['ref_serie'] == null ? null : numeroComprobante(c['ref_serie'], c['ref_numero']), c['motivo']],
    ])]);
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Pantalla(titulo: 'Comprobantes', nota: s.beta ? (Config.demo ? 'Demostración: SUNAT está simulada y nada de esto tiene valor tributario.' : 'Estás en el entorno de pruebas de SUNAT: nada de esto tiene valor tributario.') : null, acciones: [BotonEspera('Descargar en Excel', tenue: true, icono: Icons.download_outlined, alTocar: _excel)], hijos: [
      Wrap(spacing: 12, runSpacing: 12, children: [
        Buscador('Número, cliente o documento', (v) => setState(() => busca = v)),
        SizedBox(width: 178, child: CampoFecha('Desde', desde, (d) => setState(() { desde = d; vuelta++; }), quitar: true, vacio: 'Siempre')),
        SizedBox(width: 178, child: CampoFecha('Hasta', hasta, (d) => setState(() { hasta = d; vuelta++; }), quitar: true, vacio: 'Hoy')),
      ]),
      const SizedBox(height: 12),
      Opciones(ver, s.personal ? const {'todos': 'Todos', 'anulado': 'Anulados'} : const {'todos': 'Todos', '03': 'Boletas', '01': 'Facturas', '07': 'Notas de crédito', 'NV': 'Notas de venta', 'emitido': 'Por enviar', 'rechazado': 'Rechazados', 'anulado': 'Anulados'}, (v) => setState(() { ver = v; vuelta++; })),
      const SizedBox(height: 14),
      Leer<List<Mapa>>(vuelta: vuelta, que: _leer, ver: (_, todos, otra) {
        final l = [for (final c in todos.take(cuantas)) if (coincide('${numeroComprobante(c['serie'], c['numero'])} ${c['serie']}-${c['numero']} ${c['cliente_nombre']} ${c['cliente_num_doc']}', busca)) c];
        final total = l.fold(0.0, (a, c) => a + (const ['anulado', 'rechazado'].contains(c['estado']) ? 0 : (c['tipo'] == '07' ? -1 : 1) * decimal(c['total'])));
        if (l.isEmpty) return const Hoja(hijo: Vacio(silueta: 'camisa', texto: 'No hay comprobantes con estos filtros.'));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('${l.length} ${l.length == 1 ? 'comprobante' : 'comprobantes'}, ${soles(total)}', style: const TextStyle(color: Tinte.tenue, fontFeatures: cifras))),
          Hoja(relleno: 0, hijo: Column(children: [
            for (final c in l) Fila(alTocar: () async { await verComprobante(context, c['id'] as String); if (mounted) otra(); }, celdas: [
              Dos(numeroComprobante(c['serie'], c['numero']), '${nombresTipo['${c['tipo']}']}, ${momento(c['created_at'])}'),
              Dos('${c['cliente_nombre']}', '${c['cliente_tipo_doc']}' == '0' ? '' : '${nombresDocumento['${c['cliente_tipo_doc']}']} ${c['cliente_num_doc']}'),
              Dos('${c['tipo'] == '07' ? '−' : ''}${soles(decimal(c['total']))}', decimal(c['acreditado']) > 0 ? 'Devuelto ${soles(decimal(c['acreditado']))}' : null),
              Align(alignment: Alignment.centerLeft, child: Estado(nombresEstado[c['estado']]!, '${c['estado']}')),
            ], despues: const Icon(Icons.chevron_right, color: Tinte.tenue)),
            if (todos.length > cuantas) TextButton(onPressed: () => setState(() { cuantas += 200; vuelta++; }), child: const Text('Ver más antiguos')),
          ])),
        ]);
      }),
    ]);
  }
}

Future<void> verComprobante(BuildContext c, String id) => abrirPanel(c, titulo: 'Comprobante', ancho: 620, cuerpo: (_) => _Detalle(id));

class _Detalle extends StatefulWidget {
  const _Detalle(this.id);
  final String id;
  @override
  State<_Detalle> createState() => _DetalleState();
}

class _DetalleState extends State<_Detalle> {
  int vuelta = 0;
  void _otra() { if (mounted) setState(() => vuelta++); }

  @override
  Widget build(BuildContext context) => Leer<(Mapa, List<Mapa>)>(vuelta: vuelta, que: (s) async {
    final r = await Future.wait([s.s.leer('comprobantes', campos: '*,comprobante_items(*),comprobante_pagos(*)', iguales: {'id': widget.id}), s.s.leer('sunat_lotes', iguales: {'comprobante_id': widget.id}, orden: 'created_at', desc: true)]);
    return (r[0].first, r[1]);
  }, ver: (_, d, _) => _cuerpo(d.$1, d.$2));

  Widget _cuerpo(Mapa c, List<Mapa> lotes) {
    final s = Alcance.de(context), tipo = '${c['tipo']}', estado = '${c['estado']}', items = listaDe(c['comprobante_items'])..sort((a, b) => entero(a['orden']).compareTo(entero(b['orden'])));
    final nv = tipo == 'NV', puede = s.activa, mismoEntorno = c['entorno'] == s.tienda!['sunat_entorno'], total = decimal(c['total']), queda = redondear(total - decimal(c['acreditado']));
    final baja = lotes.firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(numeroComprobante(c['serie'], c['numero']), style: titular(26)), Text('${nombresTipo[tipo]} del ${momento(c['created_at'])}', style: const TextStyle(color: Tinte.tenue))])),
        Estado(nombresEstado[estado]!, estado),
      ]),
      const SizedBox(height: 14),
      if (!nv && estado == 'emitido') Aviso(c['sunat_error'] == null ? 'Todavía no se envía a SUNAT. Se intenta solo cada pocos minutos.' : 'No se pudo enviar: ${c['sunat_error']}', accion: puede ? BotonEspera('Enviar ahora', tenue: true, alTocar: () async {
        final r = await enviarSunat(s, widget.id);
        if (mounted) { avisar(context, r['estado'] == 'aceptado' ? 'Aceptado por SUNAT' : '${r['mensaje'] ?? 'Sigue por enviar'}', mal: r['estado'] == 'rechazado'); _otra(); }
      }) : null),
      if (estado == 'rechazado') Aviso(c['reemplazado_por'] != null ? 'SUNAT lo rechazó y ya se volvió a emitir con otro número.' : 'SUNAT lo rechazó (${c['sunat_codigo'] ?? ''}): ${c['sunat_descripcion'] ?? ''}. No vale como comprobante: corrige los datos y vuelve a emitirlo.', clase: 'mal',
        accion: c['reemplazado_por'] == null && puede ? TextButton(onPressed: () => _reemitir(c), child: const Text('Corregir y emitir')) : null),
      if ('${c['sunat_observaciones'] ?? ''}'.isNotEmpty) Aviso('SUNAT lo aceptó con observaciones: ${c['sunat_observaciones']}', clase: 'info'),
      if (baja != null && baja['estado'] != 'aceptado') Padding(padding: const EdgeInsets.only(top: 10), child: Aviso(switch (baja['estado']) {
        'enviado' => 'SUNAT recibió la baja y todavía no responde.', 'rechazado' => 'SUNAT no aceptó la baja: ${baja['sunat_descripcion'] ?? ''}', _ => 'La baja no se pudo enviar: ${baja['sunat_descripcion'] ?? 'inténtalo otra vez'}'},
        clase: baja['estado'] == 'enviado' ? 'info' : 'mal', accion: baja['estado'] != 'enviado' ? null : BotonEspera('Consultar', tenue: true, alTocar: () async {
          final r = await s.s.funcion('sunat', {'accion': 'estado', 'lote_id': baja['id']});
          if (mounted) { avisar(context, '${r['mensaje'] ?? 'Listo'}'); _otra(); }
        }))),
      const SizedBox(height: 14),
      Renglon('Cliente', '${c['cliente_nombre']}'),
      if ('${c['cliente_tipo_doc']}' != '0') Renglon(nombresDocumento['${c['cliente_tipo_doc']}']!, '${c['cliente_num_doc']}'),
      if ('${c['cliente_direccion'] ?? ''}'.isNotEmpty) Renglon('Dirección', '${c['cliente_direccion']}'),
      if (c['ref_serie'] != null) Renglon('Modifica a', '${nombresTipo['${c['ref_tipo']}']} ${numeroComprobante(c['ref_serie'], c['ref_numero'])}'),
      if (c['motivo'] != null) Renglon('Motivo', '${c['motivo']}'),
      const Divider(height: 26),
      for (final i in items) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 34, child: Text('${i['cantidad']}', style: const TextStyle(fontWeight: FontWeight.w700))),
        Expanded(child: Dos('${i['descripcion']}', [if (decimal(i['descuento']) > 0) 'Descuento ${soles(decimal(i['descuento']))}', if (entero(i['devuelto']) > 0) 'Devueltas: ${i['devuelto']}'].join('. '))), const SizedBox(width: 12), Text(soles(decimal(i['total'])), style: const TextStyle(fontFeatures: cifras)),
      ])),
      const Divider(height: 26),
      if (!nv && decimal(c['total_gravado']) > 0) Renglon('Valor sin IGV', soles(decimal(c['total_gravado']))),
      if (!nv && decimal(c['total_exonerado']) > 0) Renglon('Exonerado', soles(decimal(c['total_exonerado']))),
      if (!nv && decimal(c['total_igv']) > 0) Renglon('IGV', soles(decimal(c['total_igv']))),
      if (decimal(c['total_icbper']) > 0) Renglon('ICBPER', soles(decimal(c['total_icbper']))),
      Renglon('Total', soles(total), fuerte: true),
      for (final p in listaDe(c['comprobante_pagos'])) Renglon('${p['medio'] == 'credito' ? (tipo == '07' ? 'Descontado de su' : 'Quedó al') : tipo == '07' ? 'Devuelto en' : 'Pagó con'} ${nombresMedio['${p['medio']}']!.toLowerCase()}${'${p['referencia'] ?? ''}'.isEmpty ? '' : ' (${p['referencia']})'}', soles(decimal(p['monto']))),
      const SizedBox(height: 20),
      Wrap(spacing: 10, runSpacing: 10, children: [
        BotonEspera('Ticket', tenue: true, icono: Icons.receipt_long_outlined, alTocar: () => imprimir(context, c, ticket: true)), BotonEspera('Hoja ${disenoCpe(Alcance.leer(context)).hoja}', tenue: true, icono: Icons.print_outlined, alTocar: () => imprimir(context, c, ticket: false)), BotonEspera('PDF', tenue: true, icono: Icons.download_outlined, alTocar: () => bajarPdf(context, c)),
        OutlinedButton.icon(onPressed: () => enviarComprobante(context, c), icon: const IconoWhatsapp(t: 20, color: Color(0xFF1B7F4B)), label: const Text('WhatsApp')),
        if (c['xml_path'] != null) OutlinedButton(onPressed: () => s.abrir(Uri.parse(enlaceArchivo(c, 'xml'))), child: const Text('XML')), if (c['cdr_path'] != null) OutlinedButton(onPressed: () => s.abrir(Uri.parse(enlaceArchivo(c, 'cdr'))), child: const Text('CDR de SUNAT')),
      ]),
      if (puede && mismoEntorno) ...[
        const Divider(height: 34),
        Wrap(spacing: 10, runSpacing: 10, children: [
          if ((tipo == '01' || tipo == '03') && const ['emitido', 'aceptado'].contains(estado) && queda > 0) FilledButton.icon(onPressed: () async { if (await _devolver(c, items)) _otra(); }, icon: const Icon(Icons.swap_horiz, size: 20), label: const Text('Cambio o devolución')),
          if ((tipo == '01' || tipo == '03') && const ['emitido', 'aceptado'].contains(estado) && queda > 0 && !s.personal) OutlinedButton.icon(onPressed: () => '${c['cliente_tipo_doc']}' == '0' ? avisar(context, 'La guía necesita el documento del cliente: emite el comprobante con su DNI o RUC.', mal: true) : guiaDe(context, comprobante: c), icon: const Icon(Icons.local_shipping_outlined, size: 20), label: const Text('Guía de remisión')),
          if ((tipo == '01' || tipo == '03') && estado == 'aceptado' && s.esAdmin && decimal(c['acreditado']) == 0) BotonEspera('Dar de baja', tenue: true, peligro: true, alTocar: () => _baja(c)),
          if (nv && estado == 'registrado' && s.esAdmin) BotonEspera('Anular', tenue: true, peligro: true, alTocar: () async {
            final m = await pedirTexto(context, titulo: '¿Anular la nota de venta?', etiqueta: 'Motivo', si: 'Anular', ayuda: 'Las prendas vuelven al stock y el dinero sale de la caja donde entró, si sigue abierta.', peligro: true);
            if (m == null) return;
            await s.s.rpc('anular_nota_venta', {'p_id': widget.id, 'p_motivo': m});
            s.refrescarPrendas().ignore();
            if (mounted) { avisar(context, 'Nota de venta anulada'); _otra(); }
          }),
        ]),
      ],
    ]);
  }

  Future<void> _baja(Mapa c) async {
    final s = Alcance.leer(context), dias = hoyLima().difference(DateTime.parse('${c['fecha_emision']}T00:00:00Z')).inDays;
    if (dias > 7) return avisar(context, 'Pasaron más de 7 días: SUNAT ya no acepta la baja. Usa una nota de crédito.', mal: true);
    final m = await pedirTexto(context, titulo: '¿Dar de baja ante SUNAT?', etiqueta: 'Motivo', si: 'Dar de baja', ayuda: 'Úsalo solo si el comprobante no se entregó al cliente. Cuando SUNAT la acepte, las prendas vuelven al stock.', peligro: true);
    if (m == null) return;
    final r = await s.s.funcion('sunat', {'accion': 'baja', 'comprobante_id': widget.id, 'motivo': m});
    if (mounted) { avisar(context, '${r['mensaje'] ?? 'Baja enviada'}', mal: r['estado'] == 'error'); _otra(); }
  }

  Future<void> _reemitir(Mapa c) async {
    final s = Alcance.leer(context), factura = c['tipo'] == '01' || c['ref_tipo'] == '01';
    var cliente = <String, dynamic>{'tipo_doc': '${c['cliente_tipo_doc']}', 'num_doc': '${c['cliente_tipo_doc']}' == '0' ? '' : c['cliente_num_doc'], 'nombre': '${c['cliente_tipo_doc']}' == '0' ? '' : c['cliente_nombre'], 'direccion': c['cliente_direccion']};
    final r = await abrirPanel<Mapa>(context, titulo: 'Corregir y volver a emitir', ancho: 480, cuerpo: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Sale con un número nuevo, las mismas prendas y el mismo total. No mueve stock ni caja.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 16),
      CamposCliente(inicial: cliente, soloRuc: factura, opcional: !factura, alCambiar: (x) => cliente = x), const SizedBox(height: 18),
      Builder(builder: (c2) => BotonEspera('Emitir otra vez', alTocar: () async { final n = Mapa.from(await s.s.rpc('reemitir_rechazado', {'p_id': widget.id, 'p_cliente': cliente}) as Map); if (c2.mounted) Navigator.pop(c2, n); })),
    ]));
    if (r != null && mounted) { await mostrarEmitido(context, r, titulo: 'Emitido otra vez'); _otra(); }
  }

  /// Nota de crédito. El reembolso por defecto es un vale: así se hace el cambio de talla en Vender.
  Future<bool> _devolver(Mapa c, List<Mapa> items) async {
    final s = Alcance.leer(context), cant = {for (final i in items) i['id'] as String: 0};
    final deuda = (await s.s.leer('creditos', iguales: {'comprobante_id': c['id'], 'estado': 'abierto'})).firstOrNull, debe = deuda == null ? 0.0 : redondear(decimal(deuda['monto']) - decimal(deuda['pagado']) - decimal(deuda['descontado']));
    if (!mounted) return false;
    var reembolso = debe > 0 ? 'credito' : 'vale', regresa = true;
    final motivo = TextEditingController(text: 'Cambio de talla');
    String? error;
    double monto(Mapa i, int q) { final icb = entero(i['icbper_cantidad']) > 0 ? decimal(i['icbper']) * q / entero(i['cantidad']) : 0; return q == entero(i['cantidad']) - entero(i['devuelto']) ? decimal(i['total']) - decimal(i['devuelto_monto']) : redondear((decimal(i['total']) - decimal(i['icbper'])) * q / entero(i['cantidad'])) + icb; }
    final r = await abrirPanel<Mapa>(context, titulo: 'Cambio o devolución', ancho: 560, cuerpo: (_) => StatefulBuilder(builder: (c2, pintar) {
      final total = redondear(items.fold(0.0, (a, i) => a + (cant[i['id']]! > 0 ? monto(i, cant[i['id']]!) : 0))), completa = items.every((i) => cant[i['id']] == entero(i['cantidad']) - entero(i['devuelto'])), sinCaja = reembolso == 'efectivo' && s.caja == null;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('¿Qué devuelve el cliente?', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 6),
        for (final i in items) () {
          final max = entero(i['cantidad']) - entero(i['devuelto']), n = cant[i['id']]!;
          return Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [
            Expanded(child: Dos('${i['descripcion']}', max == 0 ? 'Ya se devolvió' : 'Compró ${i['cantidad']}')),
            IconButton(tooltip: 'Menos', onPressed: n > 0 ? () => pintar(() => cant[i['id'] as String] = n - 1) : null, icon: const Icon(Icons.remove, size: 19)), SizedBox(width: 24, child: Text('$n', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
            IconButton(tooltip: 'Más', onPressed: n < max ? () => pintar(() => cant[i['id'] as String] = n + 1) : null, icon: const Icon(Icons.add, size: 19)),
          ]));
        }(),
        const Divider(height: 28), const Text('¿Cómo se le devuelve?', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8),
        Opciones(reembolso, {if (debe > 0) 'credito': 'Descontar de su deuda', 'vale': 'Vale para otra prenda', 'efectivo': 'Efectivo', 'yape': 'Yape', 'plin': 'Plin', 'tarjeta': 'Tarjeta', 'transferencia': 'Transferencia'}, (v) => pintar(() => reembolso = v)),
        if (reembolso == 'credito') Padding(padding: const EdgeInsets.only(top: 8), child: Text('Debe ${soles(debe)} de esta compra.', style: const TextStyle(fontSize: 14, color: Tinte.tenue))),
        if (reembolso == 'vale') const Padding(padding: EdgeInsets.only(top: 8), child: Text('Para un cambio de talla: emite el vale y luego cobra la otra prenda en Vender usando su código.', style: TextStyle(fontSize: 14, color: Tinte.tenue))),
        const SizedBox(height: 16), CampoTexto('Motivo', motivo, max: 200), const SizedBox(height: 6),
        Interruptor('Las prendas vuelven al stock', regresa, (v) => pintar(() => regresa = v), nota: 'Desmárcalo si llegaron dañadas'),
        const Divider(height: 26), Renglon('Nota de crédito por', soles(total), fuerte: true),
        if (sinCaja) Padding(padding: const EdgeInsets.only(top: 10), child: Aviso('Para devolver efectivo abre tu caja.', accion: TextButton(onPressed: () async { await abrirCaja(c2); pintar(() {}); }, child: const Text('Abrir caja')))),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Aviso(error!, clase: 'mal')), const SizedBox(height: 16),
        BotonEspera('Emitir nota de crédito', alTocar: total <= 0 || sinCaja ? null : () async {
          try {
            final x = Mapa.from(await s.s.rpc('emitir_nota_credito', {'p_comprobante': c['id'], 'p_motivo_codigo': completa && decimal(c['acreditado']) == 0 ? '06' : '07', 'p_motivo': motivo.text, 'p_reembolso': reembolso, 'p_devolver_stock': regresa, 'p_items': [for (final e in cant.entries) if (e.value > 0) {'item_id': e.key, 'cantidad': e.value}]}) as Map);
            if (c2.mounted) Navigator.pop(c2, x);
          } on ErrorServidor catch (e) { pintar(() => error = e.mensaje); }
        }),
      ]);
    }));
    if (r == null || !mounted) return false;
    s.refrescarPrendas().ignore();
    await mostrarEmitido(context, Mapa.from(r['comprobante'] as Map), vale: r['vale'] as String?, titulo: 'Nota de crédito emitida');
    return true;
  }
}
