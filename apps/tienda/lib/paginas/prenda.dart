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

  bool contada = false;

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), d = c.datos;
    if (d == null) return MarcoWeb(titulo: '', hijo: const SizedBox());
    final s = c.estilo, p = d.prenda(widget.id);
    if (p != null && !contada) { contada = true; c.contar('vio').ignore(); c.contar('prenda', p.id).ignore(); }
    if (p == null) {
      return MarcoWeb(titulo: 'Prenda no disponible', hijo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Esta prenda ya no está a la venta', style: s.titulo('M')), const SizedBox(height: 18), FilledButton(onPressed: () => irA(context, c, 'catalogo'), child: const Text('Ver catálogo'))]));
    }
    final elegido = color ?? (p.colores.where((x) => p.variantes.any((v) => v.color == x.$1 && v.stock > 0)).firstOrNull ?? p.colores.first).$1;
    final v = talla == null ? null : p.variante(talla!, elegido);
    final fotos = p.fotos.where((f) => f.color == null || f.color == elegido).toList();
    final quedan = v == null ? null : v.stock - c.cantidadDe(v.id);
    String mensaje() => mensajePrenda(d, p, talla: talla, color: elegido, enlace: c.enlace('prenda:${p.id}'));

    final agotada = v != null && v.stock <= 0, promo = d.conPrecios ? d.promoDe(p) : null, guia = d.guiaDe(p);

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
        if (promo != null) Padding(padding: const EdgeInsets.only(top: 14), child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: s.suave, borderRadius: s.radio), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.local_offer_outlined, size: 20, color: s.primario), const SizedBox(width: 10), Flexible(child: Text('${promo.nombre}: ${promo.larga.toLowerCase()}${promo.hasta == null ? '' : ', hasta el ${fecha(promo.hasta!)}'}', style: s.cuerpo(t: 16, peso: 600)))]))),
        const SizedBox(height: 26),
        Text('Color: $elegido', style: s.cuerpo(t: 16, peso: 600)), const SizedBox(height: 8),
        Wrap(spacing: 6, children: [for (final x in p.colores) Tooltip(message: x.$1, child: Semantics(button: true, selected: x.$1 == elegido, label: x.$1, child: InkResponse(radius: 26, onTap: () => setState(() { color = x.$1; foto = 0; cantidad = 1; if (talla != null && p.variante(talla!, x.$1) == null) talla = null; }),
          child: Padding(padding: const EdgeInsets.all(4), child: Container(width: 40, height: 40, padding: const EdgeInsets.all(4), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: x.$1 == elegido ? s.texto : s.linea, width: 2)), child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: colorHex(x.$2), border: Border.all(color: Colors.black12)))))))) ]),
        const SizedBox(height: 22),
        Wrap(spacing: 14, crossAxisAlignment: WrapCrossAlignment.center, children: [Text(talla == null ? 'Elige tu talla' : 'Talla: $talla', style: s.cuerpo(t: 16, peso: 600, color: faltaTalla && talla == null ? s.primario : null)), if (guia != null) TextButton.icon(onPressed: () => verGuia(context, s, guia, talla), icon: const Icon(Icons.straighten, size: 19), label: const Text('Guía de medidas'))]), const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final t in p.tallas) if (p.variante(t, elegido) case final x?) BotonTalla(t, elegida: t == talla, disponible: x.stock > 0, esperar: true, primario: s.primario, texto: s.texto, alTocar: () => setState(() { talla = t; faltaTalla = false; cantidad = 1; }))]),
        if (faltaTalla && talla == null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Toca una talla para agregar la prenda.', style: s.cuerpo(t: 15, color: s.primario))),
        if (v != null && v.stock > 0 && v.stock <= 3) Padding(padding: const EdgeInsets.only(top: 10), child: Text(v.stock == 1 ? 'Queda 1 en esta talla' : 'Quedan ${v.stock} en esta talla', style: s.cuerpo(t: 15, peso: 600))),
        const SizedBox(height: 26),
        if (agotada) FilledButton.icon(onPressed: () => pedirAviso(context, c, p, v), icon: const Icon(Icons.notifications_active_outlined), label: Text('Avísame cuando llegue la talla ${v.talla}'))
        else if (p.stock == 0) Text('Agotada por ahora. Toca tu talla y te avisamos cuando vuelva.', style: s.cuerpo(t: 16))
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

/// La tabla de medidas, con la talla elegida resaltada.
Future<void> verGuia(BuildContext context, Estilo s, GuiaMedidas g, String? talla) => showDialog<void>(context: context, builder: (c) => Dialog(backgroundColor: s.fondo, insetPadding: const EdgeInsets.all(18), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: SingleChildScrollView(padding: const EdgeInsets.all(22), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
  Row(children: [Expanded(child: Semantics(header: true, child: Text(g.nombre, style: s.titulo('S')))), IconButton(tooltip: 'Cerrar', onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close))]), const SizedBox(height: 14),
  SingleChildScrollView(scrollDirection: Axis.horizontal, child: Table(defaultColumnWidth: const IntrinsicColumnWidth(), children: [
    for (final (i, f) in [('Talla', g.columnas), ...g.filas].indexed) TableRow(decoration: BoxDecoration(color: i > 0 && f.$1 == talla ? s.suave : null, border: Border(bottom: BorderSide(color: s.linea))), children: [
      for (var j = 0; j <= g.columnas.length; j++) Padding(padding: const EdgeInsets.fromLTRB(4, 11, 22, 11), child: Text(j == 0 ? f.$1 : f.$2.elementAtOrNull(j - 1) ?? '', style: s.cuerpo(t: 15.5, peso: i == 0 || j == 0 || f.$1 == talla ? 700 : 400, altura: 1.2)))]),
  ])),
  if (g.nota.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: Text(g.nota, style: s.cuerpo(t: 15.5, color: s.tenue))),
])))));

/// Deja su celular para que la tienda le escriba cuando llegue esa talla.
Future<void> pedirAviso(BuildContext context, Control c, Prenda p, Variante v) async {
  final s = c.estilo, nombre = TextEditingController(), celular = TextEditingController();
  var acepta = false, enviando = false;
  String? error;
  final ok = await showDialog<bool>(context: context, builder: (x) => StatefulBuilder(builder: (x, pintar) => Dialog(backgroundColor: s.fondo, insetPadding: const EdgeInsets.all(18), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: SingleChildScrollView(padding: const EdgeInsets.all(22), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Row(children: [Expanded(child: Semantics(header: true, child: Text('Te avisamos', style: s.titulo('S')))), IconButton(tooltip: 'Cerrar', onPressed: () => Navigator.pop(x), icon: const Icon(Icons.close))]),
    Text('${p.nombre}, talla ${v.talla} ${v.color.toLowerCase()}. Te escribimos por WhatsApp apenas llegue.', style: s.cuerpo(t: 16)), const SizedBox(height: 16),
    TextField(controller: nombre, autofillHints: const [AutofillHints.name], decoration: const InputDecoration(labelText: 'Tu nombre')), const SizedBox(height: 12),
    TextField(controller: celular, keyboardType: TextInputType.phone, autofillHints: const [AutofillHints.telephoneNumber], decoration: const InputDecoration(labelText: 'Celular con WhatsApp')), const SizedBox(height: 6),
    CheckboxListTile(value: acepta, onChanged: (b) => pintar(() => acepta = b ?? false), controlAffinity: ListTileControlAffinity.leading, contentPadding: EdgeInsets.zero, title: Text('Acepto que ${c.datos!.nombre} me escriba para esto', style: s.cuerpo(t: 15))),
    if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Semantics(liveRegion: true, child: Text(error!, style: s.cuerpo(t: 15, color: Theme.of(x).colorScheme.error)))), const SizedBox(height: 8),
    FilledButton(onPressed: enviando ? null : () async {
      pintar(() { enviando = true; error = null; });
      try {
        await c.rpc('avisame', {'p_clave': c.clave, 'p_variante': v.id, 'p_nombre': nombre.text.trim(), 'p_telefono': celular.text, 'p_acepta': acepta});
        if (x.mounted) Navigator.pop(x, true);
      } on ErrorServidor catch (e) { if (x.mounted) pintar(() { enviando = false; error = e.mensaje; }); }
    }, child: Text(enviando ? 'Enviando' : 'Avísame')),
  ]))))));
  if (ok == true && context.mounted) avisar(context, 'Listo, te escribimos cuando llegue la talla ${v.talla}');
}
