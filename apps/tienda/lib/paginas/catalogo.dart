import 'package:comun/comun.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../control.dart';
import '../marco_web.dart';

/// Filtra el catálogo. Los filtros viven en la dirección, así un enlace filtrado se puede compartir.
List<Prenda> filtrar(DatosTienda d, Map<String, String> f) {
  final q = f['q'] ?? '', talla = f['talla'], color = f['color'];
  final r = d.prendas.where((p) =>
      (f['categoria'] == null || p.categoriaId == f['categoria']) &&
      (f['para'] == null || p.publico == f['para'] || p.publico == 'unisex') &&
      (f['ofertas'] == null || p.enOferta) &&
      (talla == null && color == null || p.variantes.any((v) => (talla == null || v.talla == talla) && (color == null || v.color == color) && v.stock > 0)) &&
      (q.isEmpty || coincide([p.nombre, p.marca, p.material, p.descripcion, d.categoria(p.categoriaId)?.nombre, ...p.colores.map((c) => c.$1)].whereType<String>().join(' '), q))).toList();
  switch (f['orden']) {
    case 'menor': r.sort((a, b) => a.precioFinal.compareTo(b.precioFinal));
    case 'mayor': r.sort((a, b) => b.precioFinal.compareTo(a.precioFinal));
  }
  return r;
}

class PaginaCatalogo extends StatefulWidget {
  const PaginaCatalogo({super.key, required this.filtros});
  final Map<String, String> filtros;
  @override
  State<PaginaCatalogo> createState() => _PaginaCatalogoState();
}

class _PaginaCatalogoState extends State<PaginaCatalogo> {
  late final texto = TextEditingController(text: widget.filtros['q']);
  int visibles = 24;
  @override
  void didUpdateWidget(PaginaCatalogo o) {
    super.didUpdateWidget(o);
    if (o.filtros.toString() != widget.filtros.toString()) visibles = 24;
    if ((widget.filtros['q'] ?? '') != texto.text) texto.text = widget.filtros['q'] ?? '';
  }

  @override
  void dispose() { texto.dispose(); super.dispose(); }

  void cambiar(Control c, Map<String, String?> x) {
    final f = {...widget.filtros};
    x.forEach((k, v) => v == null || v.isEmpty ? f.remove(k) : f[k] = v);
    context.go(Uri(path: '${c.base}/catalogo', queryParameters: f.isEmpty ? null : f).toString());
  }

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), d = c.datos, f = widget.filtros;
    if (d == null) return MarcoWeb(titulo: 'Catálogo', hijo: const SizedBox());
    final s = c.estilo, r = filtrar(d, f), base = filtrar(d, {...f}..remove('talla')..remove('color'));
    final titulo = f['ofertas'] != null ? 'Ofertas' : d.categoria(f['categoria'])?.nombre ?? nombresPublico[f['para']] ?? 'Catálogo';
    final tallas = {for (final p in base) for (final v in p.variantes) v.talla}.toList()..sort((a, b) => ordenTalla(a) != ordenTalla(b) ? ordenTalla(a).compareTo(ordenTalla(b)) : a.compareTo(b));
    final colores = <String, String>{for (final p in base) for (final x in p.colores) x.$1: x.$2};
    Widget opcion(String n, bool si, VoidCallback f) => FilterChip(label: Text(n), selected: si, onSelected: (_) => f(), showCheckmark: false, selectedColor: s.primario, backgroundColor: s.fondo, side: BorderSide(color: si ? s.primario : s.tenue.withValues(alpha: .5)),
      labelStyle: s.cuerpo(t: 15, peso: 500, color: si ? sobre(s.primario) : s.texto, altura: 1.2), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)));
    return MarcoWeb(titulo: titulo, hijo: LayoutBuilder(builder: (context, m) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(header: true, child: Text(titulo, style: s.titulo('L', disponible: m.maxWidth))), const SizedBox(height: 20),
      Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(width: m.maxWidth < 560 ? m.maxWidth : 340, child: TextField(controller: texto, textInputAction: TextInputAction.search, onSubmitted: (v) => cambiar(c, {'q': v.trim()}),
          decoration: InputDecoration(hintText: 'Busca por prenda, color o marca', prefixIcon: const Icon(Icons.search), isDense: true, suffixIcon: texto.text.isEmpty ? null : IconButton(tooltip: 'Borrar búsqueda', icon: const Icon(Icons.close), onPressed: () => cambiar(c, {'q': null}))))),
        if (d.conPrecios) DropdownMenu<String>(initialSelection: f['orden'] ?? '', label: const Text('Ordenar por'), width: 210, enableSearch: false, requestFocusOnTap: false, onSelected: (v) => cambiar(c, {'orden': v}),
          dropdownMenuEntries: const [DropdownMenuEntry(value: '', label: 'Lo más nuevo'), DropdownMenuEntry(value: 'menor', label: 'Menor precio'), DropdownMenuEntry(value: 'mayor', label: 'Mayor precio')]),
      ]),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        opcion('Todo', f['categoria'] == null && f['ofertas'] == null && f['para'] == null, () => cambiar(c, {'categoria': null, 'ofertas': null, 'para': null})),
        for (final x in d.categorias) opcion(x.nombre, f['categoria'] == x.id, () => cambiar(c, {'categoria': f['categoria'] == x.id ? null : x.id})),
        if (d.prendas.any((p) => p.enOferta)) opcion('Ofertas', f['ofertas'] != null, () => cambiar(c, {'ofertas': f['ofertas'] == null ? 'si' : null})),
      ]),
      if (tallas.length > 1) Padding(padding: const EdgeInsets.only(top: 16), child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Padding(padding: const EdgeInsets.only(right: 6), child: Text('Tu talla', style: s.cuerpo(t: 15, peso: 600))),
        for (final t in tallas) Semantics(button: true, selected: f['talla'] == t, label: 'Talla $t', excludeSemantics: true, child: InkWell(onTap: () => cambiar(c, {'talla': f['talla'] == t ? null : t}), borderRadius: BorderRadius.circular(6),
          child: Container(constraints: const BoxConstraints(minWidth: 44, minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 10), decoration: BoxDecoration(color: f['talla'] == t ? s.primario : null, borderRadius: BorderRadius.circular(6), border: Border.all(color: f['talla'] == t ? s.primario : s.texto.withValues(alpha: .3))),
            child: Center(widthFactor: 1, heightFactor: 1, child: TextoTalla(t, t: 17, color: f['talla'] == t ? sobre(s.primario) : s.texto))))),
      ])),
      if (colores.length > 1) Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Padding(padding: const EdgeInsets.only(right: 6), child: Text('Color', style: s.cuerpo(t: 15, peso: 600))),
        for (final x in colores.entries) Tooltip(message: x.key, child: Semantics(button: true, selected: f['color'] == x.key, label: x.key, child: InkResponse(radius: 22, onTap: () => cambiar(c, {'color': f['color'] == x.key ? null : x.key}), child: Padding(padding: const EdgeInsets.all(7), child: Container(width: 28, height: 28,
          decoration: BoxDecoration(shape: BoxShape.circle, color: colorHex(x.value), border: Border.all(color: f['color'] == x.key ? s.texto : s.tenue.withValues(alpha: .4), width: f['color'] == x.key ? 3 : 1))))))),
      ])),
      const SizedBox(height: 24),
      Text(r.length == 1 ? '1 prenda' : '${r.length} prendas', style: s.cuerpo(t: 15, color: s.tenue)), const SizedBox(height: 14),
      if (r.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 40), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('No hay prendas con esos filtros.', style: s.cuerpo(t: 18)), const SizedBox(height: 14), OutlinedButton(onPressed: () => context.go('${c.base}/catalogo'), child: const Text('Quitar filtros'))]))
      else CuadriculaPrendas(r.take(visibles).toList(), ancho: m.maxWidth, columnas: m.maxWidth > 1100 ? 4 : 3),
      if (r.length > visibles) Padding(padding: const EdgeInsets.only(top: 32), child: Center(child: OutlinedButton(onPressed: () => setState(() => visibles += 24), child: Text('Ver más prendas (${r.length - visibles})')))),
    ])));
  }
}
