/// Reportes: qué se vendió, en qué tallas y colores, y cuánto quedó.
library;

import 'package:comun/comun.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/graficos.dart';
import '../piezas/hoja_calculo.dart';
import '../sesion.dart';
import '../tema.dart';

class PantallaReportes extends StatefulWidget {
  const PantallaReportes({super.key});
  @override
  State<PantallaReportes> createState() => _PantallaReportesState();
}

class _PantallaReportesState extends State<PantallaReportes> {
  String rango = 'mes';
  late DateTime desde, hasta;
  @override
  void initState() { super.initState(); _poner('mes'); }

  String? local;
  void _poner(String r) {
    final h = hoyLima();
    rango = r;
    final (a, b) = switch (r) {
      'hoy' => (h, h), 'semana' => (h.subtract(const Duration(days: 6)), h), 'mes' => (DateTime.utc(h.year, h.month), h), 'pasado' => (DateTime.utc(h.year, h.month - 1), DateTime.utc(h.year, h.month, 0)), 'ano' => (DateTime.utc(h.year), h), _ => (desde, hasta),
    };
    desde = a; hasta = b;
  }

  void _excel(Mapa d) {
    List<List<Object?>> f(String k, List<String> c) => [for (final x in listaDe(d[k])) [for (final y in c) y == 'dia' ? fecha(DateTime.parse('${x[y]}')) : (y == 'nombre' ? (nombresMedio[x[y]] ?? x[y]) : decimal(x[y]))]];
    exportarExcel('reporte ${fechaIso(desde)} a ${fechaIso(hasta)}', [
      HojaXlsx('Resumen', const ['Dato', 'Valor'], [['Ventas', decimal(d['ventas'])], ['Sin IGV', decimal(d['sin_igv'])], ['IGV', decimal(d['igv'])], ['Costo de lo vendido', decimal(d['costo'])], ['Ganancia sobre lo vendido', redondear(decimal(d['sin_igv']) - decimal(d['costo']))], ['Gastos', decimal(d['gastos'] ?? 0)], ['Ganancia real', redondear(decimal(d['sin_igv']) - decimal(d['costo']) - decimal(d['gastos'] ?? 0))], ['Por cobrar', decimal(d['por_cobrar'] ?? 0)], ['Devoluciones', decimal(d['devoluciones'])], ['Comprobantes', entero(d['comprobantes'])], ['Unidades', entero(d['unidades'])]]),
      HojaXlsx('Por día', const ['Día', 'Ventas'], f('por_dia', ['dia', 'total'])), HojaXlsx('Prendas', const ['Prenda', 'Unidades', 'Ventas', 'Costo'], f('por_prenda', ['nombre', 'unidades', 'total', 'costo'])),
      HojaXlsx('Tallas', const ['Talla', 'Unidades'], f('por_talla', ['nombre', 'unidades'])), HojaXlsx('Colores', const ['Color', 'Unidades'], f('por_color', ['nombre', 'unidades'])), HojaXlsx('Categorías', const ['Categoría', 'Ventas'], f('por_categoria', ['nombre', 'total'])),
      HojaXlsx('Gastos', const ['Categoría', 'Monto'], [for (final x in listaDe(d['por_gasto'])) [nombresGasto[x['nombre']] ?? x['nombre'], decimal(x['total'])]]), if (listaDe(d['por_local']).length > 1) HojaXlsx('Locales', const ['Local', 'Ventas'], f('por_local', ['nombre', 'total'])),
      HojaXlsx('Medios de pago', const ['Medio', 'Cobrado'], f('por_medio', ['nombre', 'total'])), HojaXlsx('Vendedores', const ['Nombre', 'Ventas', 'Comprobantes'], f('por_vendedor', ['nombre', 'total', 'ventas'])),
    ]);
  }

  @override
  Widget build(BuildContext context) => Pantalla(titulo: 'Reportes', hijos: [
    Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Opciones(rango, const {'hoy': 'Hoy', 'semana': '7 días', 'mes': 'Este mes', 'pasado': 'Mes pasado', 'ano': 'Este año', 'otro': 'Otras fechas'}, (v) => setState(() => _poner(v))),
      if (rango == 'otro') ...[SizedBox(width: 175, child: CampoFecha('Desde', desde, (d) => setState(() => desde = d ?? desde))), SizedBox(width: 175, child: CampoFecha('Hasta', hasta, (d) => setState(() => hasta = d ?? hasta)))],
      if (Alcance.de(context).variosLocales) SizedBox(width: 220, child: Elegir('Local', local ?? '', {'': 'Todos', for (final l in Alcance.de(context).locales) '${l['id']}': '${l['nombre']}'}, (v) => setState(() => local = v == '' ? null : v))),
    ]),
    const SizedBox(height: 18),
    Leer<Mapa>(vuelta: '$desde$hasta$local', que: (s) async => Mapa.from(await s.s.rpc('reporte', {'p_tienda': s.id, 'p_desde': fechaIso(desde), 'p_hasta': fechaIso(hasta), 'p_local': local}) as Map), ver: (_, d, _) => _cuerpo(d)),
  ]);

  /// Lo que queda de verdad: lo ganado en las prendas menos lo que costó tener abierta la tienda.
  Widget _real(Mapa d, double gana) {
    final gastos = decimal(d['gastos'] ?? 0), real = redondear(gana - gastos), cobrar = decimal(d['por_cobrar'] ?? 0);
    return Hoja(titulo: 'Ganancia real', accion: TextButton(onPressed: () => context.go('/ventas/gastos'), child: Text(gastos == 0 ? 'Registrar gastos' : 'Ver gastos')), hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Renglon('Ganancia sobre lo vendido', soles(gana)), Renglon('Gastos de la tienda', gastos == 0 ? soles(0) : '−${soles(gastos)}'), const Divider(height: 22),
      Renglon('Te queda', real < 0 ? '−${soles(-real)}' : soles(real), fuerte: true, color: real < 0 ? Tinte.mal : null),
      if (listaDe(d['por_gasto']).isNotEmpty) ...[const SizedBox(height: 16), BarrasLista([for (final x in listaDe(d['por_gasto'])) (nombresGasto[x['nombre']] ?? '${x['nombre']}', decimal(x['total']))], valor: soles)]
      else const Padding(padding: EdgeInsets.only(top: 8), child: Text('Registra alquiler, sueldos y otros gastos para ver cuánto ganas de verdad.', style: TextStyle(color: Tinte.tenue))),
      if (cobrar > 0) Padding(padding: const EdgeInsets.only(top: 14), child: Aviso('Tus clientes te deben ${soles(cobrar)} de ventas al crédito.', clase: 'info', accion: TextButton(onPressed: () => context.go('/ventas/cobrar'), child: const Text('Ver')))),
    ]));
  }

  Widget _cuerpo(Mapa d) {
    final ventas = decimal(d['ventas']), antes = decimal(d['ventas_antes']), sin = decimal(d['sin_igv']), costo = decimal(d['costo']), gana = redondear(sin - costo), n = entero(d['comprobantes']), u = entero(d['unidades']);
    final cambio = antes <= 0 ? null : ((ventas - antes) * 100 / antes).round();
    Widget kpi(String t, String v, String nota) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: const TextStyle(color: Tinte.tenue)), FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: titular(27).copyWith(fontFeatures: cifras))), Text(nota, style: const TextStyle(fontSize: 14, color: Tinte.tenue))]);
    final hex = <String, String>{for (final p in Alcance.leer(context).prendas) for (final c in p.colores) c.$1: c.$2};
    List<(String, double)> l(String k, String v) => [for (final x in listaDe(d[k])) if (decimal(x[v]) != 0) (nombresMedio[x['nombre']] ?? '${x['nombre']}', decimal(x[v]))];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 18, children: [
      Hoja(accion: null, hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Campos([
          kpi('Ventas', soles(ventas), cambio == null ? 'Sin ventas en el período anterior' : (cambio == 0 ? 'Igual que el período anterior' : '${cambio.abs()} % ${cambio > 0 ? 'más' : 'menos'} que el período anterior')), kpi('Ganancia sobre lo vendido', soles(gana), costo == 0 ? 'Registra el costo de tus prendas para verla bien' : '${sin <= 0 ? 0 : (gana * 100 / sin).round()} % de las ventas sin IGV'),
          kpi('Venta promedio', soles(n == 0 ? 0 : ventas / n), '$n ventas, $u prendas'), kpi('IGV de las ventas', soles(decimal(d['igv'])), decimal(d['devoluciones']) > 0 ? 'Devoluciones por ${soles(decimal(d['devoluciones']))}' : 'Sin devoluciones'),
        ], minimo: 200, separa: 24), const SizedBox(height: 34),
        if (listaDe(d['por_dia']).length > 1) BarrasDias([for (final x in listaDe(d['por_dia'])) (DateTime.parse('${x['dia']}T00:00:00Z'), decimal(x['total']))], alto: 200),
        const SizedBox(height: 10), Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => _excel(d), icon: const Icon(Icons.download_outlined, size: 20), label: const Text('Descargar en Excel'))),
      ])),
      _real(d, gana),
      Campos([
        Hoja(titulo: 'Tallas que más salen', hijo: BarrasLista(l('por_talla', 'unidades'), valor: (v) => '${v.round()}', muestra: (n) => Align(alignment: Alignment.centerLeft, child: TextoTalla(n, t: 17)))),
        Hoja(titulo: 'Colores que más salen', hijo: BarrasLista(l('por_color', 'unidades'), valor: (v) => '${v.round()}', muestra: (n) => Row(children: [Muestra(hex[n] ?? '#808080', t: 17), const SizedBox(width: 8), Flexible(child: Text(n, overflow: TextOverflow.ellipsis))]))),
        Hoja(titulo: 'Cómo pagaron', hijo: BarrasLista(l('por_medio', 'total'), valor: soles)), Hoja(titulo: 'Por categoría', hijo: BarrasLista(l('por_categoria', 'total'), valor: soles)), if (listaDe(d['por_local']).length > 1) Hoja(titulo: 'Por local', hijo: BarrasLista(l('por_local', 'total'), valor: soles)), Hoja(titulo: 'Por vendedor', hijo: BarrasLista(l('por_vendedor', 'total'), valor: soles)),
      ], minimo: 330, separa: 18),
      Hoja(titulo: 'Prendas más vendidas', relleno: 0, hijo: Padding(padding: const EdgeInsets.only(top: 10), child: Column(children: [
        for (final x in listaDe(d['por_prenda'])) Fila(celdas: [Dos('${x['nombre']}', null), Text('${x['unidades']} ${entero(x['unidades']) == 1 ? 'unidad' : 'unidades'}'), Dos(soles(decimal(x['total'])), decimal(x['costo']) > 0 ? 'Costo ${soles(decimal(x['costo']))}' : 'Sin costo registrado')]),
        if (listaDe(d['por_prenda']).isEmpty) const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 24), child: Align(alignment: Alignment.centerLeft, child: Text('Sin ventas en estas fechas.', style: TextStyle(color: Tinte.tenue)))),
      ]))),
    ]);
  }
}
