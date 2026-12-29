/// Catálogo: buscar, filtrar, autorizar en la web, ajustar stock, etiquetas e importación.
library;

import 'package:comun/comun.dart';
import 'package:comun/descarga.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/emision.dart' show letrasPdf, mandarWhatsapp;
import '../piezas/etiquetas.dart';
import '../piezas/hoja_calculo.dart';
import '../piezas/matriz.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import 'vender.dart' show PrecioPrendaTexto;

class PantallaPrendas extends StatefulWidget {
  const PantallaPrendas({super.key, this.filtro});
  final String? filtro;
  @override
  State<PantallaPrendas> createState() => _PantallaPrendasState();
}

class _PantallaPrendasState extends State<PantallaPrendas> {
  late String ver = widget.filtro ?? 'todas';
  String busca = '';
  String? categoria;
  int cuantas = 60;

  bool _pasa(Prenda p, int alerta) => switch (ver) {
    'pendiente' => p.webEstado == 'pendiente', 'publicada' => p.webEstado == 'publicada', 'agotadas' => p.stock <= 0,
    'bajas' => p.variantes.any((v) => v.stock <= alerta), 'oferta' => p.enOferta, _ => true,
  };

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), alerta = entero(s.tienda!['alerta_stock']), admin = s.esAdmin && s.activa;
    final l = [for (final p in s.prendas) if (_pasa(p, alerta) && (categoria == null || p.categoriaId == categoria) && coincide('${p.nombre} ${p.codigo} ${p.marca ?? ''} ${p.variantes.map((v) => '${v.color} ${v.sku} ${v.barras ?? ''}').join(' ')}', busca)) p];
    final unidades = s.prendas.fold(0, (a, p) => a + p.stock), ejemplos = s.prendas.where((p) => p.ejemplo).length;
    return Pantalla(titulo: 'Prendas', nota: '${s.prendas.length} en el catálogo, $unidades unidades en stock', acciones: [
      if (admin) FilledButton.icon(onPressed: () => context.go('/prendas/nueva'), icon: const Icon(Icons.add, size: 20), label: const Text('Agregar prenda')),
      PopupMenuButton<String>(tooltip: 'Más acciones', itemBuilder: (_) => [
        if (admin) const PopupMenuItem(value: 'categorias', child: Text('Categorías')),
        if (admin) const PopupMenuItem(value: 'importar', child: Text('Importar desde Excel')),
        const PopupMenuItem(value: 'excel', child: Text('Descargar en Excel')),
        const PopupMenuItem(value: 'etiquetas', child: Text('Imprimir etiquetas')),
        if (s.esAdmin) const PopupMenuItem(value: 'archivadas', child: Text('Prendas archivadas')),
      ], onSelected: (v) => switch (v) {
        'categorias' => abrirPanel<void>(context, titulo: 'Categorías', ancho: 480, cuerpo: (_) => const _Categorias()),
        'importar' => abrirPanel<void>(context, titulo: 'Importar prendas', ancho: 640, cuerpo: (_) => const _Importar()),
        'excel' => _excel(s),
        'etiquetas' => imprimirEtiquetas(context, l),
        _ => abrirPanel<void>(context, titulo: 'Prendas archivadas', ancho: 560, cuerpo: (_) => const _Archivadas()),
      }, child: const IgnorePointer(child: OutlinedButton(onPressed: _nada, child: Row(mainAxisSize: MainAxisSize.min, children: [Text('Más'), Icon(Icons.expand_more, size: 20)])))),
    ], hijos: [
      if (ejemplos > 0 && s.esAdmin) Padding(padding: const EdgeInsets.only(bottom: 16), child: Aviso('Hay $ejemplos prendas de ejemplo. Quítalas cuando empieces a cargar las tuyas.', clase: 'info', accion: TextButton(onPressed: () async {
        if (!await confirmar(context, titulo: '¿Quitar las prendas de ejemplo?', texto: 'Se borran con su stock. Las que ya vendiste quedan archivadas para no perder el historial.', si: 'Quitar') || !context.mounted) return;
        if (await intentar(context, () => s.s.rpc('quitar_ejemplo', {'p_tienda': s.id}), listo: 'Prendas de ejemplo quitadas')) await s.refrescarPrendas();
      }, child: const Text('Quitar')))),
      if (s.prendas.isEmpty) Hoja(hijo: Vacio(silueta: 'vestido', texto: admin ? 'Tu perchero está vacío. Agrega tu primera prenda con sus tallas y colores.' : 'Todavía no hay prendas.', accion: admin ? FilledButton(onPressed: () => context.go('/prendas/nueva'), child: const Text('Agregar prenda')) : null))
      else ...[
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Buscador('Nombre, código o color', (v) => setState(() { busca = v; cuantas = 60; })),
          SizedBox(width: 220, child: Elegir<String?>('Categoría', categoria, {null: 'Todas', for (final c in s.categorias) c.id: c.nombre}, (v) => setState(() => categoria = v))),
        ]),
        const SizedBox(height: 12),
        Opciones(ver, {'todas': 'Todas', if (s.esAdmin) 'pendiente': 'Por autorizar', if (s.esAdmin) 'publicada': 'En la web', 'bajas': 'Tallas por acabarse', 'agotadas': 'Agotadas', 'oferta': 'En oferta'}, (v) => setState(() { ver = v; cuantas = 60; })),
        const SizedBox(height: 14),
        Hoja(relleno: 0, hijo: l.isEmpty ? const Vacio(texto: 'Ninguna prenda coincide con lo que buscas.', silueta: 'camisa') : Column(children: [
          for (final p in l.take(cuantas)) FilaPrenda(p, key: ValueKey(p.id)),
          if (l.length > cuantas) TextButton(onPressed: () => setState(() => cuantas += 60), child: Text('Ver más (quedan ${l.length - cuantas})')),
        ])),
      ],
    ]);
  }

  void _excel(Sesion s) => exportarExcel('prendas', [
    HojaXlsx('Prendas', const ['Código', 'Nombre', 'Categoría', 'Para', 'Color', 'Talla', 'Stock', 'Precio', 'Oferta', if (true) 'Costo', 'SKU', 'Código de barras', 'En la web'], [
      for (final p in s.prendas) for (final v in p.variantes) [p.codigo, p.nombre, s.categorias.where((c) => c.id == p.categoriaId).firstOrNull?.nombre, nombresPublico[p.publico], v.color, v.talla, v.stock, p.precio, p.oferta, s.esAdmin ? p.costo : null, v.sku, v.barras, p.webEstado == 'publicada' ? 'Sí' : 'No'],
    ]),
  ]);
}
void _nada() {}

class FilaPrenda extends StatelessWidget {
  const FilaPrenda(this.p, {super.key});
  final Prenda p;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), admin = s.esAdmin && s.activa, alerta = entero(s.tienda!['alerta_stock']);
    return Fila(
      alTocar: () => admin ? context.go('/prendas/${p.id}') : verStock(context, p),
      antes: ClipRRect(borderRadius: BorderRadius.circular(6), child: SizedBox(width: 50, height: 62, child: ImagenPrenda(p, fondo: const Color(0xFFEFF3F0)))),
      celdas: [
        Dos(p.nombre, '${p.codigo}${p.categoriaId == null ? '' : ', ${s.categorias.where((c) => c.id == p.categoriaId).firstOrNull?.nombre ?? ''}'}'),
        PrecioPrendaTexto(p, t: 16),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [CurvaTallas(p, alerta: alerta), const SizedBox(height: 4), Row(mainAxisSize: MainAxisSize.min, children: [for (final c in p.colores.take(7)) Padding(padding: const EdgeInsets.only(right: 4), child: Tooltip(message: c.$1, child: Muestra(c.$2, t: 14))), Text('${p.stock} u.', style: const TextStyle(fontSize: 13.5, color: Tinte.tenue))])]),
        if (s.esAdmin) CheckWeb(p),
      ],
      despues: PopupMenuButton<String>(tooltip: 'Acciones para ${p.nombre}', itemBuilder: (_) => [
        if (admin) const PopupMenuItem(value: 'editar', child: Text('Editar')),
        const PopupMenuItem(value: 'stock', child: Text('Ver stock y movimientos')),
        if (admin) const PopupMenuItem(value: 'ajustar', child: Text('Ajustar stock')),
        const PopupMenuItem(value: 'etiquetas', child: Text('Imprimir etiquetas')),
        if (s.enLinea && p.webEstado == 'publicada') const PopupMenuItem(value: 'compartir', child: Text('Compartir por WhatsApp')),
        if (admin) PopupMenuItem(value: 'destacar', child: Text(p.destacada ? 'Dejar de destacar' : 'Destacar en la web')),
        if (admin) const PopupMenuItem(value: 'archivar', child: Text('Archivar')),
      ], onSelected: (v) async {
        switch (v) {
          case 'editar': context.go('/prendas/${p.id}');
          case 'compartir': await mandarWhatsapp(context, titulo: 'Compartir ${p.nombre}', mensaje: s.redactarWa('compartir', {'prenda': p.nombre, 'precio': soles(p.precioFinal), 'enlace': s.enlaceCompartir(p.id)}));
          case 'stock': await verStock(context, p);
          case 'ajustar': await ajustarStock(context, p);
          case 'etiquetas': await imprimirEtiquetas(context, [p]);
          case 'destacar': if (await intentar(context, () => s.s.actualizar('prendas', {'destacada': !p.destacada}, {'id': p.id}))) await s.refrescarPrendas();
          case 'archivar':
            if (!await confirmar(context, titulo: '¿Archivar ${p.nombre}?', texto: 'Deja de verse en Vender y en la web. Conserva su historial y la puedes recuperar.', si: 'Archivar') || !context.mounted) return;
            if (await intentar(context, () => s.s.actualizar('prendas', {'activa': false}, {'id': p.id}), listo: 'Prenda archivada')) await s.refrescarPrendas();
        }
      }),
    );
  }
}

/// El check que autoriza (o retira) la prenda de la web.
class CheckWeb extends StatefulWidget {
  const CheckWeb(this.p, {super.key});
  final Prenda p;
  @override
  State<CheckWeb> createState() => _CheckWebState();
}

class _CheckWebState extends State<CheckWeb> {
  bool guardando = false;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), si = widget.p.webEstado == 'publicada', pendiente = widget.p.webEstado == 'pendiente';
    Future<void> cambiar() async {
      setState(() => guardando = true);
      if (await intentar(context, () => s.s.actualizar('prendas', {'web_estado': si ? 'oculta' : 'publicada'}, {'id': widget.p.id}))) await s.refrescarPrendas();
      if (mounted) setState(() => guardando = false);
    }
    return InkWell(borderRadius: BorderRadius.circular(6), onTap: guardando || !s.activa ? null : cambiar, child: Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox.square(dimension: 40, child: guardando ? const Padding(padding: EdgeInsets.all(11), child: CircularProgressIndicator(strokeWidth: 2.4)) : ExcludeFocus(child: Checkbox(value: si, semanticLabel: 'Mostrar ${widget.p.nombre} en la web', onChanged: s.activa ? (_) => cambiar() : null))),
      Flexible(child: Text(si ? 'En la web' : (pendiente ? 'Por autorizar' : 'Oculta'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w500, color: si ? Tinte.bien : (pendiente ? Tinte.alerta : Tinte.tenue)))), const SizedBox(width: 6),
    ]));
  }
}

Future<void> ajustarStock(BuildContext c, Prenda p) {
  final s = Alcance.leer(c), nuevos = {for (final v in p.variantes) v.id: v.stock};
  final motivo = TextEditingController(text: 'Conteo físico');
  return abrirPanel(c, titulo: 'Ajustar stock', ancho: 640, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) {
    final cambian = p.variantes.where((v) => nuevos[v.id] != v.stock).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${p.nombre}. Escribe cuántas hay de verdad${s.variosLocales ? ' en ${s.local!['nombre']}' : ''}.', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
      Matriz(colores: p.colores, tallas: p.tallas, celda: (t, color) {
        final v = p.variante(t, color);
        return v == null ? const Center(child: Text('–')) : CeldaNumero(etiqueta: 'Stock de talla $t $color', valor: nuevos[v.id], resaltar: nuevos[v.id] != v.stock, alCambiar: (n) => pintar(() => nuevos[v.id] = n ?? 0));
      }),
      const SizedBox(height: 14), CampoTexto('Motivo', motivo, max: 120), const SizedBox(height: 16),
      BotonEspera(cambian == 0 ? 'Sin cambios' : 'Guardar $cambian ${cambian == 1 ? 'cambio' : 'cambios'}', alTocar: cambian == 0 ? null : () async {
        await s.s.rpc('ajustar_stock', {'p_tienda': s.id, 'p_motivo': motivo.text, 'p_local': s.localId, 'p_ajustes': [for (final v in p.variantes) if (nuevos[v.id] != v.stock) {'variante_id': v.id, 'stock': nuevos[v.id]}]});
        await s.refrescarPrendas();
        if (c.mounted) { Navigator.pop(c); avisar(c, 'Stock ajustado'); }
      }),
    ]);
  }));
}

Future<void> verStock(BuildContext c, Prenda p) => abrirPanel(c, titulo: p.nombre, ancho: 680, cuerpo: (c) {
  final alerta = entero(Alcance.leer(c).tienda!['alerta_stock']);
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Matriz(colores: p.colores, tallas: p.tallas, celda: (t, color) { final v = p.variante(t, color); return v == null ? const Center(child: Text('–')) : Container(alignment: Alignment.center, decoration: BoxDecoration(color: fondoStock(v.stock, alerta), borderRadius: BorderRadius.circular(8)), child: Text('${v.stock}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: v.stock <= 0 ? Tinte.tenue : Tinte.tinta))); }),
    _PorLocal(p),
    const SizedBox(height: 18), Text('Movimientos', style: titular(17)), const SizedBox(height: 6),
    Leer<List<Mapa>>(que: (s) => s.s.leer('movimientos_stock', filtros: [('variante_id', 'in', '(${p.variantes.map((v) => v.id).join(',')})')], orden: 'id', desc: true, limite: 60), ver: (_, l, _) => l.isEmpty ? const Text('Sin movimientos.', style: TextStyle(color: Tinte.tenue)) : Column(children: [
      for (final m in l) () {
        final v = p.variantes.where((v) => v.id == m['variante_id']).firstOrNull, n = entero(m['cantidad']);
        return Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(children: [
          SizedBox(width: 52, child: Text(n > 0 ? '+$n' : '−${-n}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: n > 0 ? Tinte.bien : Tinte.mal, fontFeatures: cifras))),
          Expanded(child: Dos('Talla ${v?.talla ?? ''} ${v?.color.toLowerCase() ?? ''}', '${const {'inicial': 'Inicio', 'ingreso': 'Ingreso', 'venta': 'Venta', 'devolucion': 'Devolución', 'ajuste': 'Ajuste', 'traslado': 'Traslado'}[m['tipo']]}: ${m['detalle'] ?? ''}${Alcance.leer(c).variosLocales ? ', ${Alcance.leer(c).nombreLocal(m['local_id'])}' : ''}')),
          Dos('Quedan ${m['saldo']}', momento(m['created_at']), derecha: true),
        ]));
      }(),
    ])),
  ]);
});

/// Cuánto hay en cada local y cuánto está apartado.
class _PorLocal extends StatelessWidget {
  const _PorLocal(this.p);
  final Prenda p;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.leer(context), reservado = p.variantes.fold(0, (a, v) => a + v.reservado);
    int en(String l) => p.variantes.fold(0, (a, v) => a + (v.porLocal[l]?.$1 ?? 0));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (reservado > 0) Padding(padding: const EdgeInsets.only(top: 12), child: Aviso(reservado == 1 ? '1 está apartada para un pedido o una separación.' : '$reservado están apartadas para pedidos o separaciones.', clase: 'info')),
      if (s.variosLocales) ...[const SizedBox(height: 14), for (final l in s.locales) if (l['activo'] != false) Renglon('${l['nombre']}${l['id'] == s.localId ? ' (estás aquí)' : ''}', '${en('${l['id']}')}')],
    ]);
  }
}

Future<void> imprimirEtiquetas(BuildContext c, List<Prenda> prendas) {
  final s = Alcance.leer(c);
  final cuantas = {for (final p in prendas) for (final v in p.variantes) v.id: v.stock > 0 ? v.stock : 0};
  var rollo = true;
  return abrirPanel(c, titulo: 'Imprimir etiquetas', ancho: 680, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) {
    final n = cuantas.values.fold(0, (a, b) => a + b);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Opciones(rollo, const {true: 'Rollo de 50 × 30 mm', false: 'Hoja A4, 27 por página'}, (v) => pintar(() => rollo = v)), const SizedBox(height: 16),
      for (final p in prendas.take(30)) ...[Text(p.nombre, style: const TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 6), Matriz(colores: p.colores, tallas: p.tallas, celda: (t, color) { final v = p.variante(t, color); return v == null ? const Center(child: Text('–')) : CeldaNumero(etiqueta: 'Etiquetas de talla $t $color', valor: cuantas[v.id], alCambiar: (x) => pintar(() => cuantas[v.id] = x ?? 0)); }), const SizedBox(height: 14)],
      if (prendas.length > 30) Text('Y ${prendas.length - 30} prendas más con una etiqueta por unidad en stock.', style: const TextStyle(color: Tinte.tenue)),
      const SizedBox(height: 6),
      BotonEspera(n == 0 ? 'Sin etiquetas' : 'Imprimir $n', icono: Icons.print_outlined, alTocar: n == 0 ? null : () async {
        if (n > 1500) throw ErrorServidor('Son demasiadas etiquetas para un solo archivo. Filtra las prendas e imprime por partes.');
        imprimirPdf(await etiquetasPdf([for (final p in prendas) for (final v in p.variantes) if (cuantas[v.id]! > 0) (p, v, cuantas[v.id]!)], tienda: '${s.tienda!['nombre']}', letras: await letrasPdf(), rollo: rollo));
      }),
    ]);
  }));
}

class _Archivadas extends StatelessWidget {
  const _Archivadas();
  @override
  Widget build(BuildContext context) => Leer<List<Mapa>>(que: (s) => s.s.leer('prendas', campos: 'id,nombre,codigo', iguales: {'tienda_id': s.id, 'activa': false}, orden: 'nombre'), ver: (c, l, otra) => l.isEmpty ? const Text('No hay prendas archivadas.') : Column(children: [
    for (final p in l) ListTile(contentPadding: EdgeInsets.zero, title: Text('${p['nombre']}'), subtitle: Text('${p['codigo']}'), trailing: TextButton(onPressed: () async {
      final s = Alcance.leer(c);
      if (await intentar(c, () => s.s.actualizar('prendas', {'activa': true, 'web_estado': 'pendiente'}, {'id': p['id'] as String}), listo: 'Prenda recuperada, por autorizar en la web')) { await otra(); await s.refrescarPrendas(); }
    }, child: const Text('Recuperar'))),
  ]));
}

const nombresSilueta = {'polo': 'Polo', 'camisa': 'Camisa', 'polera': 'Polera', 'casaca': 'Casaca', 'vestido': 'Vestido', 'falda': 'Falda', 'pantalon': 'Pantalón', 'jean': 'Jean', 'short': 'Short'};

class _Categorias extends StatefulWidget {
  const _Categorias();
  @override
  State<_Categorias> createState() => _CategoriasState();
}

class _CategoriasState extends State<_Categorias> {
  final nueva = TextEditingController();
  String silueta = 'polo';
  Future<void> _hacer(Future<void> Function(Sesion s) f, String listo) async {
    final s = Alcance.leer(context);
    if (await intentar(context, () => f(s), listo: listo)) await s.refrescarPrendas();
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), l = s.categorias;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, c) in l.indexed) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [
        SizedBox(width: 30, height: 38, child: CustomPaint(painter: PintorPrenda(c.silueta, Tinte.chilcaClaro))), const SizedBox(width: 12),
        Expanded(child: Dos(c.nombre, () { final n = s.prendas.where((p) => p.categoriaId == c.id).length; return n == 1 ? '1 prenda' : '$n prendas'; }())),
        IconButton(tooltip: 'Subir', onPressed: i == 0 ? null : () => _hacer((s) async { final x = [...l]..insert(i - 1, c)..removeAt(i + 1); for (final (j, y) in x.indexed) { await s.s.actualizar('categorias', {'orden': j}, {'id': y.id}); } }, 'Orden guardado'), icon: const Icon(Icons.arrow_upward, size: 19)),
        IconButton(tooltip: 'Cambiar el nombre', onPressed: () async { final n = await pedirTexto(context, titulo: 'Cambiar el nombre', etiqueta: 'Categoría', si: 'Guardar', inicial: c.nombre, minimo: 2); if (n != null) await _hacer((s) => s.s.actualizar('categorias', {'nombre': n}, {'id': c.id}), 'Categoría guardada'); }, icon: const Icon(Icons.edit_outlined, size: 19)),
        IconButton(tooltip: 'Borrar', onPressed: () async { if (await confirmar(context, titulo: '¿Borrar ${c.nombre}?', texto: 'Sus prendas se quedan sin categoría.', si: 'Borrar', peligro: true)) await _hacer((s) => s.s.borrar('categorias', {'id': c.id}), 'Categoría borrada'); }, icon: const Icon(Icons.delete_outline, size: 19)),
      ])),
      const Divider(height: 30),
      Campos([CampoTexto('Categoría nueva', nueva, max: 40), Elegir('Dibujo', silueta, nombresSilueta, (v) => setState(() => silueta = v!))], minimo: 160), const SizedBox(height: 14),
      BotonEspera('Agregar categoría', alTocar: () async {
        if (nueva.text.trim().length < 2) return;
        await s.s.insertar('categorias', {'tienda_id': s.id, 'nombre': nueva.text.trim(), 'silueta': silueta, 'orden': l.length + 1});
        nueva.clear();
        await s.refrescarPrendas();
      }),
    ]);
  }
}

// ---------- Importar ----------
const _coloresConocidos = {'blanco': '#F4F4F0', 'negro': '#23262B', 'gris': '#8A8F94', 'azul': '#2B5A9B', 'azul marino': '#1E2B4A', 'celeste': '#9DBBD6', 'rojo': '#B3202E', 'vino': '#6E1A2D', 'rosado': '#E29AB0', 'fucsia': '#C2246B', 'verde': '#2F7A4D', 'verde olivo': '#73783F', 'amarillo': '#E9C233', 'mostaza': '#D9A62E', 'naranja': '#D9702B', 'beige': '#D8C9AE', 'crema': '#EDE3CC', 'marron': '#6A4632', 'morado': '#6B3F8A', 'lila': '#B79BD1', 'turquesa': '#2C9C9C', 'indigo': '#2F4A73', 'plomo': '#6B7280', 'dorado': '#B8934A', 'camel': '#B98A55'};
String colorConocido(String nombre) => _coloresConocidos[sinTildes(nombre).toLowerCase().trim()] ?? '#808080';

/// Junta las filas del Excel en prendas con sus variantes. Devuelve también las filas con problemas.
(List<Mapa>, List<String>) prendasDeFilas(List<Map<String, String>> filas, List<Categoria> categorias) {
  final r = <String, Mapa>{};
  final malas = <String>[];
  String? anterior;
  for (final (i, f) in filas.indexed) {
    final n = i + 2;
    final nombre = f['nombre'] ?? anterior, precio = leerMonto(f['precio'] ?? '');
    if (nombre == null || nombre.length < 2) { malas.add('Fila $n: falta el nombre'); continue; }
    final clave = (f['codigo'] ?? nombre).toUpperCase();
    final talla = f['talla'] ?? 'Única', color = f['color'] ?? 'Único', stock = f['stock'] == null ? 0 : leerMonto(f['stock']!)?.round();
    if (talla.length > 12) { malas.add('Fila $n: la talla "$talla" es muy larga'); continue; }
    if (stock == null || stock < 0) { malas.add('Fila $n: el stock no es un número'); continue; }
    if (!r.containsKey(clave)) {
      if (precio == null || precio <= 0) { malas.add('Fila $n: falta el precio de $nombre'); continue; }
      final oferta = leerMonto(f['oferta'] ?? '');
      if (oferta != null && oferta >= precio) { malas.add('Fila $n: la oferta debe ser menor que el precio'); continue; }
      final cat = f['categoria'] == null ? null : categorias.where((c) => sinTildes(c.nombre).toLowerCase() == sinTildes(f['categoria']!).toLowerCase()).firstOrNull;
      final para = sinTildes(f['publico'] ?? '').toLowerCase();
      r[clave] = {'codigo': f['codigo'] ?? '', 'nombre': nombre, 'categoria_id': cat?.id ?? '', 'silueta': cat?.silueta ?? 'polo', 'precio': precio, 'precio_oferta': oferta ?? '', 'costo': leerMonto(f['costo'] ?? '') ?? '', 'marca': f['marca'] ?? '', 'material': f['material'] ?? '', 'descripcion': f['descripcion'] ?? '',
        'publico': nombresPublico.entries.where((e) => sinTildes(e.value).toLowerCase() == para || para.startsWith(e.key)).firstOrNull?.key ?? 'unisex', 'variantes': <Mapa>[]};
    }
    anterior = nombre;
    final v = r[clave]!['variantes'] as List<Mapa>;
    if (v.any((x) => x['talla'] == talla && x['color'] == color)) { malas.add('Fila $n: se repite talla $talla $color'); continue; }
    final colores = v.map((x) => x['color']).toSet().toList();
    v.add({'talla': talla, 'talla_orden': ordenTalla(talla), 'color': color, 'color_orden': colores.contains(color) ? colores.indexOf(color) : colores.length, 'color_hex': colorConocido(color), 'codigo_barras': f['barras'] ?? '', 'stock': stock});
  }
  r.removeWhere((_, p) => (p['variantes'] as List).isEmpty);
  return (r.values.toList(), malas);
}

class _Importar extends StatefulWidget {
  const _Importar();
  @override
  State<_Importar> createState() => _ImportarState();
}

class _ImportarState extends State<_Importar> {
  static const alias = {'codigo': 'codigo', 'nombre': 'nombre', 'prenda': 'nombre', 'categoria': 'categoria', 'para': 'publico', 'publico': 'publico', 'color': 'color', 'talla': 'talla', 'stock': 'stock', 'cantidad': 'stock', 'precio': 'precio', 'precio_venta': 'precio', 'oferta': 'oferta', 'precio_oferta': 'oferta', 'costo': 'costo', 'marca': 'marca', 'material': 'material', 'descripcion': 'descripcion', 'codigo_barras': 'barras', 'barras': 'barras'};
  List<Mapa>? listas;
  List<String> malas = [], errores = [];
  int hechas = 0;
  bool terminado = false;

  Future<void> _elegir() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['xlsx', 'csv']);
    if (f == null || !mounted) return;
    final cats = Alcance.leer(context).categorias;
    try {
      final filas = filasComoMapas(leerHoja(await f.readAsBytes(), f.name), alias);
      if (filas.isEmpty) throw const FormatException('El archivo no tiene filas debajo de los títulos.');
      final (p, m) = prendasDeFilas(filas, cats);
      if (mounted) setState(() { listas = p; malas = m; errores = []; hechas = 0; terminado = false; });
    } on FormatException catch (e) {
      if (mounted) avisar(context, e.message, mal: true);
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo leer el archivo. Usa la plantilla y guárdalo como .xlsx.', mal: true);
    }
  }

  Future<void> _importar() async {
    final s = Alcance.leer(context);
    for (final p in listas!) {
      try {
        await s.s.rpc('guardar_prenda', {'p_tienda': s.id, 'p_prenda': {...p}..remove('variantes'), 'p_variantes': p['variantes']});
      } on ErrorServidor catch (e) {
        errores.add('${p['nombre']}: ${e.mensaje}');
      }
      if (mounted) setState(() => hechas++);
    }
    await s.refrescarPrendas();
    if (mounted) setState(() => terminado = true);
  }

  @override
  Widget build(BuildContext context) {
    final l = listas;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Una fila por cada talla y color. Si repites el nombre o el código, se junta en la misma prenda. Todas entran por autorizar en la web.'), const SizedBox(height: 16),
      Wrap(spacing: 10, runSpacing: 10, children: [
        OutlinedButton.icon(onPressed: () => exportarExcel('plantilla de prendas', [const HojaXlsx('Prendas', ['Código', 'Nombre', 'Categoría', 'Para', 'Color', 'Talla', 'Stock', 'Precio', 'Oferta', 'Costo', 'Material', 'Código de barras'], [
          ['', 'Jean recto', 'Pantalones', 'Mujer', 'Índigo', '28', 4, 129.9, '', 62, 'Denim', ''], ['', 'Jean recto', 'Pantalones', 'Mujer', 'Índigo', '30', 6, 129.9, '', 62, 'Denim', ''], ['', 'Polo pima', 'Polos', 'Unisex', 'Blanco', 'M', 10, 49.9, 39.9, 19, 'Algodón pima', '']])]), icon: const Icon(Icons.download_outlined, size: 20), label: const Text('Descargar plantilla')),
        BotonEspera('Elegir archivo', icono: Icons.upload_file, alTocar: _elegir),
      ]),
      if (l != null) ...[
        const SizedBox(height: 18),
        if (terminado) Aviso('Listo: ${l.length - errores.length} prendas agregadas.', clase: errores.isEmpty ? 'bien' : 'alerta')
        else Aviso('${l.length} prendas con ${l.fold(0, (a, p) => a + (p['variantes'] as List).length)} tallas listas para importar.${malas.isEmpty ? '' : ' ${malas.length} filas tienen problemas y no entrarán.'}', clase: malas.isEmpty ? 'bien' : 'alerta'),
        for (final m in [...malas.take(8), ...errores]) Padding(padding: const EdgeInsets.only(top: 6), child: Text(m, style: const TextStyle(color: Tinte.mal, fontSize: 14))),
        const SizedBox(height: 14),
        if (!terminado) ...[if (hechas > 0) Padding(padding: const EdgeInsets.only(bottom: 12), child: LinearProgressIndicator(value: hechas / l.length)), BotonEspera(hechas > 0 ? 'Importando $hechas de ${l.length}' : 'Importar', alTocar: l.isEmpty ? null : _importar)],
      ],
    ]);
  }
}
