/// Cuántos entran a la web, de dónde vienen, qué miran y cuántos terminan comprando.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/graficos.dart';
import '../tema.dart';

const _origen = {'directo': 'Enlace directo', 'instagram': 'Instagram', 'facebook': 'Facebook', 'tiktok': 'TikTok', 'google': 'Google', 'whatsapp': 'WhatsApp', 'otro': 'Otras páginas'};

String visitasTexto(double v) => '${v.round()} ${v.round() == 1 ? 'visita' : 'visitas'}';

class PantallaVisitas extends StatefulWidget {
  const PantallaVisitas({super.key});
  @override
  State<PantallaVisitas> createState() => _PantallaVisitasState();
}

class _PantallaVisitasState extends State<PantallaVisitas> {
  int dias = 30;
  @override
  Widget build(BuildContext context) {
    final hasta = hoyLima(), desde = hasta.subtract(Duration(days: dias - 1));
    return Pantalla(titulo: 'Visitas de tu web', nota: 'Son cuentas por día. No se guarda quién entró.', hijos: [
      Opciones(dias, const {7: '7 días', 30: '30 días', 90: '3 meses', 365: 'Un año'}, (v) => setState(() => dias = v)), const SizedBox(height: 16),
      Leer<Mapa>(vuelta: dias, que: (s) async => Mapa.from(await s.s.rpc('estadisticas_web', {'p_tienda': s.id, 'p_desde': fechaIso(desde), 'p_hasta': fechaIso(hasta)}) as Map), ver: (_, d, _) {
        final visitas = entero(d['visitas']), pasos = [('Entraron', visitas), ('Miraron una prenda', entero(d['vieron'])), ('Pusieron algo en la bolsa', entero(d['bolsa'])), ('Hicieron un pedido', entero(d['pedidos'])), ('Pagaron', entero(d['pagados']))];
        if (visitas == 0 && pasos.every((x) => x.$2 == 0)) return const Hoja(hijo: Vacio(silueta: 'vestido', texto: 'Todavía no hay visitas en estas fechas. Comparte tu web por WhatsApp e Instagram para empezar a medir.'));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 18, children: [
          Hoja(titulo: '$visitas ${visitas == 1 ? 'visita' : 'visitas'}', hijo: BarrasDias([for (final x in listaDe(d['por_dia'])) (DateTime.parse('${x['dia']}T00:00:00Z'), decimal(x['total']))], alto: 180, que: 'Visitas', valor: visitasTexto)),
          Campos([
            Hoja(titulo: 'De la visita a la compra', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              BarrasLista([for (final x in pasos) (x.$1, x.$2.toDouble())], valor: (v) => '${v.round()}${visitas > 0 && v.round() != visitas ? ' (${(v * 100 / visitas).toStringAsFixed(v * 100 / visitas < 10 ? 1 : 0)} %)' : ''}'),
              const SizedBox(height: 14), Renglon('Vendido por la web', soles(decimal(d['vendido'])), fuerte: true), Renglon('Te escribieron por WhatsApp', '${d['whatsapp']}'),
            ])),
            Hoja(titulo: 'De dónde llegan', hijo: BarrasLista([for (final x in listaDe(d['origenes'])) (_origen[x['nombre']] ?? '${x['nombre']}', decimal(x['total']))], valor: (v) => '${v.round()}')),
          ], minimo: 340, separa: 18),
          Hoja(titulo: 'Prendas más vistas', nota: 'Muchas vistas y ningún pedido: revisa el precio, las fotos o las tallas.', relleno: 0, hijo: Padding(padding: const EdgeInsets.only(top: 10), child: Column(children: [
            for (final x in listaDe(d['prendas'])) Fila(celdas: [Dos('${x['nombre']}', null), Text('${x['vistas']} ${entero(x['vistas']) == 1 ? 'vista' : 'vistas'}'), Text(entero(x['pedidas']) == 0 ? 'Sin pedidos' : '${x['pedidas']} pedidas', style: TextStyle(color: entero(x['pedidas']) == 0 ? Tinte.tenue : Tinte.bien))]),
            if (listaDe(d['prendas']).isEmpty) const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 22), child: Align(alignment: Alignment.centerLeft, child: Text('Nadie abrió una prenda en estas fechas.', style: TextStyle(color: Tinte.tenue)))),
          ]))),
        ]);
      }),
    ]);
  }
}
