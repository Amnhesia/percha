/// La caja de cada persona: abrir, mover dinero, cerrar contando el efectivo.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';

Future<bool> abrirCaja(BuildContext c) async {
  final s = Alcance.leer(c), monto = TextEditingController();
  if (!s.activa) { avisar(c, 'La tienda está suspendida.', mal: true); return false; }
  return await abrirPanel<bool>(c, titulo: s.variosLocales ? 'Abrir caja en ${s.local!['nombre']}' : 'Abrir caja', ancho: 400, cuerpo: (_) => Builder(builder: (c) {
    Future<void> abrir() async {
      try { await s.s.rpc('abrir_caja', {'p_tienda': s.id, 'p_monto': leerMonto(monto.text) ?? 0, 'p_local': s.localId}); }
      on ErrorServidor catch (e) {
        if (!e.sinRed) rethrow;
        s.seCorto();
        throw ErrorServidor('Sin internet no se puede abrir la caja. Vende igual: ábrela cuando vuelva la conexión y las ventas se envían.');
      }
      await s.refrescarCaja();
      s.volver().ignore();          // las ventas en efectivo hechas sin internet esperaban esto
      if (c.mounted) { Navigator.pop(c, true); avisar(c, 'Caja abierta'); }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CampoMonto('Efectivo para dar vuelto', monto, foco: true, ayuda: 'Lo que hay en el cajón antes de empezar. Puede ser cero.', alEnviar: (_) => intentar(c, abrir)), const SizedBox(height: 18), BotonEspera('Abrir caja', alTocar: abrir),
    ]);
  })) ?? false;
}

class PantallaCaja extends StatefulWidget {
  const PantallaCaja({super.key});
  @override
  State<PantallaCaja> createState() => _PantallaCajaState();
}

class _PantallaCajaState extends State<PantallaCaja> {
  int vuelta = 0;

  Future<void> _mover(String tipo) async {
    final s = Alcance.leer(context), monto = TextEditingController(), concepto = TextEditingController(), entra = tipo == 'ingreso';
    final ok = await abrirPanel<bool>(context, titulo: entra ? 'Entra efectivo' : 'Sale efectivo', ancho: 420, cuerpo: (_) => Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CampoMonto('Monto', monto, foco: true), const SizedBox(height: 14), CampoTexto('Concepto', concepto, max: 120, pista: entra ? 'Sencillo para vuelto' : 'Pago de movilidad'), const SizedBox(height: 18),
      BotonEspera('Registrar', alTocar: () async { await s.s.rpc('mover_caja', {'p_tienda': s.id, 'p_tipo': tipo, 'p_monto': leerMonto(monto.text) ?? 0, 'p_concepto': concepto.text}); if (c.mounted) Navigator.pop(c, true); }),
    ])));
    if (ok == true && mounted) setState(() => vuelta++);
  }

  Future<void> _cerrar(Mapa caja, double esperado) async {
    final s = Alcance.leer(context), nota = TextEditingController(), cant = <double, int>{};
    var porPiezas = false;
    final contado = TextEditingController();
    final r = await abrirPanel<Mapa>(context, titulo: 'Cerrar caja', ancho: 460, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) {
      final suma = porPiezas ? redondear(cant.entries.fold(0.0, (a, e) => a + e.key * e.value)) : leerMonto(contado.text);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Opciones(porPiezas, const {false: 'Escribir el total', true: 'Contar billetes y monedas'}, (v) => pintar(() => porPiezas = v)), const SizedBox(height: 16),
        if (!porPiezas) CampoMonto('Efectivo contado', contado, foco: true, alCambiar: (_) => pintar(() {}))
        else Campos([for (final d in const [200.0, 100.0, 50.0, 20.0, 10.0, 5.0, 2.0, 1.0, .5, .2, .1]) Row(children: [SizedBox(width: 70, child: Text(soles(d), style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: cifras))), Expanded(child: TextField(keyboardType: TextInputType.number, inputFormatters: soloDigitos, textAlign: TextAlign.center, decoration: InputDecoration(isDense: true, hintText: '0', semanticCounterText: 'Cantidad de ${soles(d)}'), onChanged: (v) => pintar(() => cant[d] = int.tryParse(v) ?? 0)))])], minimo: 170),
        const SizedBox(height: 16), CampoTexto('Nota (opcional)', nota, max: 300), const SizedBox(height: 16),
        Renglon('Contaste', suma == null ? '–' : soles(suma), fuerte: true), const SizedBox(height: 14),
        BotonEspera('Cerrar caja', alTocar: suma == null ? null : () async { final x = Mapa.from(await s.s.rpc('cerrar_caja', {'p_caja': caja['id'], 'p_contado': suma, 'p_nota': nota.text}) as Map); if (c.mounted) Navigator.pop(c, x); }),
      ]);
    }));
    if (r == null || !mounted) return;
    await s.refrescarCaja();
    if (!mounted) return;
    setState(() => vuelta++);
    final dif = redondear(decimal(r['contado']) - decimal(r['esperado']));
    await abrirPanel<void>(context, titulo: 'Caja cerrada', ancho: 420, cuerpo: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Renglon('Debía haber', soles(decimal(r['esperado']))), Renglon('Contaste', soles(decimal(r['contado']))), const SizedBox(height: 12),
      Aviso(dif == 0 ? 'Cuadró exacto.' : (dif > 0 ? 'Sobran ${soles(dif)}.' : 'Faltan ${soles(-dif)}.'), clase: dif == 0 ? 'bien' : (dif > 0 ? 'alerta' : 'mal')), const SizedBox(height: 16), FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Listo')),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), caja = s.caja;
    return Pantalla(titulo: 'Caja', hijos: [
      if (caja == null) Hoja(hijo: Vacio(silueta: 'casaca', texto: 'Tu caja está cerrada. Ábrela para cobrar en efectivo y saber cuánto debe haber al final del día.', accion: s.activa ? FilledButton(onPressed: () => abrirCaja(context), child: const Text('Abrir caja')) : null))
      else Leer<List<Mapa>>(key: ValueKey(caja['id']), vuelta: vuelta, que: (s) => s.s.leer('caja_movimientos', iguales: {'caja_id': caja['id']}, orden: 'id', desc: true), ver: (_, l, _) {
        final porMedio = <String, double>{};
        for (final m in l) { porMedio['${m['medio']}'] = redondear((porMedio['${m['medio']}'] ?? 0) + decimal(m['monto'])); }
        final efectivo = redondear(decimal(caja['monto_inicial']) + (porMedio['efectivo'] ?? 0));
        final resumen = Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Efectivo que debe haber', style: TextStyle(color: Tinte.tenue)), Text(soles(efectivo), style: titular(38).copyWith(fontFeatures: cifras)), Text('Abierta desde ${momento(caja['abierta_at'])} con ${soles(decimal(caja['monto_inicial']))}', style: const TextStyle(color: Tinte.tenue)), const Divider(height: 28),
          for (final e in porMedio.entries.toList()..sort((a, b) => b.value.compareTo(a.value))) Renglon(nombresMedio[e.key] ?? e.key, soles(e.value)), if (porMedio.isEmpty) const Text('Sin movimientos todavía.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 18),
          Wrap(spacing: 10, runSpacing: 10, children: [OutlinedButton(onPressed: () => _mover('ingreso'), child: const Text('Entra efectivo')), OutlinedButton(onPressed: () => _mover('egreso'), child: const Text('Sale efectivo')), FilledButton(onPressed: () => _cerrar(caja, efectivo), child: const Text('Cerrar caja'))]),
        ]));
        final movs = Hoja(titulo: 'Movimientos', relleno: 0, hijo: Padding(padding: const EdgeInsets.only(top: 10), child: l.isEmpty ? const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 24), child: Text('Aquí verás cada cobro.', style: TextStyle(color: Tinte.tenue))) : Column(children: [
          for (final m in l) Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9), child: Row(children: [Expanded(child: Dos('${m['concepto']}', '${nombresMedio[m['medio']] ?? m['medio']}, ${momento(m['created_at'])}')), Text(decimal(m['monto']) < 0 ? '−${soles(-decimal(m['monto']))}' : soles(decimal(m['monto'])), style: TextStyle(fontWeight: FontWeight.w700, color: decimal(m['monto']) < 0 ? Tinte.mal : Tinte.tinta, fontFeatures: cifras))])),
        ])));
        return LayoutBuilder(builder: (_, m) => m.maxWidth < 860 ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [resumen, const SizedBox(height: 18), movs]) : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 4, child: resumen), const SizedBox(width: 20), Expanded(flex: 5, child: movs)]));
      }),
      const SizedBox(height: 22),
      Hoja(titulo: s.esAdmin ? 'Cajas del equipo' : 'Mis cajas anteriores', relleno: 0, hijo: Padding(padding: const EdgeInsets.only(top: 10), child: Leer<(List<Mapa>, List<Mapa>)>(vuelta: '$vuelta${caja?['id']}', alto: 90, que: (s) async {
        final r = await Future.wait([s.s.leer('cajas', iguales: {'tienda_id': s.id}, orden: 'abierta_at', desc: true, limite: 40), s.s.leer('miembros', campos: 'user_id,nombre', iguales: {'tienda_id': s.id})]);
        return (r[0], r[1]);
      }, ver: (_, d, _) {
        final l = [for (final x in d.$1) if (x['id'] != caja?['id']) x];
        if (l.isEmpty) return const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 24), child: Text('Todavía no hay cierres.', style: TextStyle(color: Tinte.tenue)));
        return Column(children: [for (final x in l) () {
          final abierta = x['cerrada_at'] == null, dif = redondear(decimal(x['contado']) - decimal(x['esperado']));
          return Fila(alTocar: () => _verCaja(x), celdas: [
            Dos('${d.$2.where((m) => m['user_id'] == x['user_id']).firstOrNull?['nombre'] ?? 'Plataforma'}', '${momento(x['abierta_at'])}${abierta ? '' : ' a ${momento(x['cerrada_at'])}'}'), Dos(abierta ? 'Sigue abierta' : 'Contó ${soles(decimal(x['contado']))}', x['nota'] as String?),
            Align(alignment: Alignment.centerLeft, child: abierta ? const Estado('Abierta', 'info') : Estado(dif == 0 ? 'Cuadró' : (dif > 0 ? 'Sobró ${soles(dif)}' : 'Faltó ${soles(-dif)}'), dif == 0 ? 'bien' : (dif > 0 ? 'alerta' : 'mal'))),
          ]);
        }()]);
      }))),
    ]);
  }

  Future<void> _verCaja(Mapa x) => abrirPanel(context, titulo: 'Movimientos de la caja', cuerpo: (_) => Leer<List<Mapa>>(que: (s) => s.s.leer('caja_movimientos', iguales: {'caja_id': x['id']}, orden: 'id'), ver: (_, l, _) {
    final s = Alcance.leer(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Renglon('Empezó con', soles(decimal(x['monto_inicial']))), for (final m in l) Renglon('${m['concepto']} (${(nombresMedio[m['medio']] ?? '${m['medio']}').toLowerCase()})', decimal(m['monto']) < 0 ? '−${soles(-decimal(m['monto']))}' : soles(decimal(m['monto']))),
      const Divider(height: 24), if (x['cerrada_at'] != null) ...[Renglon('Efectivo esperado', soles(decimal(x['esperado']))), Renglon('Efectivo contado', soles(decimal(x['contado'])), fuerte: true)]
      else if (s.esAdmin) BotonEspera('Cerrar esta caja', tenue: true, alTocar: () async {
        final t = await pedirTexto(context, titulo: 'Cerrar la caja de otra persona', etiqueta: 'Efectivo contado', si: 'Cerrar', minimo: 1);
        final n = t == null ? null : leerMonto(t);
        if (n == null) return;
        await s.s.rpc('cerrar_caja', {'p_caja': x['id'], 'p_contado': n, 'p_nota': 'Cerrada por ${s.nombre}'});
        if (mounted) { Navigator.of(context, rootNavigator: true).pop(); setState(() => vuelta++); }
      }),
    ]);
  }));
}
