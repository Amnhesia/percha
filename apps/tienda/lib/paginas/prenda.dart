import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../control.dart';
import '../marco_web.dart';

class PaginaPrenda extends StatefulWidget {
  const PaginaPrenda(this.id, {super.key});
  final String id;
  @override
  State<PaginaPrenda> createState() => _PaginaPrendaState();
}

class _PaginaPrendaState extends State<PaginaPrenda> {
  String? color, talla;
  int cantidad = 1, foto = 0;
  bool faltaTalla = false;

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), d = c.datos;
    if (d == null) return MarcoWeb(titulo: '', hijo: const SizedBox());
    final s = c.estilo, p = d.prenda(widget.id);
    if (p == null) {
      return MarcoWeb(titulo: 'Prenda no disponible', hijo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Esta prenda ya no está a la venta', style: s.titulo('M')), const SizedBox(height: 18), FilledButton(onPressed: () => irA(context, c, 'catalogo'), child: const Text('Ver catálogo'))]));
    }
    final elegido = color ?? (p.colores.where((x) => p.variantes.any((v) => v.color == x.$1 && v.stock > 0)).firstOrNull ?? p.colores.first).$1;
    final v = talla == null ? null : p.variante(talla!, elegido);
    final fotos = p.fotos.where((f) => f.color == null || f.color == elegido).toList();
    final quedan = v == null ? null : v.stock - c.cantidadDe(v.id);
    String mensaje() => mensajePrenda(d, p, talla: talla, color: elegido, enlace: c.enlace('prenda:${p.id}'));

    void agregar() {
      if (v == null) return setState(() => faltaTalla = true);
      c.poner(v.id, (c.cantidadDe(v.id) + cantidad).clamp(1, v.stock));
      setState(() => cantidad = 1);
      avisar(context, '${p.nombre}, talla ${v.talla}: en tu bolsa', boton: 'Ver bolsa', accion: () => irA(this.context, c, 'bolsa'));
    }

    final parecidas = d.prendas.where((x) => x.id != p.id && x.stock > 0 && (x.categoriaId == p.categoriaId || x.publico == p.publico)).toList()
      ..sort((a, b) => (b.categoriaId == p.categoriaId ? 1 : 0) - (a.categoriaId == p.categoriaId ? 1 : 0));

    return MarcoWeb(titulo: p.nombre, mensaje: mensaje, hijo: LayoutBuilder(builder: (context, m) {
      final lado = m.maxWidth > 820, w = lado ? m.maxWidth * .54 : m.maxWidth;
      final imagen = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(borderRadius: s.radio, child: SizedBox(width: w, height: lado ? w * 1.08 : w * 1.12, child: AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: fotos.isEmpty
            ? ImagenPrenda(p, key: ValueKey(elegido), color: elegido, fondo: s.suave)
            : Image.network(Archivos.url(fotos[foto.clamp(0, fotos.length - 1)].path), key: ValueKey(fotos[foto.clamp(0, fotos.length - 1)].path), fit: BoxFit.cover, width: w, height: double.infinity, semanticLabel: '${p.nombre}, $elegido', errorBuilder: (_, _, _) => ImagenPrenda(Prenda(id: p.id, nombre: p.nombre, silueta: p.silueta, variantes: p.variantes), color: elegido, fondo: s.suave))))),
        if (fotos.length > 1) Padding(padding: const EdgeInsets.only(top: 12), child: Wrap(spacing: 10, runSpacing: 10, children: [for (final (i, f) in fotos.indexed) Semantics(button: true, label: 'Foto ${i + 1}', child: InkWell(onTap: () => setState(() => foto = i),
          child: Container(width: 72, height: 84, decoration: BoxDecoration(border: Border.all(color: i == foto ? s.texto : s.linea, width: 2)), child: Image.network(Archivos.url(f.path), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox())))) ])),
      ]);
      final datos = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (p.marca != null) Text(p.marca!, style: s.cuerpo(t: 15, color: s.tenue)),
        Semantics(header: true, child: Text(p.nombre, style: s.titulo('L', disponible: lado ? m.maxWidth * .4 : m.maxWidth))),
        if (d.conPrecios) Padding(padding: const EdgeInsets.only(top: 14), child: Row(children: [PrecioPrenda(p, tinta: s.texto, t: 26), if (p.enOferta) Padding(padding: const EdgeInsets.only(left: 12), child: EtiquetaColgante('${p.descuento} % menos', fondo: s.acento, t: 14))])),
        const SizedBox(height: 26),
        Text('Color: $elegido', style: s.cuerpo(t: 16, peso: 600)), const SizedBox(height: 8),
        Wrap(spacing: 6, children: [for (final x in p.colores) Tooltip(message: x.$1, child: Semantics(button: true, selected: x.$1 == elegido, label: x.$1, child: InkResponse(radius: 26, onTap: () => setState(() { color = x.$1; foto = 0; cantidad = 1; if (talla != null && (p.variante(talla!, x.$1)?.stock ?? 0) <= 0) talla = null; }),
          child: Padding(padding: const EdgeInsets.all(4), child: Container(width: 40, height: 40, padding: const EdgeInsets.all(4), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: x.$1 == elegido ? s.texto : s.linea, width: 2)), child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: colorHex(x.$2), border: Border.all(color: Colors.black12)))))))) ]),
        const SizedBox(height: 22),
        Text(talla == null ? 'Elige tu talla' : 'Talla: $talla', style: s.cuerpo(t: 16, peso: 600, color: faltaTalla && talla == null ? s.primario : null)), const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final t in p.tallas) if (p.variante(t, elegido) case final x?) BotonTalla(t, elegida: t == talla, disponible: x.stock > 0, primario: s.primario, texto: s.texto, alTocar: () => setState(() { talla = t; faltaTalla = false; cantidad = 1; }))]),
        if (faltaTalla && talla == null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Toca una talla para agregar la prenda.', style: s.cuerpo(t: 15, color: s.primario))),
        if (v != null && v.stock <= 3) Padding(padding: const EdgeInsets.only(top: 10), child: Text(v.stock == 1 ? 'Queda 1 en esta talla' : 'Quedan ${v.stock} en esta talla', style: s.cuerpo(t: 15, peso: 600))),
        const SizedBox(height: 26),
        if (p.stock == 0) Text('Agotada por ahora. Escríbenos y te avisamos cuando vuelva.', style: s.cuerpo(t: 16))
        else if (d.conPrecios) Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Contador(cantidad, max: quedan == null || quedan < 1 ? 1 : quedan, alCambiar: (n) => setState(() => cantidad = n)),
          FilledButton.icon(onPressed: quedan != null && quedan <= 0 ? null : agregar, icon: const Icon(Icons.shopping_bag_outlined), label: Text(quedan != null && quedan <= 0 ? 'Ya tienes todas en tu bolsa' : 'Agregar a la bolsa')),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (d.whatsapp != null) OutlinedButton.icon(onPressed: () => c.escribir(mensaje()), icon: IconoWhatsapp(t: 20, color: s.texto), label: const Text('Consultar esta prenda')),
          TextButton.icon(onPressed: () => c.abrir(enlaceWhatsapp(redactar('compartir', {'tienda': d.nombre, 'prenda': p.nombre, 'precio': d.conPrecios ? soles(p.precioFinal) : null, 'enlace': c.enlace('prenda:${p.id}')}, propios: d.mensajes))), icon: const Icon(Icons.share_outlined, size: 20), label: const Text('Compartir')),
        ]),
        if (p.descripcion != null) Padding(padding: const EdgeInsets.only(top: 28), child: Text(p.descripcion!, style: s.cuerpo(t: 17, altura: 1.6))),
        for (final (n, t) in [('Tela', p.material), ('Cuidado', p.cuidados)]) if (t != null) Padding(padding: const EdgeInsets.only(top: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(n, style: s.cuerpo(t: 15, peso: 700)), Text(t, style: s.cuerpo(t: 16))])),
      ]);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        lado ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [imagen, SizedBox(width: m.maxWidth * .06), Expanded(child: datos)]) : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [imagen, const SizedBox(height: 24), datos]),
        if (parecidas.isNotEmpty) ...[const SizedBox(height: 64), Text('También te puede quedar', style: s.titulo('M', disponible: m.maxWidth)), const SizedBox(height: 20), CuadriculaPrendas(parecidas.take(4).toList(), ancho: m.maxWidth)],
      ]);
    }));
  }
}

class Contador extends StatelessWidget {
  const Contador(this.n, {super.key, required this.max, required this.alCambiar, this.min = 1});
  final int n, max, min;
  final void Function(int) alCambiar;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context).estilo;
    return DecoratedBox(decoration: BoxDecoration(border: Border.all(color: s.tenue.withValues(alpha: .6)), borderRadius: BorderRadius.circular(s.tema.esquinas.clamp(0, 28).toDouble())), child: Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(tooltip: 'Quitar uno', onPressed: n > min ? () => alCambiar(n - 1) : null, icon: const Icon(Icons.remove, size: 20)),
      SizedBox(width: 26, child: Text('$n', textAlign: TextAlign.center, style: s.cuerpo(t: 17, peso: 600))),
      IconButton(tooltip: 'Agregar uno', onPressed: n < max ? () => alCambiar(n + 1) : null, icon: const Icon(Icons.add, size: 20)),
    ]));
  }
}
