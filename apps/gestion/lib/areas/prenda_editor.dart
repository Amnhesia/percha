/// Ficha de una prenda: datos, tallas por color con su stock, fotos y el check para la web.
library;

import 'package:comun/comun.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/imagenes.dart';
import '../piezas/matriz.dart';
import '../sesion.dart';
import '../tema.dart';
import 'prendas.dart';

const juegosTallas = {
  'Letras': ['S', 'M', 'L', 'XL'], 'Letras, de XS a XXL': ['XS', 'S', 'M', 'L', 'XL', 'XXL'], 'Pantalón de dama': ['26', '28', '30', '32', '34'], 'Pantalón de caballero': ['28', '30', '32', '34', '36', '38'],
  'Niños': ['2', '4', '6', '8', '10', '12', '14'], 'Bebé': ['0-3', '3-6', '6-9', '9-12', '12-18'], 'Talla única': ['Única'],
};
const _coloresRapidos = [('Blanco', '#F4F4F0'), ('Negro', '#23262B'), ('Gris', '#8A8F94'), ('Beige', '#D8C9AE'), ('Índigo', '#2F4A73'), ('Celeste', '#9DBBD6'), ('Azul marino', '#1E2B4A'), ('Rojo', '#B3202E'), ('Vino', '#6E1A2D'), ('Rosado', '#E29AB0'), ('Verde', '#2F7A4D'), ('Verde olivo', '#73783F'), ('Mostaza', '#D9A62E'), ('Marrón', '#6A4632'), ('Lila', '#B79BD1'), ('Naranja', '#D9702B')];

class EditorPrenda extends StatefulWidget {
  const EditorPrenda({super.key, this.id});
  final String? id;
  @override
  State<EditorPrenda> createState() => _EditorPrendaState();
}

class _EditorPrendaState extends State<EditorPrenda> {
  Prenda? original;
  bool lista = false, enWeb = false, destacada = false, tocado = false;
  final nombre = TextEditingController(), codigo = TextEditingController(), precio = TextEditingController(), oferta = TextEditingController(), costo = TextEditingController(), descripcion = TextEditingController(), material = TextEditingController(), cuidados = TextEditingController(), marca = TextEditingController();
  String publico = 'unisex', silueta = 'polo';
  String? categoria, guia;
  List<String> tallas = [];
  List<(String, String)> colores = [];

  /// 'talla|color' → cantidad escrita (null = esa combinación no existe).
  final stock = <String, int?>{};
  final barras = <String, String>{};
  List<Foto> fotos = [];
  final errores = <String, String>{};
  String subiendo = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (lista) return;
    final s = Alcance.leer(context);
    if (s.tienda == null) return;
    lista = true;
    final p = original = s.prendas.where((p) => p.id == widget.id).firstOrNull;
    if (p != null) _cargar(p);
    for (final c in [nombre, precio, oferta]) { c.addListener(() { if (mounted) setState(() {}); }); }
  }

  void _cargar(Prenda p) {
    nombre.text = p.nombre; codigo.text = p.codigo; precio.text = numero2(p.precio ?? 0); oferta.text = p.oferta == null ? '' : numero2(p.oferta!); costo.text = p.costo > 0 ? numero2(p.costo) : '';
    descripcion.text = p.descripcion ?? ''; material.text = p.material ?? ''; cuidados.text = p.cuidados ?? ''; marca.text = p.marca ?? '';
    publico = p.publico; silueta = p.silueta; categoria = p.categoriaId; guia = p.guiaId; enWeb = p.webEstado == 'publicada'; destacada = p.destacada;
    tallas = p.tallas; colores = p.colores; fotos = [...p.fotos];
    stock.clear(); barras.clear();
    for (final v in p.variantes) { stock['${v.talla}|${v.color}'] = v.stock; if (v.barras != null) barras['${v.talla}|${v.color}'] = v.barras!; }
  }

  @override
  void dispose() {
    for (final c in [nombre, codigo, precio, oferta, costo, descripcion, material, cuidados, marca]) { c.dispose(); }
    super.dispose();
  }

  Prenda get _vista => Prenda(id: original?.id ?? 'nueva', nombre: nombre.text.isEmpty ? 'Nombre de la prenda' : nombre.text, silueta: silueta, precio: leerMonto(precio.text) ?? 0, oferta: leerMonto(oferta.text), fotos: fotos, variantes: [
    for (final (i, c) in colores.indexed) for (final (j, t) in tallas.indexed) Variante(id: '$i-$j', talla: t, color: c.$1, hex: c.$2, stock: stock['$t|${c.$1}'] ?? 0, orden: j, ordenColor: i),
  ]);

  Future<void> _color([int? cambiar]) async {
    final n = TextEditingController(text: cambiar == null ? '' : colores[cambiar].$1);
    var hex = cambiar == null ? '#2F4A73' : colores[cambiar].$2, elegido = cambiar != null;
    String? error;
    final r = await abrirPanel<(String, String)>(context, titulo: cambiar == null ? 'Agregar color' : 'Cambiar color', ancho: 440, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [for (final (nom, h) in _coloresRapidos) Tooltip(message: nom, child: Semantics(button: true, label: nom, child: InkWell(customBorder: const CircleBorder(), onTap: () => pintar(() { hex = h; n.text = nom; elegido = true; error = null; }), child: Muestra(h, t: 38, elegida: h == hex))))]),
      const SizedBox(height: 16),
      CampoTexto('Nombre del color', n, max: 40, foco: true, error: error, alCambiar: (v) { final k = colorConocido(v); if (!elegido && k != '#808080') pintar(() => hex = k); }), const SizedBox(height: 14),
      Text('Afina el tono', style: titular(15)), const SizedBox(height: 4),
      TonoColor(hex, (h) => pintar(() { hex = h; elegido = true; })), const SizedBox(height: 16),
      FilledButton(onPressed: () {
        final t = n.text.trim();
        if (t.isEmpty) return pintar(() => error = 'Escribe cómo lo llamas');
        if (colores.indexed.any((x) => x.$1 != cambiar && x.$2.$1.toLowerCase() == t.toLowerCase())) return pintar(() => error = 'Ese color ya está');
        Navigator.pop(c, (t, hex));
      }, child: Text(cambiar == null ? 'Agregar' : 'Guardar')),
    ])));
    if (r == null) return;
    setState(() {
      tocado = true;
      if (cambiar == null) {
        colores = [...colores, r];
        for (final t in tallas) { stock['$t|${r.$1}'] = 0; }
      } else {
        final viejo = colores[cambiar].$1;
        for (final t in tallas) {
          if (stock.containsKey('$t|$viejo')) stock['$t|${r.$1}'] = stock.remove('$t|$viejo');
          if (barras.containsKey('$t|$viejo')) barras['$t|${r.$1}'] = barras.remove('$t|$viejo')!;
        }
        renombrados[renombrados.entries.where((e) => e.value == viejo).firstOrNull?.key ?? viejo] = r.$1;
        colores = [for (final (i, c) in colores.indexed) i == cambiar ? r : c];
        fotos = [for (final f in fotos) f.color == viejo ? Foto(f.path, r.$1, f.id) : f];
      }
    });
  }

  /// Color original → nombre nuevo, para conservar el id de cada variante.
  final renombrados = <String, String>{};

  void _ponerTallas(List<String> l) => setState(() {
    tocado = true;
    tallas = l;
    for (final c in colores) { for (final t in l) { stock.putIfAbsent('$t|${c.$1}', () => 0); } }
  });

  int _hay(bool Function(String t, String c) donde) => stock.entries.where((e) { final k = e.key.split('|'); return donde(k[0], k[1]); }).fold(0, (a, e) => a + (e.value ?? 0));

  Future<void> _subirFotos(String? color) async {
    final s = Alcance.leer(context);
    final r = await subirImagenes(s, carpeta: 'prendas', avance: (h, t) => setState(() => subiendo = t > 1 ? 'Subiendo ${h + 1} de $t' : 'Subiendo la foto'));
    if (mounted) setState(() { subiendo = ''; if (r.isNotEmpty) tocado = true; fotos = [...fotos, for (final x in r) Foto(x, color)]; });
  }

  Future<void> _guardar() async {
    final s = Alcance.leer(context), p = leerMonto(precio.text), o = leerMonto(oferta.text);
    errores.clear();
    if (nombre.text.trim().length < 2) errores['nombre'] = 'Escribe el nombre';
    if (p == null || p <= 0) errores['precio'] = 'Escribe el precio';
    if (oferta.text.trim().isNotEmpty && (o == null || o <= 0 || (p != null && o >= p))) errores['oferta'] = 'Debe ser menor que el precio';
    if (tallas.isEmpty) errores['tallas'] = 'Elige al menos una talla';
    if (colores.isEmpty) errores['colores'] = 'Agrega al menos un color';
    setState(() {});
    if (errores.isNotEmpty) return avisar(context, errores.values.first, mal: true);
    final viejas = {for (final v in original?.variantes ?? const <Variante>[]) '${v.talla}|${renombrados[v.color] ?? v.color}': v};
    final variantes = <Mapa>[
      for (final (i, c) in colores.indexed) for (final (j, t) in tallas.indexed) if (stock['$t|${c.$1}'] != null)
        {'id': viejas['$t|${c.$1}']?.id ?? '', 'talla': t, 'talla_orden': j, 'color': c.$1, 'color_orden': i, 'color_hex': c.$2, 'codigo_barras': barras['$t|${c.$1}'] ?? '', 'sku': viejas['$t|${c.$1}']?.sku ?? '', 'stock': stock['$t|${c.$1}']},
    ];
    if (variantes.isEmpty) return avisar(context, 'Deja al menos una talla y color.', mal: true);
    // Primero lo que cambió en tallas que ya existían (así una talla quitada llega en cero).
    final ajustes = [for (final e in viejas.entries) if ((stock[e.key] ?? 0) != e.value.stock) {'variante_id': e.value.id, 'stock': stock[e.key] ?? 0}];
    if (ajustes.isNotEmpty) await s.s.rpc('ajustar_stock', {'p_tienda': s.id, 'p_ajustes': ajustes, 'p_motivo': 'Corregido en la ficha'});
    final id = await s.s.rpc('guardar_prenda', {'p_tienda': s.id, 'p_variantes': variantes, 'p_prenda': {
      'id': original?.id ?? '', 'codigo': codigo.text, 'nombre': nombre.text, 'descripcion': descripcion.text, 'publico': publico, 'silueta': silueta, 'categoria_id': categoria ?? '', 'marca': marca.text, 'material': material.text, 'cuidados': cuidados.text,
      'precio': p, 'precio_oferta': o ?? '', 'costo': leerMonto(costo.text) ?? 0, 'web_estado': enWeb ? 'publicada' : (original == null || original!.webEstado == 'pendiente' ? 'pendiente' : 'oculta'), 'destacada': destacada}}) as String;
    if (guia != original?.guiaId) await s.s.actualizar('prendas', {'guia_id': guia}, {'id': id});
    // Fotos: se borran las quitadas y se guardan las nuevas con su orden.
    final antes = original?.fotos ?? const <Foto>[], quitadas = [for (final f in antes) if (!fotos.any((x) => x.id == f.id)) f];
    for (final f in quitadas) { await s.s.borrar('prenda_fotos', {'id': f.id!}); }
    for (final (i, f) in fotos.indexed) {
      if (f.id == null) { await s.s.insertar('prenda_fotos', {'tienda_id': s.id, 'prenda_id': id, 'path': f.path, 'color': f.color, 'orden': i}); }
      else if (antes.indexWhere((x) => x.id == f.id) != i || antes.firstWhere((x) => x.id == f.id).color != f.color) { await s.s.actualizar('prenda_fotos', {'orden': i, 'color': f.color}, {'id': f.id!}); }
    }
    if (quitadas.isNotEmpty) s.s.borrarArchivos([for (final f in quitadas) f.path]).ignore();
    await s.refrescarPrendas();
    if (!mounted) return;
    avisar(context, original == null ? (enWeb ? 'Prenda agregada y autorizada para la web' : 'Prenda agregada. Falta autorizarla para que salga en la web') : 'Prenda guardada');
    tocado = false;
    context.go('/prendas');
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), angosto = MediaQuery.sizeOf(context).width < 1080;
    if (widget.id != null && original == null) return Pantalla(titulo: 'Prenda', hijos: [Hoja(hijo: Vacio(texto: 'Esta prenda ya no está en el catálogo.', accion: FilledButton(onPressed: () => context.go('/prendas'), child: const Text('Ver el catálogo'))))]);
    void cambio(VoidCallback f) => setState(() { tocado = true; f(); });
    final v = _vista;
    final web = Hoja(titulo: 'En tu web', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(onTap: () => cambio(() => enWeb = !enWeb), borderRadius: BorderRadius.circular(8), child: Container(padding: const EdgeInsets.fromLTRB(4, 8, 12, 8), decoration: BoxDecoration(color: enWeb ? Tinte.bienSuave : Tinte.alertaSuave, borderRadius: BorderRadius.circular(8)), child: Row(children: [
        Checkbox(value: enWeb, semanticLabel: 'Mostrar en la web', onChanged: (x) => cambio(() => enWeb = x!)),
        Expanded(child: Text(enWeb ? 'Autorizada: se muestra en la web' : 'Sin autorizar: solo se ve en la gestión', style: const TextStyle(fontWeight: FontWeight.w600))),
      ]))),
      const SizedBox(height: 4),
      Interruptor('Destacarla', destacada, (x) => cambio(() => destacada = x), nota: 'Para los cuadros de prendas destacadas'),
      const SizedBox(height: 10),
      Center(child: SizedBox(width: 230, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(aspectRatio: .8, child: ClipRRect(borderRadius: BorderRadius.circular(6), child: ImagenPrenda(v, fondo: const Color(0xFFEFF3F0)))), const SizedBox(height: 9),
        Text(v.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text.rich(TextSpan(children: [TextSpan(text: soles(v.precioFinal), style: const TextStyle(fontWeight: FontWeight.w700)), if (v.enOferta) const TextSpan(text: '  '), if (v.enOferta) TextSpan(text: numero2(v.precio!), style: const TextStyle(color: Tinte.tenue, decoration: TextDecoration.lineThrough))])), const SizedBox(height: 5),
        CurvaTallas(v), const SizedBox(height: 5), Wrap(spacing: 5, children: [for (final c in colores) Muestra(c.$2, t: 16)]),
      ]))),
    ]));
    final datos = Hoja(titulo: 'Qué es', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CampoTexto('Nombre', nombre, max: 100, foco: original == null && !angosto, error: errores['nombre'], pista: 'Jean recto tiro alto'), const SizedBox(height: 14),
      Campos([
        if (s.guias.isNotEmpty) Elegir<String?>('Guía de medidas', guia, {null: 'La de su categoría', for (final g in s.guias) '${g['id']}': '${g['nombre']}'}, (x) => cambio(() => guia = x)),
        Elegir<String?>('Categoría', categoria, {null: 'Sin categoría', for (final c in s.categorias) c.id: c.nombre}, (x) => cambio(() { categoria = x; final c = s.categorias.where((c) => c.id == x).firstOrNull; if (c != null) silueta = c.silueta; })),
        Elegir('Para', publico, nombresPublico, (x) => cambio(() => publico = x!)),
        Elegir('Dibujo si no hay foto', silueta, nombresSilueta, (x) => cambio(() => silueta = x!)),
        CampoMonto('Precio de venta', precio, error: errores['precio'], ayuda: 'Con IGV incluido'), CampoMonto('Precio de oferta', oferta, error: errores['oferta'], ayuda: 'Vacío = sin oferta'), CampoMonto('Costo', costo, ayuda: 'Para saber tu ganancia'),
      ], minimo: 190),
    ]));
    final cuadricula = Hoja(titulo: 'Tallas y colores', nota: 'En cada cuadro va cuántas tienes.', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Tallas', style: titular(15)), const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final t in tallas) InputChip(label: TextoTalla(t, t: 16), deleteButtonTooltipMessage: 'Quitar la talla $t', onDeleted: () {
          if (original != null && _hay((x, _) => x == t) > 0) return avisar(context, 'La talla $t todavía tiene stock. Ponla en cero antes de quitarla.', mal: true);
          cambio(() { tallas = [...tallas]..remove(t); stock.removeWhere((k, _) => k.startsWith('$t|')); });
        }),
        PopupMenuButton<String>(tooltip: 'Agregar tallas', onSelected: (k) async {
          if (k != 'otra') return _ponerTallas(({...tallas, ...juegosTallas[k]!}.toList())..sort((a, b) => ordenTalla(a).compareTo(ordenTalla(b))));
          final t = await pedirTexto(context, titulo: 'Agregar talla', etiqueta: 'Talla', si: 'Agregar', minimo: 1);
          if (t != null) _ponerTallas(({...tallas, t.length > 12 ? t.substring(0, 12) : t}.toList())..sort((a, b) => ordenTalla(a).compareTo(ordenTalla(b))));
        }, itemBuilder: (_) => [for (final e in juegosTallas.entries) PopupMenuItem(value: e.key, child: Dos(e.key, e.value.join(', '))), const PopupMenuItem(value: 'otra', child: Text('Otra talla'))],
          child: const IgnorePointer(child: OutlinedButton(onPressed: _nada, child: Text('Agregar tallas')))),
      ]),
      if (errores['tallas'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(errores['tallas']!, style: const TextStyle(color: Tinte.mal))),
      const SizedBox(height: 16), Text('Colores', style: titular(15)), const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final (i, c) in colores.indexed) InputChip(avatar: Muestra(c.$2), label: Text(c.$1), tooltip: 'Cambiar ${c.$1}', onPressed: () => _color(i), deleteButtonTooltipMessage: 'Quitar ${c.$1}', onDeleted: () {
          if (original != null && _hay((_, x) => x == c.$1) > 0) return avisar(context, '${c.$1} todavía tiene stock. Ponlo en cero antes de quitarlo.', mal: true);
          cambio(() { colores = [...colores]..removeAt(i); stock.removeWhere((k, _) => k.endsWith('|${c.$1}')); });
        }),
        OutlinedButton(onPressed: _color, child: const Text('Agregar color')),
      ]),
      if (errores['colores'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(errores['colores']!, style: const TextStyle(color: Tinte.mal))),
      if (tallas.isNotEmpty && colores.isNotEmpty) ...[
        const Divider(height: 34),
        Matriz(colores: colores, tallas: tallas, celda: (t, c) {
          final k = '$t|$c', viejo = original?.variantes.where((v) => v.talla == t && (renombrados[v.color] ?? v.color) == c).firstOrNull;
          return CeldaNumero(etiqueta: 'Stock de talla $t $c', valor: stock[k], vacio: 'No hay', resaltar: viejo != null && stock[k] != viejo.stock, alCambiar: (n) => cambio(() => stock[k] = n));
        }),
        const SizedBox(height: 4),
        Row(children: [Expanded(child: Text('${_hay((_, _) => true)} unidades. Deja vacío el cuadro si esa combinación no existe.', style: const TextStyle(fontSize: 14, color: Tinte.tenue))), TextButton(onPressed: _barras, child: const Text('Códigos de barras'))]),
      ],
    ]));
    final fotosHoja = Hoja(titulo: 'Fotos', nota: 'La primera es la principal. Si marcas el color, la foto cambia al elegirlo en la web.', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (fotos.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 14), child: Wrap(spacing: 12, runSpacing: 12, children: [for (final (i, f) in fotos.indexed) SizedBox(width: 132, child: Column(children: [
        Stack(children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 132, height: 160, child: Image.network(Archivos.url(f.path), fit: BoxFit.cover, semanticLabel: 'Foto ${i + 1}'))),
          Positioned(right: 4, top: 4, child: IconButton(tooltip: 'Quitar la foto', style: IconButton.styleFrom(backgroundColor: Colors.white, minimumSize: const Size(34, 34)), iconSize: 18, onPressed: () => cambio(() => fotos = [...fotos]..removeAt(i)), icon: const Icon(Icons.close))),
          if (i > 0) Positioned(left: 4, top: 4, child: IconButton(tooltip: 'Mover antes', style: IconButton.styleFrom(backgroundColor: Colors.white, minimumSize: const Size(34, 34)), iconSize: 18, onPressed: () => cambio(() { final l = [...fotos]; l.insert(i - 1, l.removeAt(i)); fotos = l; }), icon: const Icon(Icons.arrow_back))),
        ]),
        DropdownButton<String?>(value: colores.any((c) => c.$1 == f.color) ? f.color : null, isExpanded: true, isDense: true, underline: const SizedBox(), padding: const EdgeInsets.symmetric(vertical: 8), items: [const DropdownMenuItem(value: null, child: Text('Todos los colores', style: TextStyle(fontSize: 13.5))), for (final c in colores) DropdownMenuItem(value: c.$1, child: Text(c.$1, style: const TextStyle(fontSize: 13.5)))],
          onChanged: (c) => cambio(() => fotos = [for (final (j, x) in fotos.indexed) j == i ? Foto(x.path, c, x.id) : x])),
      ]))])),
      Align(alignment: Alignment.centerLeft, child: BotonEspera(subiendo.isEmpty ? 'Subir fotos' : subiendo, tenue: true, icono: Icons.add_photo_alternate_outlined, alTocar: () => _subirFotos(null))),
    ]));
    final detalle = Hoja(titulo: 'Detalles', hijo: Campos([
      Ancho(CampoTexto('Descripción', descripcion, lineas: 3, max: 1500)), CampoTexto('Material', material, max: 120, pista: '98 % algodón, 2 % elastano'), CampoTexto('Cuidados', cuidados, max: 300), CampoTexto('Marca', marca, max: 60), CampoTexto('Código', codigo, max: 30, ayuda: 'Vacío = se crea solo'),
    ]));
    return PopScope(canPop: !tocado, child: Pantalla(titulo: original == null ? 'Agregar prenda' : original!.nombre, acciones: [
      OutlinedButton(onPressed: () async { if (!tocado || await confirmar(context, titulo: '¿Salir sin guardar?', texto: 'Perderás los cambios de esta prenda.', si: 'Salir', peligro: true)) { if (context.mounted) context.go('/prendas'); } }, child: const Text('Cancelar')),
      BotonEspera('Guardar prenda', alTocar: _guardar),
    ], hijos: [
      if (angosto) ...[datos, const SizedBox(height: 16), cuadricula, const SizedBox(height: 16), fotosHoja, const SizedBox(height: 16), web, const SizedBox(height: 16), detalle]
      else Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(children: [datos, const SizedBox(height: 18), cuadricula, const SizedBox(height: 18), fotosHoja, const SizedBox(height: 18), detalle])), const SizedBox(width: 20), SizedBox(width: 330, child: web),
      ]),
      const SizedBox(height: 20), Align(alignment: Alignment.centerRight, child: BotonEspera('Guardar prenda', grande: true, alTocar: _guardar)),
    ]));
  }

  Future<void> _barras() => abrirPanel(context, titulo: 'Códigos de barras', ancho: 520, cuerpo: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const Text('Si la prenda ya trae código de fábrica, pasa el lector en su casilla. Si no, se usa el código interno.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
    for (final c in colores) for (final t in tallas) if (stock['$t|${c.$1}'] != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: TextFormField(initialValue: barras['$t|${c.$1}'], textInputAction: TextInputAction.next, onChanged: (v) { tocado = true; barras['$t|${c.$1}'] = v.trim(); }, decoration: InputDecoration(labelText: 'Talla $t, ${c.$1.toLowerCase()}'))),
  ]), acciones: (c) => [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Listo'))]);
}
void _nada() {}

/// Tono, intensidad y brillo, más el código.
class TonoColor extends StatelessWidget {
  const TonoColor(this.hex, this.alCambiar, {super.key});
  final String hex;
  final ValueChanged<String> alCambiar;
  @override
  Widget build(BuildContext context) {
    final h = HSVColor.fromColor(colorDe(hex));
    Widget barra(String n, double v, List<Color> colores, HSVColor Function(double) f) => Semantics(label: n, child: SizedBox(height: 36, child: Stack(alignment: Alignment.center, children: [
      Container(height: 14, margin: const EdgeInsets.symmetric(horizontal: 20), decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), gradient: LinearGradient(colors: colores), border: Border.all(color: Colors.black12))),
      SliderTheme(data: SliderThemeData(trackHeight: 14, activeTrackColor: Colors.transparent, inactiveTrackColor: Colors.transparent, thumbColor: Colors.white, overlayShape: SliderComponentShape.noOverlay, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10, elevation: 3)),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Slider(value: v.clamp(0, 1), label: n, onChanged: (x) => alCambiar(hexDe(f(x).toColor()))))),
    ])));
    return Row(children: [
      Container(width: 58, height: 92, decoration: BoxDecoration(color: colorDe(hex), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.black26))),
      Expanded(child: Column(children: [
        barra('Tono', h.hue / 360, [for (var i = 0; i <= 6; i++) HSVColor.fromAHSV(1, (i * 60) % 360, 1, 1).toColor()], (x) => h.withHue((x * 360).clamp(0, 359.9)).withSaturation(h.saturation < .02 ? .5 : h.saturation)),
        barra('Intensidad', h.saturation, [h.withSaturation(0).toColor(), h.withSaturation(1).toColor()], h.withSaturation),
        barra('Brillo', h.value, [Colors.black, h.withValue(1).toColor()], h.withValue),
      ])),
      SizedBox(width: 104, child: _Codigo(hex, alCambiar)),
    ]);
  }
}

class _Codigo extends StatefulWidget {
  const _Codigo(this.hex, this.alCambiar);
  final String hex;
  final ValueChanged<String> alCambiar;
  @override
  State<_Codigo> createState() => _CodigoState();
}

class _CodigoState extends State<_Codigo> {
  late final t = TextEditingController(text: widget.hex);
  @override
  void didUpdateWidget(_Codigo v) { super.didUpdateWidget(v); if (widget.hex.toUpperCase() != t.text.toUpperCase() && widget.hex != v.hex) t.text = widget.hex; }
  @override
  Widget build(BuildContext context) => TextField(controller: t, maxLength: 7, style: const TextStyle(fontSize: 14), decoration: const InputDecoration(labelText: 'Código', counterText: '', isDense: true), onChanged: (v) { final x = v.startsWith('#') ? v : '#$v'; if (RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(x)) widget.alCambiar(x.toUpperCase()); });
}
