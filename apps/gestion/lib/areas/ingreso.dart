/// Ingreso de mercadería: llega el lote, se escriben cantidades por talla y color, y el stock sube.
library;

import 'package:comun/comun.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/matriz.dart';
import '../sesion.dart';
import '../tema.dart';

class PantallaIngreso extends StatefulWidget {
  const PantallaIngreso({super.key});
  @override
  State<PantallaIngreso> createState() => _PantallaIngresoState();
}

class _PantallaIngresoState extends State<PantallaIngreso> {
  final proveedor = TextEditingController(), documento = TextEditingController(), nota = TextEditingController();
  final prendas = <Prenda>[];
  final cantidades = <String, int?>{};
  final costos = <String, TextEditingController>{};
  int vuelta = 0;

  void _agregar(Prenda p) => setState(() { if (!prendas.contains(p)) { prendas.insert(0, p); costos[p.id] = TextEditingController(text: p.costo > 0 ? numero2(p.costo) : ''); } });
  int _de(Prenda p) => p.variantes.fold(0, (a, v) => a + (cantidades[v.id] ?? 0));

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), unidades = prendas.fold(0, (a, p) => a + _de(p)), total = prendas.fold(0.0, (a, p) => a + _de(p) * (leerMonto(costos[p.id]!.text) ?? 0));
    return Pantalla(titulo: 'Ingresar mercadería', nota: s.variosLocales ? 'Suma al stock de ${s.local!['nombre']} lo que llegó y guarda su costo.' : 'Suma al stock lo que llegó y guarda su costo.', hijos: [
      if (s.prendas.isEmpty) Hoja(hijo: Vacio(texto: 'Primero agrega las prendas; después registras lo que llega de cada una.', accion: FilledButton(onPressed: () => context.go('/prendas/nueva'), child: const Text('Agregar prenda'))))
      else ...[
        Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Autocomplete<Prenda>(
            displayStringForOption: (p) => p.nombre,
            optionsBuilder: (t) => t.text.trim().isEmpty ? s.prendas.where((p) => !prendas.contains(p)).take(8) : s.prendas.where((p) => !prendas.contains(p) && coincide('${p.nombre} ${p.codigo} ${p.variantes.map((v) => '${v.sku} ${v.barras ?? ''}').join(' ')}', t.text)).take(12),
            onSelected: _agregar,
            fieldViewBuilder: (_, t, f, enviar) => TextField(controller: t, focusNode: f, onSubmitted: (_) => enviar(), decoration: const InputDecoration(hintText: 'Busca la prenda que llegó', prefixIcon: Icon(Icons.search)), onTap: () => t.selection = TextSelection(baseOffset: 0, extentOffset: t.text.length)),
            optionsViewBuilder: (c, elegir, l) => Align(alignment: Alignment.topLeft, child: Material(elevation: 6, borderRadius: BorderRadius.circular(8), color: Colors.white, child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 330, maxWidth: 520), child: ListView(padding: const EdgeInsets.symmetric(vertical: 6), shrinkWrap: true, children: [
              for (final p in l) ListTile(leading: SizedBox(width: 34, height: 42, child: ImagenPrenda(p)), title: Text(p.nombre), subtitle: Text('${p.codigo}, ${p.stock} en stock'), onTap: () => elegir(p))])))),
          ),
          for (final p in prendas) ...[
            const Divider(height: 34),
            Row(children: [
              SizedBox(width: 44, height: 54, child: ImagenPrenda(p)), const SizedBox(width: 12), Expanded(child: Dos(p.nombre, '${_de(p)} unidades')),
              SizedBox(width: 150, child: CampoMonto('Costo de cada una', costos[p.id]!, alCambiar: (_) => setState(() {}))), IconButton(tooltip: 'Quitar del ingreso', onPressed: () => setState(() { prendas.remove(p); for (final v in p.variantes) { cantidades.remove(v.id); } }), icon: const Icon(Icons.close)),
            ]), const SizedBox(height: 10),
            Matriz(colores: p.colores, tallas: p.tallas, celda: (t, c) { final v = p.variante(t, c); return v == null ? const Center(child: Text('–')) : CeldaNumero(etiqueta: 'Llegaron de talla $t $c', valor: cantidades[v.id], vacio: '0', alCambiar: (n) => setState(() => cantidades[v.id] = n)); }),
          ],
          if (prendas.isNotEmpty) ...[
            const Divider(height: 34),
            Campos([CampoTexto('Proveedor', proveedor, max: 120), CampoTexto('Factura o guía del proveedor', documento, max: 40), CampoTexto('Nota', nota, max: 300)]), const SizedBox(height: 16),
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 12, children: [
              Text('$unidades unidades, ${soles(total)}', style: titular(20)),
              BotonEspera('Registrar ingreso', icono: Icons.move_to_inbox_outlined, alTocar: unidades == 0 ? null : () async {
                await s.s.rpc('ingresar_mercaderia', {'p_tienda': s.id, 'p_datos': {'proveedor': proveedor.text, 'documento': documento.text, 'nota': nota.text, 'local_id': s.localId}, 'p_items': [for (final p in prendas) for (final v in p.variantes) if ((cantidades[v.id] ?? 0) > 0) {'variante_id': v.id, 'cantidad': cantidades[v.id], 'costo': leerMonto(costos[p.id]!.text) ?? 0}]});
                await s.refrescarPrendas();
                if (!context.mounted) return;
                avisar(context, 'Ingreso registrado: $unidades unidades');
                setState(() { prendas.clear(); cantidades.clear(); costos.clear(); proveedor.clear(); documento.clear(); nota.clear(); vuelta++; });
              }),
            ]),
          ],
        ])),
        const SizedBox(height: 22),
        Hoja(titulo: 'Últimos ingresos', relleno: 0, hijo: Padding(padding: const EdgeInsets.only(top: 12), child: Leer<List<Mapa>>(vuelta: vuelta, alto: 100, que: (s) => s.s.leer('ingresos', iguales: {'tienda_id': s.id}, orden: 'created_at', desc: true, limite: 20), ver: (_, l, _) => l.isEmpty
          ? const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 24), child: Text('Todavía no registras ingresos.', style: TextStyle(color: Tinte.tenue)))
          : Column(children: [for (final x in l) Fila(celdas: [Dos('${x['proveedor'] ?? 'Sin proveedor'}', '${x['documento'] ?? ''}'), Text(momento(x['created_at'])), Dos('${x['unidades']} unidades', soles(decimal(x['total'])))], alTocar: () => _detalle(context, x))])))),
      ],
    ]);
  }

  Future<void> _detalle(BuildContext c, Mapa x) => abrirPanel(c, titulo: '${x['proveedor'] ?? 'Ingreso'}', cuerpo: (_) => Leer<List<Mapa>>(que: (s) => s.s.leer('movimientos_stock', campos: 'cantidad,variantes(talla,color,prendas(nombre))', iguales: {'referencia_id': x['id'], 'tipo': 'ingreso'}, orden: 'id'), ver: (_, l, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text('${momento(x['created_at'])}${x['nota'] == null ? '' : '. ${x['nota']}'}', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 10),
    for (final m in l) () { final v = Mapa.from(m['variantes'] as Map); return Renglon('${(v['prendas'] as Map)['nombre']}, talla ${v['talla']} ${'${v['color']}'.toLowerCase()}', '${m['cantidad']}'); }(),
    const Divider(height: 24), Renglon('Total', soles(decimal(x['total'])), fuerte: true),
  ])));
}
