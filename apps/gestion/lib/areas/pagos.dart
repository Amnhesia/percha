/// Yape, Plin y bancos: el celular que confirma los pagos solo, los que faltan reconocer y el QR para cobrar.
library;

import 'dart:async';

import 'package:comun/comun.dart';
import 'package:comun/descarga.dart' show sonar;
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../piezas/comunes.dart';
import '../piezas/qr.dart';
import '../sesion.dart';
import '../tema.dart';

const columnasTelefono = 'id,nombre,modelo,activo,vinculado_at,visto_at,shalom_at,shalom_cuenta_at,created_at';
/// La página para instalar o actualizar Percha Cobros.
String get paginaApp => Config.tiendaWeb.replaceFirst(RegExp(r'tienda/$'), 'app/');
/// La app avisa cada 15 minutos que sigue ahí.
bool enContacto(Object? cuando) => cuando != null && DateTime.now().toUtc().difference(DateTime.parse('$cuando').toUtc()).inMinutes < 45;
bool _vivo(Mapa f) => enContacto(f['visto_at']);
String _app(Object? a) => nombresMedio[a] ?? '$a';
/// «Yape», «Plin de BBVA» o «Transferencia en BCP».
String medioPago(Map g) { final a = _app(g['app'] ?? 'transferencia'), b = '${g['banco'] ?? ''}'; return b.isEmpty || g['app'] == 'yape' ? a : '$a ${g['app'] == 'plin' ? 'de' : 'en'} $b'; }

class PantallaPagos extends StatefulWidget {
  const PantallaPagos({super.key});
  @override
  State<PantallaPagos> createState() => _PantallaPagosState();
}

class _PantallaPagosState extends State<PantallaPagos> {
  int vuelta = 0;
  void _otra() { if (mounted) setState(() => vuelta++); }

  Future<void> _vincular() async { await vincularCelular(context); _otra(); }

  Future<void> _asignar(Mapa g) async {
    final s = Alcance.leer(context);
    final l = await s.s.leer('pedidos', iguales: {'tienda_id': s.id, 'comprobante_id': null, 'pago_at': null}, filtros: [('total', 'gte', '${g['monto']}')], orden: 'created_at', desc: true, limite: 60);
    if (!mounted) return;
    final monto = decimal(g['monto']);
    double falta(Mapa p) => redondear(decimal(p['total']) - decimal(p['pagado']));
    // Primero el que se propone, luego los que quedan pagados con este monto, y al final los que recibirían una parte.
    int lugar(Mapa p) => p['id'] == g['sugerido_id'] ? 0 : falta(p) == monto ? 1 : 2;
    final vivos = [for (final p in l) if (p['estado'] != 'cancelado' && falta(p) >= monto) p]..sort((a, b) => lugar(a) - lugar(b));
    final id = await abrirPanel<String>(context, titulo: '¿De quién es este pago?', ancho: 480, cuerpo: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${soles(decimal(g['monto']))} de ${'${g['nombre']}'.isEmpty ? 'alguien sin nombre' : g['nombre']} por ${medioPago(g)}. El nombre puede ser de otra persona.', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
      if (vivos.isEmpty) const Text('No hay pedidos por pagar a los que les falte ese monto.'),
      for (final p in vivos) Padding(padding: const EdgeInsets.only(bottom: 10), child: OutlinedButton(style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.all(14)), onPressed: () => Navigator.pop(c, p['id'] as String), child: Dos('Pedido ${p['numero']}, ${p['nombre']}', '${falta(p) == monto ? 'Con este pago queda completo' : 'Sería una parte: le faltarían ${soles(redondear(falta(p) - monto))}'}. ${momento(p['created_at'])}${p['paga'] != null ? '. Paga ${p['paga']}' : ''}'))),
    ]));
    if (id == null || !mounted) return;
    if (await intentar(context, () => s.s.rpc('asignar_pago', {'p_id': g['id'], 'p_pedido': id}), listo: 'Pago anotado en el pedido')) { s.contarPedidos().ignore(); s.refrescarPrendas().ignore(); _otra(); }
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), solo = s.web['aprueba_solo'] != false;
    return Pantalla(titulo: 'Yape, Plin y bancos', nota: 'Tu celular avisa cuando llega un pago y el pedido se aprueba solo.', ancho: 980, hijos: [
      Leer<(List<Mapa>, List<Mapa>)>(vuelta: vuelta, que: (s) async {
        final r = await Future.wait([s.s.leer('telefonos_pago', campos: columnasTelefono, iguales: {'tienda_id': s.id}, orden: 'created_at'), s.s.leer('pagos_recibidos', campos: '*,pedidos!pagos_recibidos_pedido_id_fkey(numero,nombre)', iguales: {'tienda_id': s.id}, orden: 'recibido_at', desc: true, limite: 60)]);
        return (r[0], r[1]);
      }, ver: (_, d, _) {
        final telefonos = [for (final f in d.$1) if (f['vinculado_at'] != null) f], faltan = [for (final g in d.$2) if (g['estado'] == 'por_asignar') g], hechos = [for (final g in d.$2) if (g['estado'] != 'por_asignar') g];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 18, children: [
          Hoja(titulo: 'Celular que confirma los pagos', nota: 'Solo Android. Debe ser donde te llegan los avisos de Yape, Plin o tu banco.', accion: s.activa ? Padding(padding: const EdgeInsets.only(right: 6), child: FilledButton.icon(onPressed: _vincular, icon: const Icon(Icons.phonelink_ring_outlined, size: 20), label: Text(telefonos.isEmpty ? 'Vincular celular' : 'Vincular otro'))) : null, hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (telefonos.isEmpty) const Text('Todavía no hay ninguno. Mientras tanto, los pagos se confirman a mano como siempre.', style: TextStyle(color: Tinte.tenue)),
            for (final f in telefonos) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
              Expanded(child: Dos('${f['nombre']}', '${f['modelo'] ?? ''}. Último contacto: ${momento(f['visto_at'])}')), Estado(_vivo(f) ? 'Escuchando' : 'Sin señal', _vivo(f) ? 'bien' : 'mal'),
              if (s.activa) IconButton(tooltip: 'Quitar ${f['nombre']}', icon: const Icon(Icons.delete_outline, size: 20), onPressed: () async { if (await confirmar(context, titulo: '¿Quitar ${f['nombre']}?', texto: 'Ese celular dejará de confirmar pagos.', si: 'Quitar', peligro: true) && context.mounted && await intentar(context, () => s.s.rpc('quitar_telefono', {'p_id': f['id']}), listo: 'Celular quitado')) _otra(); }),
            ])),
            if (telefonos.any((f) => !_vivo(f))) const Padding(padding: EdgeInsets.only(top: 8), child: Aviso('Un celular dejó de avisar. Revisa que esté encendido, con internet y con Percha Cobros sin ahorro de batería.')),
            const Divider(height: 28),
            Interruptor('Aprobar los pedidos solo', solo, (v) => intentar(context, () => s.guardarWeb({'aprueba_solo': v}), listo: v ? 'Los pedidos se aprueban solos' : 'Tú confirmas cada pago'), nota: solo ? 'Si el monto es exacto, el pedido se aprueba aunque pague otra persona. Queda anotado quién pagó.' : 'Percha te dice de quién parece ser y tú lo confirmas con un toque'),
            Interruptor('Aceptar pagos por partes', s.web['pago_partes'] != false, (v) => intentar(context, () => s.guardarWeb({'pago_partes': v}), listo: v ? 'Los clientes pueden pagar por partes' : 'Solo se acepta el pago completo'), nota: 'Cada parte se anota con su monto y su código. La emisión se configura en Entregas y pagos. Las prendas se guardan ${s.tienda?['separa_dias'] ?? 15} días.'),
          ])),
          if (faltan.isNotEmpty) Hoja(titulo: 'Por reconocer', nota: 'Pagos que llegaron y no se sabe de quién son. Se borran solos en 7 días.', relleno: 0, hijo: Padding(padding: const EdgeInsets.only(top: 10), child: Column(children: [
            for (final g in faltan) Fila(celdas: [Dos(soles(decimal(g['monto'])), '${'${g['nombre']}'.isEmpty ? 'Sin nombre' : g['nombre']}, ${medioPago(g)}, ${momento(g['recibido_at'])}'), Text('${g['motivo'] ?? ''}', style: const TextStyle(color: Tinte.tenue)),
              Wrap(spacing: 8, runSpacing: 4, children: [FilledButton(onPressed: s.activa ? () => _asignar(g) : null, child: Text(g['sugerido_id'] != null ? 'Confirmar' : 'Asignar')), TextButton(onPressed: () async { if (await intentar(context, () => s.s.rpc('descartar_pago', {'p_id': g['id']}))) _otra(); }, child: const Text('No es de la tienda'))])]),
          ]))),
          Hoja(titulo: 'Últimos pagos', relleno: 0, hijo: Padding(padding: const EdgeInsets.only(top: 10), child: hechos.isEmpty ? const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 24), child: Align(alignment: Alignment.centerLeft, child: Text('Aquí verás cada pago y de qué pedido es.', style: TextStyle(color: Tinte.tenue)))) : Column(children: [
            for (final g in hechos) () { final p = g['pedidos'] as Map?; return Fila(celdas: [Dos(soles(decimal(g['monto'])), '${medioPago(g)}, ${momento(g['recibido_at'])}'), Dos('Pagó ${'${g['nombre']}'.isEmpty ? 'alguien sin nombre' : g['nombre']}', g['codigo'] == null ? null : 'Código ${g['codigo']}'), Text(p != null ? 'Pedido ${p['numero']} de ${p['nombre']}' : '${g['motivo'] ?? ''}')]); }(),
          ]))),
        ]);
      }),
    ]);
  }
}

/// Da el código y espera a que el celular se vincule.
Future<void> vincularCelular(BuildContext c) async {
  final s = Alcance.leer(c), nombre = TextEditingController(text: 'Celular de caja');
  Mapa? r;
  final si = await abrirPanel<bool>(c, titulo: 'Vincular celular', ancho: 460, cuerpo: (_) => Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text('Los pagos y avisos de Shalom de este celular se revisarán solo en ${s.tienda!['nombre']}. Usa las cuentas de esta tienda en el celular.', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 12), CampoTexto('Nombre del celular', nombre, foco: true, max: 40), const SizedBox(height: 18),
    BotonEspera('Continuar', alTocar: () async { r = Mapa.from(await s.s.rpc('vincular_telefono', {'p_tienda': s.id, 'p_nombre': nombre.text.trim()}) as Map); if (c.mounted) Navigator.pop(c, true); }),
  ])));
  if (si != true || r == null || !c.mounted) return;
  final listo = await abrirPanel<bool>(c, titulo: 'Vincular celular', ancho: 500, cuerpo: (_) => _Codigo(r!));
  if (listo == true && c.mounted) avisar(c, 'Celular vinculado');
}

class _Codigo extends StatefulWidget {
  const _Codigo(this.r);
  final Mapa r;
  @override
  State<_Codigo> createState() => _CodigoState();
}

class _CodigoState extends State<_Codigo> {
  Timer? reloj;
  @override
  void initState() {
    super.initState();
    reloj = Timer.periodic(const Duration(seconds: 3), (_) async {
      try {
        final f = (await Alcance.leer(context).s.leer('telefonos_pago', campos: columnasTelefono, iguales: {'id': widget.r['id']})).firstOrNull;
        if (mounted && f?['vinculado_at'] != null) { reloj?.cancel(); Navigator.pop(context, true); }
      } catch (_) {/* se vuelve a mirar en 3 segundos */}
    });
  }
  @override
  void dispose() { reloj?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    // El código va después del #: esa parte de la dirección no se manda a ningún servidor.
    final s = Alcance.leer(context), k = '${widget.r['codigo']}', enlace = '$paginaApp#$k', codigo = '${k.substring(0, 4)} ${k.substring(4)}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('En el celular de la tienda, abre Percha Cobros y toca «Escanear el código QR».', style: TextStyle(fontSize: 16.5)), const SizedBox(height: 16),
      Center(child: CodigoQr(enlace, nombre: 'Código QR para vincular el celular')), const SizedBox(height: 14),
      const Text('¿Todavía no tiene la app? Escanéalo con la cámara del celular y te lleva a instalarla.', textAlign: TextAlign.center, style: TextStyle(color: Tinte.tenue)), const Divider(height: 34),
      Row(children: [const Expanded(child: Text('O escribe este código en la app')), const SizedBox(width: 12), Semantics(label: 'Código ${k.split('').join(' ')}', excludeSemantics: true, child: SelectableText(codigo, style: titular(24)))]),
      if (defaultTargetPlatform == TargetPlatform.android) ...[const SizedBox(height: 14), OutlinedButton.icon(onPressed: () => s.abrir(Uri.parse(enlace)), icon: const Icon(Icons.phone_android), label: const Text('Vincular este mismo celular'))],
      const SizedBox(height: 20), const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Esperando(), SizedBox(width: 10), Flexible(child: Text('Esperando al celular. Vale 15 minutos y una sola vez.', style: TextStyle(color: Tinte.tenue)))]),
    ]);
  }
}

/// El QR para que el cliente pague en el mostrador. Devuelve quién pagó, o un mapa vacío si se confirmó a mano.
Future<Mapa?> cobrarConQr(BuildContext c, String medio, double monto) => abrirPanel<Mapa>(c, titulo: medio == 'transferencia' ? 'Transferencia de ${soles(monto)}' : 'Paga ${soles(monto)} con ${_app(medio)}', ancho: 420, cuerpo: (_) => _Qr(medio, monto));

class _Qr extends StatefulWidget {
  const _Qr(this.medio, this.monto);
  final String medio;
  final double monto;
  @override
  State<_Qr> createState() => _QrState();
}

class _QrState extends State<_Qr> {
  late final Sesion s = Alcance.leer(context);
  Timer? reloj;
  String? espera;
  bool escucha = false;

  @override
  void initState() { super.initState(); _empezar(); }

  Future<void> _empezar() async {
    try {
      if (await s.s.rpc('hay_telefono', {'p_tienda': s.id}) != true) return;
      espera = await s.s.rpc('esperar_pago', {'p_tienda': s.id, 'p_monto': widget.monto}) as String?;
      if (!mounted) return _dejar();
      setState(() => escucha = true);
      reloj = Timer.periodic(const Duration(seconds: 2), (_) => _mirar());
      await _mirar();
    } catch (_) {/* sin celular se confirma a mano */}
  }

  Future<void> _mirar() async {
    try {
      final r = await s.s.rpc('ver_espera', {'p_id': espera});
      if (!mounted || r is! Map || r['estado'] != 'pagado') return;
      reloj?.cancel();
      espera = null;
      sonar();
      Navigator.pop(context, Mapa.from(r));
    } catch (_) {/* se vuelve a mirar en 2 segundos */}
  }

  void _dejar() { reloj?.cancel(); if (espera != null) s.s.rpc('cancelar_espera', {'p_id': espera}).ignore(); espera = null; }
  @override
  void dispose() { _dejar(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final banco = widget.medio == 'transferencia', qr = s.web['${widget.medio}_qr'] as String?, numero = banco ? '' : '${s.web[widget.medio] ?? ''}', cuentas = banco ? leerCuentas(s.web['cuenta_bancaria']) : const <Cuenta>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (banco) ...[
        if (cuentas.isEmpty) const Aviso('Pon tus cuentas en Mi web, Entregas y pagos, para mostrarlas aquí.', clase: 'info'),
        for (final c in cuentas) Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [if (c.banco.isNotEmpty) Text(c.banco, style: const TextStyle(color: Tinte.tenue)), if (c.numero.isNotEmpty) SelectableText(c.numero, style: titular(20)), if (c.cci.isNotEmpty) SelectableText('CCI ${c.cci}')])),
        if ('${s.web['titular_pago'] ?? ''}'.isNotEmpty) Text('A nombre de ${s.web['titular_pago']}', style: const TextStyle(color: Tinte.tenue)),
      ] else if (qr != null) Center(child: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Tinte.linea), borderRadius: BorderRadius.circular(12)), child: SizedBox(width: 270, height: 270, child: Image.network(Archivos.url(qr), fit: BoxFit.contain, semanticLabel: 'QR de ${_app(widget.medio)}', errorBuilder: (_, _, _) => const Center(child: Text('El QR no cargó. Pueden pagar con el número.', textAlign: TextAlign.center))))))
      else Aviso('Sube tu QR en Mi web, Entregas y pagos.${numero.isEmpty ? '' : ' También pueden pagar al $numero.'}', clase: 'info'),
      const SizedBox(height: 14), Text(soles(widget.monto), textAlign: TextAlign.center, style: titular(34)), if (numero.isNotEmpty && qr != null) Text(numero, textAlign: TextAlign.center, style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
      if (escucha) const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Esperando(), SizedBox(width: 10), Flexible(child: Text('Esperando el pago. Se confirma solo.', style: TextStyle(fontWeight: FontWeight.w600)))])
      else const Text('Cuando veas el pago en tu celular, confírmalo aquí.', textAlign: TextAlign.center, style: TextStyle(color: Tinte.tenue)),
      const SizedBox(height: 16), escucha ? OutlinedButton(onPressed: () => Navigator.pop(context, <String, dynamic>{}), child: const Text('Ya lo vi en mi celular')) : FilledButton(onPressed: () => Navigator.pop(context, <String, dynamic>{}), child: const Text('Ya pagó')),
    ]);
  }
}
