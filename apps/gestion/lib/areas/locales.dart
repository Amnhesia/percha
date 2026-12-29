/// Los locales de la tienda y los traslados de prendas entre ellos.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/matriz.dart';
import '../sesion.dart';
import '../tema.dart';
import 'ajustes.dart' show CampoDistrito;
import 'guias.dart' show guiaDe;

String? _n(TextEditingController t) => t.text.trim().isEmpty ? null : t.text.trim();

class AjustesLocales extends StatelessWidget {
  const AjustesLocales({super.key});

  Future<void> _editar(BuildContext c, Mapa? l) async {
    final s = Alcance.leer(c), nombre = TextEditingController(text: '${l?['nombre'] ?? ''}'), direccion = TextEditingController(text: '${l?['direccion'] ?? ''}'), telefono = TextEditingController(text: '${l?['telefono'] ?? ''}'), codigo = TextEditingController(text: '${l?['codigo_sunat'] ?? '0000'}');
    var ubigeo = l?['ubigeo'] as String?, distrito = '', activo = l?['activo'] != false;
    if (ubigeo != null) { final u = (await s.s.leer('ubigeos', iguales: {'codigo': ubigeo})).firstOrNull; if (u != null) distrito = enTitulo('${u['distrito']}, ${u['provincia']}, ${u['departamento']}'); }
    if (!c.mounted) return;
    final ok = await abrirPanel<bool>(c, titulo: l == null ? 'Agregar local' : 'Editar local', ancho: 520, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CampoTexto('Nombre', nombre, foco: true, max: 60, pista: 'Gamarra 2'), const SizedBox(height: 14), CampoTexto('Dirección', direccion, max: 200), const SizedBox(height: 14),
      CampoDistrito(distrito, (cod, d) => pintar(() { ubigeo = cod; distrito = d; })), const SizedBox(height: 14),
      Campos([CampoTexto('Teléfono', telefono, teclado: TextInputType.phone, max: 30), if (!s.personal) CampoTexto('Código SUNAT del local', codigo, teclado: TextInputType.number, max: 4, formatos: soloDigitos, ayuda: '0000 es tu domicilio fiscal. Los demás están en tu ficha RUC.')], minimo: 200),
      if (l != null && l['principal'] != true) ...[const SizedBox(height: 10), Interruptor('Local abierto', activo, (v) => pintar(() => activo = v), nota: 'Para cerrarlo no debe quedar ninguna prenda')], const SizedBox(height: 18),
      BotonEspera('Guardar local', alTocar: () async {
        await s.s.rpc('guardar_local', {'p_tienda': s.id, 'p_datos': {'id': l?['id'], 'nombre': nombre.text.trim(), 'direccion': _n(direccion), 'ubigeo': ubigeo, 'telefono': _n(telefono), 'codigo_sunat': codigo.text.padLeft(4, '0'), 'activo': activo}});
        if (c.mounted) Navigator.pop(c, true);
      }),
    ])));
    if (ok == true && c.mounted) { await intentar(c, () => s.refrescarLocales(), listo: 'Local guardado'); if (c.mounted) s.refrescarPrendas().ignore(); }
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    int hay(Object? l) => s.prendas.fold(0, (a, p) => a + p.variantes.fold(0, (b, v) => b + (v.porLocal['$l']?.$1 ?? 0)));
    return Hoja(titulo: 'Locales', nota: 'Cada local lleva su propio stock y su propia caja.', relleno: 0, accion: s.activa ? Padding(padding: const EdgeInsets.only(right: 6), child: FilledButton.icon(onPressed: () => _editar(context, null), icon: const Icon(Icons.add, size: 20), label: const Text('Agregar'))) : null, hijo: Padding(padding: const EdgeInsets.only(top: 14), child: Column(children: [
      for (final l in s.locales) Fila(alTocar: s.activa ? () => _editar(context, l) : null, celdas: [
        Dos('${l['nombre']}', '${l['direccion'] ?? 'Sin dirección'}'), Text('${hay(l['id'])} prendas'),
        Align(alignment: Alignment.centerLeft, child: l['principal'] == true ? const Estado('Principal', 'info') : Estado(l['activo'] == false ? 'Cerrado' : 'Abierto', l['activo'] == false ? 'mal' : 'bien')),
      ]),
      if (!s.variosLocales) const Padding(padding: EdgeInsets.fromLTRB(20, 14, 20, 22), child: Align(alignment: Alignment.centerLeft, child: Text('Con un solo local no cambia nada. Al agregar otro podrás elegir dónde trabajas, trasladar prendas y asignar a tu equipo.', style: TextStyle(color: Tinte.tenue)))),
    ])));
  }
}

/// Mover prendas de un local a otro.
class PantallaTraslados extends StatefulWidget {
  const PantallaTraslados({super.key});
  @override
  State<PantallaTraslados> createState() => _PantallaTrasladosState();
}

class _PantallaTrasladosState extends State<PantallaTraslados> {
  final prendas = <Prenda>[];
  final cantidades = <String, int?>{};
  final nota = TextEditingController();
  String? desde, hacia;
  int vuelta = 0;

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), abiertos = [for (final l in s.locales) if (l['activo'] != false) l], de = desde ?? s.localId!, a = hacia ?? abiertos.where((l) => l['id'] != de).firstOrNull?['id'] as String?;
    int libre(Variante v) { final x = v.porLocal[de]; return x == null ? 0 : x.$1 - x.$2; }
    final mal = [for (final p in prendas) for (final v in p.variantes) if ((cantidades[v.id] ?? 0) > libre(v)) v], unidades = prendas.fold(0, (n, p) => n + p.variantes.fold(0, (m, v) => m + (cantidades[v.id] ?? 0)));
    return Pantalla(titulo: 'Traslados', nota: 'Mueve prendas de un local a otro.', hijos: [
      if (!s.variosLocales || a == null) const Hoja(hijo: Vacio(texto: 'Necesitas al menos dos locales abiertos. Agrégalos en Ajustes, Locales.')) else
      Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Campos([
          Elegir('Salen de', de, {for (final l in abiertos) '${l['id']}': '${l['nombre']}'}, (v) => setState(() { desde = v; if (hacia == v) hacia = null; })),
          Elegir('Llegan a', a, {for (final l in abiertos) if (l['id'] != de) '${l['id']}': '${l['nombre']}'}, (v) => setState(() => hacia = v)),
        ]), const SizedBox(height: 16),
        Autocomplete<Prenda>(
          key: ValueKey(prendas.length), displayStringForOption: (_) => '',
          optionsBuilder: (t) => s.prendas.where((p) => !prendas.contains(p) && p.variantes.any((v) => libre(v) > 0) && (t.text.trim().isEmpty || coincide('${p.nombre} ${p.codigo}', t.text))).take(8),
          onSelected: (p) => setState(() => prendas.insert(0, p)),
          fieldViewBuilder: (_, c, f, _) => TextField(controller: c, focusNode: f, decoration: const InputDecoration(labelText: 'Busca la prenda que vas a mover', prefixIcon: Icon(Icons.search))),
          optionsViewBuilder: (_, al, op) => Align(alignment: Alignment.topLeft, child: Material(elevation: 6, borderRadius: BorderRadius.circular(8), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460, maxHeight: 340), child: ListView(padding: EdgeInsets.zero, shrinkWrap: true, children: [for (final p in op) ListTile(title: Text(p.nombre), subtitle: Text('${p.codigo}, ${p.variantes.fold(0, (n, v) => n + math0(libre(v)))} para mover'), onTap: () => al(p))])))),
        ),
        for (final p in prendas) ...[
          const Divider(height: 30), Row(children: [Expanded(child: Text(p.nombre, style: titular(17))), IconButton(tooltip: 'Quitar del traslado', onPressed: () => setState(() { prendas.remove(p); for (final v in p.variantes) { cantidades.remove(v.id); } }), icon: const Icon(Icons.close))]), const SizedBox(height: 8),
          Matriz(colores: p.colores, tallas: p.tallas, celda: (t, c) { final v = p.variante(t, c); return v == null || libre(v) <= 0 ? const Center(child: Text('–')) : CeldaNumero(etiqueta: 'Mover de talla $t $c, hay ${libre(v)}', valor: cantidades[v.id], vacio: 'de ${libre(v)}', resaltar: (cantidades[v.id] ?? 0) > libre(v), alCambiar: (n) => setState(() => cantidades[v.id] = n)); }),
        ],
        if (prendas.isNotEmpty) ...[
          const SizedBox(height: 18), CampoTexto('Nota (opcional)', nota, max: 300, pista: 'Lo lleva Carlos'), const SizedBox(height: 14),
          if (mal.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Aviso('No hay tantas de talla ${mal.first.talla} ${mal.first.color.toLowerCase()}: solo ${libre(mal.first)}.')),
          Align(alignment: Alignment.centerRight, child: BotonEspera(unidades == 0 ? 'Escribe las cantidades' : 'Trasladar $unidades ${unidades == 1 ? 'prenda' : 'prendas'}', icono: Icons.swap_horiz, alTocar: unidades == 0 || mal.isNotEmpty ? null : () async {
            await s.s.rpc('trasladar', {'p_tienda': s.id, 'p_desde': de, 'p_hacia': a, 'p_nota': nota.text, 'p_items': [for (final p in prendas) for (final v in p.variantes) if ((cantidades[v.id] ?? 0) > 0) {'variante_id': v.id, 'cantidad': cantidades[v.id]}]});
            await s.refrescarPrendas();
            if (!context.mounted) return;
            avisar(context, 'Listo: $unidades en ${s.nombreLocal(a)}');
            setState(() { prendas.clear(); cantidades.clear(); nota.clear(); vuelta++; });
          })),
        ],
      ])),
      const SizedBox(height: 20),
      Hoja(titulo: 'Traslados anteriores', relleno: 0, hijo: Padding(padding: const EdgeInsets.only(top: 10), child: Leer<List<Mapa>>(vuelta: vuelta, alto: 90, que: (s) => s.s.leer('traslados', iguales: {'tienda_id': s.id}, orden: 'created_at', desc: true, limite: 40), ver: (_, l, _) => l.isEmpty
        ? const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 24), child: Text('Todavía no hay traslados.', style: TextStyle(color: Tinte.tenue)))
        : Column(children: [for (final t in l) Fila(alTocar: () => _detalle(context, t), celdas: [Dos('${s.nombreLocal(t['desde_id'])} a ${s.nombreLocal(t['hacia_id'])}', momento(t['created_at'])), Text('${t['unidades']} prendas'), Text('${t['nota'] ?? ''}', style: const TextStyle(color: Tinte.tenue))])])))),
    ]);
  }

  static int math0(int n) => n > 0 ? n : 0;

  Future<void> _detalle(BuildContext c, Mapa t) => abrirPanel(c, titulo: 'Traslado', cuerpo: (p) => Leer<List<Mapa>>(que: (s) => s.s.leer('movimientos_stock', campos: 'cantidad,variantes(talla,color,prendas(nombre))', iguales: {'referencia_id': t['id'], 'local_id': t['hacia_id']}, orden: 'id'), ver: (_, l, _) => Column(children: [
    for (final m in l) () { final v = Mapa.from(m['variantes'] as Map); return Renglon('${(v['prendas'] as Map)['nombre']}, talla ${v['talla']} ${'${v['color']}'.toLowerCase()}', '${m['cantidad']}'); }(),
    if (!Alcance.leer(c).personal) Padding(padding: const EdgeInsets.only(top: 18), child: Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () { Navigator.pop(p); guiaDe(c, traslado: t); }, icon: const Icon(Icons.local_shipping_outlined, size: 20), label: const Text('Guía de remisión')))),
  ])));
}
