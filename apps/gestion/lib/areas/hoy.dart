/// Inicio: cómo va el día y qué falta atender. Mientras la tienda se instala, la guía va primero.
library;

import 'package:comun/comun.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/graficos.dart';
import '../piezas/matriz.dart' show fondoStock;
import '../sesion.dart';
import '../tema.dart';
import 'visitas.dart' show visitasTexto;

const pasosMarcha = {
  'datos': ('Completa los datos de la tienda', 'Dirección, distrito y teléfono: salen en tus comprobantes.', '/ajustes'),
  'prendas': ('Agrega tus prendas', 'Con sus tallas, colores, precio y fotos.', '/prendas/nueva'),
  'stock': ('Pon el stock', 'Cuántas tienes de cada talla y color.', '/prendas/ingreso'),
  'plantilla': ('Elige una plantilla y arma tu web', 'Mueve los cuadros, cambia títulos, colores e imágenes.', '/web/diseno'),
  'autorizar': ('Autoriza qué prendas se ven', 'Marca con un check las que quieres mostrar.', '/web'),
  'whatsapp': ('Conecta tu WhatsApp', 'Los mensajes ya vienen escritos.', '/web/whatsapp'),
  'entrega': ('Indica cómo entregas y cobras', 'Recojo, envíos, Yape, Plin o transferencia.', '/web/entregas'),
};

/// La guía en orden: primero la gestión, después la web, al final publicar.
class PuestaEnMarcha extends StatelessWidget {
  const PuestaEnMarcha({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), g = listaDe(s.marcha['gestion']), w = listaDe(s.marcha['web']);
    final hechos = [...g, ...w].where((x) => x['hecho'] == true).length + (s.marcha['publicada_at'] != null ? 1 : 0), total = g.length + w.length + 1;
    Widget paso(Mapa p, bool abierto) {
      final (t, n, r) = pasosMarcha[p['clave']]!;
      final hecho = p['hecho'] == true;
      return InkWell(onTap: abierto ? () => context.go(r) : null, child: Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: Row(children: [
        Icon(hecho ? Icons.check_circle : (abierto ? Icons.radio_button_unchecked : Icons.lock_outline), color: hecho ? Tinte.bien : (abierto ? Tinte.cochinilla : const Color(0xFF9AA7A0)), size: 24, semanticLabel: hecho ? 'Hecho' : (abierto ? 'Pendiente' : 'Todavía no')),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: TextStyle(fontWeight: FontWeight.w600, color: hecho || !abierto ? Tinte.tenue : Tinte.tinta, decoration: hecho ? TextDecoration.lineThrough : null)),
          if (!hecho) Text(n, style: const TextStyle(fontSize: 14, color: Tinte.tenue)),
        ])),
        if (abierto) const Icon(Icons.chevron_right, color: Tinte.tenue),
      ])));
    }
    Widget columna(String n, String t, List<Widget> h) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('$n. $t', style: titular(17)), const SizedBox(height: 6), ...h]);
    return Hoja(titulo: 'Deja tu tienda lista', nota: 'Primero la gestión. Cuando esté completa se abre la web, y al final la publicas.', accion: Padding(padding: const EdgeInsets.only(right: 8, top: 2), child: Text('$hechos de $total', style: titular(17, color: Tinte.cochinilla))), hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: hechos / total, minHeight: 7, color: Tinte.cochinilla, backgroundColor: const Color(0xFFE6ECE8))),
      const SizedBox(height: 20),
      Campos([
        columna('1', 'La gestión', [for (final p in g) paso(p, true)]),
        columna('2', 'La web', [for (final p in w) paso(p, s.gestionLista)]),
        columna('3', 'Publicar', [
          Text(s.webLista ? 'Todo está listo. Al publicar, cualquiera podrá ver tu web y pedir.' : 'Cuando los dos pasos anteriores estén completos podrás publicar tu web.', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
          FilledButton.icon(onPressed: s.webLista ? () => context.go('/web') : null, icon: const Icon(Icons.public, size: 20), label: const Text('Revisar y publicar')),
        ]),
      ], minimo: 290, separa: 30),
    ]));
  }
}

class PantallaHoy extends StatelessWidget {
  const PantallaHoy({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), h = hoyLima();
    const dias = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'], mesesLargos = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'setiembre', 'octubre', 'noviembre', 'diciembre'];
    return Pantalla(titulo: '${dias[h.weekday - 1]} ${h.day} de ${mesesLargos[h.month - 1]}', acciones: [
      if (s.activa) FilledButton.icon(onPressed: () => context.go('/vender'), icon: const Icon(Icons.sell_outlined, size: 20), label: const Text('Vender')),
    ], hijos: [
      if (s.esAdmin && s.marcha['publicada_at'] == null) const Padding(padding: EdgeInsets.only(bottom: 20), child: PuestaEnMarcha()),
      Leer<Mapa>(vuelta: s.vueltaPedidos, que: (s) async => Mapa.from(await s.s.rpc('resumen_hoy', {'p_tienda': s.id}) as Map), ver: (_, d, _) => _Resumen(d)),
      if (s.esAdmin) const Padding(padding: EdgeInsets.only(top: 20), child: _Analisis()),
    ]);
  }
}

class _Resumen extends StatelessWidget {
  const _Resumen(this.d);
  final Mapa d;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), hoy = decimal(d['hoy']), ayer = decimal(d['ayer']), sunat = Mapa.from(d['sunat'] as Map), curvas = listaDe(d['curvas_rotas']);
    final n = entero(d['ventas_hoy']);
    final pendientes = <(String, String, String, String)>[
      if (entero(d['pedidos_nuevos']) > 0) ('${d['pedidos_nuevos']}', entero(d['pedidos_nuevos']) == 1 ? 'pedido nuevo de la web' : 'pedidos nuevos de la web', '/ventas/pedidos', 'alerta'),
      if (entero(d['pedidos_curso']) > 0) ('${d['pedidos_curso']}', 'por entregar o enviar', '/ventas/pedidos', 'info'),
      if (entero(d['pagos_por_asignar'] ?? 0) > 0) ('${d['pagos_por_asignar']}', entero(d['pagos_por_asignar']) == 1 ? 'pago recibido: di de quién es' : 'pagos recibidos: di de quién son', '/ventas/pagos', 'alerta'),
      if (entero(d['facturas_por_emitir'] ?? 0) > 0) ('${d['facturas_por_emitir']}', entero(d['facturas_por_emitir']) == 1 ? 'pedido pagado sin comprobante' : 'pedidos pagados sin comprobante', '/ventas/pedidos', 'alerta'),
      if (entero(d['telefonos_caidos'] ?? 0) > 0) ('!', 'El celular que confirma los pagos dejó de avisar', '/ventas/pagos', 'mal'),
      if (entero(d['avisos_listos'] ?? 0) > 0) ('${d['avisos_listos']}', entero(d['avisos_listos']) == 1 ? 'cliente espera una talla que ya llegó' : 'clientes esperan tallas que ya llegaron', '/prendas/avisos', 'info'),
      if (entero(d['cuotas_vencidas'] ?? 0) > 0) ('${d['cuotas_vencidas']}', entero(d['cuotas_vencidas']) == 1 ? 'cliente con una cuota vencida' : 'clientes con cuotas vencidas', '/ventas/cobrar', 'mal'),
      if (entero(d['separaciones_vencen'] ?? 0) > 0) ('${d['separaciones_vencen']}', entero(d['separaciones_vencen']) == 1 ? 'separación vence pronto o ya venció' : 'separaciones vencen pronto o ya vencieron', '/ventas/separaciones', 'alerta'),
      if (entero(sunat['rechazados']) > 0) ('${sunat['rechazados']}', entero(sunat['rechazados']) == 1 ? 'comprobante rechazado por SUNAT' : 'comprobantes rechazados por SUNAT', '/ventas?ver=rechazado', 'mal'),
      if (entero(sunat['por_enviar']) > 0) ('${sunat['por_enviar']}', 'por enviar a SUNAT', '/ventas?ver=emitido', 'alerta'),
      if (s.esAdmin && entero(d['por_autorizar']) > 0) ('${d['por_autorizar']}', entero(d['por_autorizar']) == 1 ? 'prenda espera tu check para salir en la web' : 'prendas esperan tu check para salir en la web', s.gestionLista ? '/web' : '/prendas?ver=pendiente', 'info'),
      if (s.esAdmin && entero(d['reclamos']) > 0) ('${d['reclamos']}', 'en el libro de reclamaciones sin responder', '/web/reclamos', 'mal'),
    ];
    final ventas = Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(s.esAdmin ? 'Vendido hoy' : 'Tus ventas de hoy', style: const TextStyle(color: Tinte.tenue)),
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(soles(hoy), style: titular(46).copyWith(fontFeatures: cifras))),
      Text('${n == 0 ? 'Todavía sin ventas' : (n == 1 ? '1 venta' : '$n ventas')}. Ayer cerraste en ${soles(ayer)}.', style: const TextStyle(color: Tinte.tenue)),
      const SizedBox(height: 34),
      BarrasDias([for (final x in listaDe(d['dias'])) (DateTime.parse('${x['dia']}T00:00:00Z'), decimal(x['total']))], resaltarUltima: true, alto: 168),
    ]));
    final atender = Hoja(titulo: 'Por atender', relleno: 0, hijo: Padding(padding: const EdgeInsets.fromLTRB(0, 10, 0, 6), child: pendientes.isEmpty
      ? const Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, 26), child: Text('Nada pendiente. Todo está al día.', style: TextStyle(color: Tinte.tenue)))
      : Column(children: [for (final (i, t, r, c) in pendientes) InkWell(onTap: () => context.go(r), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11), child: Row(children: [
          Container(constraints: const BoxConstraints(minWidth: 40), height: 38, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 8), decoration: BoxDecoration(color: tono(c).$2, borderRadius: BorderRadius.circular(8)), child: Text(i, style: titular(18, color: tono(c).$1))),
          const SizedBox(width: 14), Expanded(child: Text(t, style: const TextStyle(fontWeight: FontWeight.w500))), const Icon(Icons.chevron_right, color: Tinte.tenue),
        ])))])));
    return LayoutBuilder(builder: (_, m) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 20, children: [
      if (m.maxWidth < 860) ...[ventas, atender] else Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 8, child: ventas), const SizedBox(width: 20), Expanded(flex: 5, child: atender)]),
      if (curvas.isNotEmpty) Hoja(titulo: 'Curvas rotas', nota: 'Prendas que se siguen ofreciendo, pero ya les faltan tallas.', hijo: Campos([
        for (final x in curvas) InkWell(borderRadius: BorderRadius.circular(8), onTap: s.esAdmin ? () => context.go('/prendas/${x['id']}') : null, child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
          SizedBox(width: 50, height: 62, child: ExcludeSemantics(child: CustomPaint(painter: PintorPrenda('${x['silueta']}', colorDe('${x['color_hex']}'))))), const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${x['nombre']}, ${'${x['color']}'.toLowerCase()}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 6),
            Wrap(spacing: 5, runSpacing: 5, children: [for (final t in listaDe(x['tallas'])) Semantics(label: 'Talla ${t['talla']}, ${t['stock']}', excludeSemantics: true, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: fondoStock(entero(t['stock']), entero(s.tienda!['alerta_stock'])), borderRadius: BorderRadius.circular(5), border: entero(t['stock']) <= 0 ? Border.all(color: Tinte.mal.withValues(alpha: .5)) : null),
              child: Row(mainAxisSize: MainAxisSize.min, children: [TextoTalla('${t['talla']}', t: 14, color: entero(t['stock']) <= 0 ? Tinte.mal : Tinte.tinta), const SizedBox(width: 5), Text('${t['stock']}', style: const TextStyle(fontSize: 13, color: Tinte.tenue))])))]),
          ])),
        ]))),
      ], minimo: 330)),
    ]));
  }
}

/// Cómo va el negocio y la web en los últimos días, sin entrar a los reportes.
class _Analisis extends StatefulWidget {
  const _Analisis();
  @override
  State<_Analisis> createState() => _AnalisisState();
}

class _AnalisisState extends State<_Analisis> {
  int dias = 7;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), hasta = hoyLima(), rango = {'p_tienda': s.id, 'p_desde': fechaIso(hasta.subtract(Duration(days: dias - 1))), 'p_hasta': fechaIso(hasta)};
    return Hoja(titulo: 'Tu negocio y tu web', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Opciones(dias, const {1: 'Hoy', 7: '7 días', 30: '30 días'}, (v) => setState(() => dias = v)), const SizedBox(height: 18),
      Leer<List<Mapa>>(vuelta: '$dias${s.vueltaPedidos}', que: (s) async => [for (final r in await Future.wait([s.s.rpc('reporte', {...rango, 'p_local': null}), s.s.rpc('estadisticas_web', rango)])) Mapa.from(r as Map)], ver: (_, l, _) => _cuerpo(l[0], l[1])),
    ]));
  }

  Widget _cuerpo(Mapa r, Mapa w) {
    final ventas = decimal(r['ventas']), antes = decimal(r['ventas_antes']), costo = decimal(r['costo']), gana = redondear(decimal(r['sin_igv']) - costo - decimal(r['gastos'] ?? 0)), visitas = entero(w['visitas']), pedidos = entero(w['pedidos']);
    final cambio = antes <= 0 ? null : ((ventas - antes) * 100 / antes).round(), n = entero(r['comprobantes']);
    Widget dato(String t, String v, String nota, String ruta) => InkWell(borderRadius: BorderRadius.circular(8), onTap: () => context.go(ruta), child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t, style: const TextStyle(color: Tinte.tenue)), FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: titular(27).copyWith(fontFeatures: cifras))), Text(nota, style: const TextStyle(fontSize: 14, height: 1.3, color: Tinte.tenue)),
    ])));
    final top = listaDe(r['por_prenda']).take(5).toList(), diasWeb = listaDe(w['por_dia']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Campos([
        dato('Vendido', soles(ventas), cambio == null ? '$n ${n == 1 ? 'venta' : 'ventas'}' : (cambio == 0 ? 'Igual que antes' : '${cambio.abs()} % ${cambio > 0 ? 'más' : 'menos'} que antes'), '/ventas/reportes'),
        dato('Ganancia', gana < 0 ? '−${soles(-gana)}' : soles(gana), costo == 0 && ventas > 0 ? 'Registra el costo de tus prendas' : 'Después de IGV, costos y gastos', '/ventas/reportes'),
        dato('Visitas a tu web', '$visitas', '${entero(w['vieron'])} miraron una prenda', '/web/visitas'),
        dato('Pedidos de la web', '$pedidos', '${entero(w['pagados'])} ${entero(w['pagados']) == 1 ? 'pagado' : 'pagados'}', '/ventas/pedidos'),
      ], minimo: 135, separa: 18),
      if (diasWeb.length > 1 && visitas > 0) ...[const SizedBox(height: 24), Text('Visitas por día', style: titular(16)), const SizedBox(height: 26), BarrasDias([for (final x in diasWeb) (DateTime.parse('${x['dia']}T00:00:00Z'), decimal(x['total']))], alto: 110, que: 'Visitas', valor: visitasTexto)],
      if (top.isNotEmpty) ...[const SizedBox(height: 24), Text('Lo que más sale', style: titular(16)), const SizedBox(height: 12), BarrasLista([for (final x in top) ('${x['nombre']}', decimal(x['unidades']))], valor: (v) => '${v.round()} ${v.round() == 1 ? 'unidad' : 'unidades'}')],
      const SizedBox(height: 14),
      Wrap(spacing: 8, children: [TextButton(onPressed: () => context.go('/ventas/reportes'), child: const Text('Ver reportes')), TextButton(onPressed: () => context.go('/web/visitas'), child: const Text('Ver visitas'))]),
    ]);
  }
}
