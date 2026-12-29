/// Guías de medidas: una tabla por tipo de prenda, para que el cliente acierte su talla.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';

/// Qué se mide en cada tipo. Los números los pone la tienda midiendo sus prendas: no se inventan.
const _modelos = {
  'Polos y camisas': (['Pecho (cm)', 'Largo (cm)', 'Hombro (cm)'], ['S', 'M', 'L', 'XL']), 'Pantalones': (['Cintura (cm)', 'Cadera (cm)', 'Largo (cm)'], ['28', '30', '32', '34', '36']),
  'Vestidos': (['Busto (cm)', 'Cintura (cm)', 'Cadera (cm)', 'Largo (cm)'], ['S', 'M', 'L']), 'Niños': (['Edad', 'Estatura (cm)', 'Pecho (cm)'], ['4', '6', '8', '10', '12']),
};

class PantallaMedidas extends StatelessWidget {
  const PantallaMedidas({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Pantalla(titulo: 'Guías de medidas', nota: 'El cliente las ve junto a las tallas de cada prenda. Menos dudas y menos cambios.', ancho: 980, acciones: [if (s.activa) FilledButton.icon(onPressed: () => _editar(context, null), icon: const Icon(Icons.add, size: 20), label: const Text('Crear guía'))], hijos: [
      if (s.guias.isEmpty) const Hoja(hijo: Vacio(silueta: 'jean', texto: 'Todavía no hay guías. Mide una prenda de cada talla y anótalo aquí una sola vez.'))
      else Hoja(relleno: 0, hijo: Column(children: [for (final g in s.guias) () {
        final usan = [for (final c in s.categorias) if (c.guiaId == g['id']) c.nombre], sueltas = s.prendas.where((p) => p.guiaId == g['id']).length;
        return Fila(alTocar: s.activa ? () => _editar(context, g) : null, celdas: [Dos('${g['nombre']}', '${(g['filas'] as List).length} tallas, ${(g['columnas'] as List).join(', ')}'), Text(usan.isEmpty && sueltas == 0 ? 'Sin prendas todavía' : [...usan, if (sueltas > 0) '$sueltas ${sueltas == 1 ? 'prenda' : 'prendas'}'].join(', '), style: const TextStyle(color: Tinte.tenue))]);
      }()])),
    ]);
  }
}

Future<void> _editar(BuildContext c, Mapa? g) async {
  final s = Alcance.leer(c), nombre = TextEditingController(text: '${g?['nombre'] ?? ''}'), nota = TextEditingController(text: '${g?['nota'] ?? ''}');
  TextEditingController t(Object? v) => TextEditingController(text: '${v ?? ''}');
  var columnas = [for (final x in (g?['columnas'] as List? ?? const [])) t(x)];
  var filas = [for (final f in listaDe(g?['filas'])) (t(f['talla']), [for (var i = 0; i < columnas.length; i++) t((f['valores'] as List).elementAtOrNull(i))])];
  void usar(String m) { final (cs, ts) = _modelos[m]!; columnas = [for (final x in cs) t(x)]; filas = [for (final x in ts) (t(x), [for (final _ in cs) t('')])]; if (nombre.text.isEmpty) nombre.text = m; }
  if (g == null) { usar(_modelos.keys.first); nombre.text = ''; }
  final categorias = {for (final x in s.categorias) if (g != null && x.guiaId == g['id']) x.id};
  final ok = await abrirPanel<bool>(c, titulo: g == null ? 'Crear guía de medidas' : 'Editar guía de medidas', ancho: 720, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) {
    Widget celda(TextEditingController x, String que, {double ancho = 104, bool cabeza = false}) => SizedBox(width: ancho, child: Semantics(label: que, child: TextField(controller: x, textAlign: TextAlign.center, maxLength: cabeza ? 24 : 12, style: TextStyle(fontSize: 14.5, fontWeight: cabeza ? FontWeight.w600 : FontWeight.w400), decoration: const InputDecoration(isDense: true, counterText: '', contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 12)))));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (g == null) ...[const Text('Empieza con', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8), Wrap(spacing: 8, runSpacing: 8, children: [for (final m in _modelos.keys) ActionChip(label: Text(m), onPressed: () => pintar(() { nombre.clear(); usar(m); }))]), const SizedBox(height: 16)],
      CampoTexto('Nombre', nombre, max: 60, pista: 'Polos de hombre'), const SizedBox(height: 16),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
        Row(spacing: 8, children: [const SizedBox(width: 72, child: Text('Talla', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600))), for (final (i, x) in columnas.indexed) celda(x, 'Medida ${i + 1}', cabeza: true),
          if (columnas.length > 1) IconButton(tooltip: 'Quitar la última medida', onPressed: () => pintar(() { columnas.removeLast(); for (final f in filas) { f.$2.removeLast(); } }), icon: const Icon(Icons.remove, size: 19)),
          if (columnas.length < 8) IconButton(tooltip: 'Agregar una medida', onPressed: () => pintar(() { columnas.add(t('')); for (final f in filas) { f.$2.add(t('')); } }), icon: const Icon(Icons.add, size: 19))]),
        for (final (n, f) in filas.indexed) Row(key: ObjectKey(f.$1), spacing: 8, children: [celda(f.$1, 'Talla de la fila ${n + 1}', ancho: 72, cabeza: true), for (final (i, x) in f.$2.indexed) celda(x, '${columnas[i].text} de la talla ${f.$1.text}'), if (filas.length > 1) IconButton(tooltip: 'Quitar la talla ${f.$1.text}', onPressed: () => pintar(() => filas.removeAt(n)), icon: const Icon(Icons.close, size: 18))]),
      ])), const SizedBox(height: 10),
      if (filas.length < 40) Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () => pintar(() => filas.add((t(''), [for (final _ in columnas) t('')]))), icon: const Icon(Icons.add, size: 19), label: const Text('Agregar talla'))), const SizedBox(height: 16),
      CampoTexto('Cómo medirse (opcional)', nota, lineas: 3, max: 400, pista: 'Pecho: pasa la cinta por la parte más ancha, sin apretar.'),
      if (s.categorias.isNotEmpty) ...[const SizedBox(height: 16), const Text('Se usa en estas categorías', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8), Wrap(spacing: 8, runSpacing: 8, children: [for (final x in s.categorias) FilterChip(label: Text(x.nombre), labelStyle: TextStyle(fontFamily: 'Archivo', fontSize: 14, fontWeight: FontWeight.w600, color: categorias.contains(x.id) ? Colors.white : Tinte.tinta), checkmarkColor: Colors.white, selected: categorias.contains(x.id), onSelected: (v) => pintar(() => v ? categorias.add(x.id) : categorias.remove(x.id)))]), const Padding(padding: EdgeInsets.only(top: 6), child: Text('También puedes elegir otra guía en la ficha de una prenda.', style: TextStyle(fontSize: 14, color: Tinte.tenue)))],
      const SizedBox(height: 18),
      BotonEspera('Guardar guía', alTocar: () async {
        if (nombre.text.trim().length < 2) throw ErrorServidor('Escribe el nombre de la guía.');
        if (columnas.any((x) => x.text.trim().isEmpty)) throw ErrorServidor('Pon nombre a cada medida o quita la que sobra.');
        final buenas = [for (final f in filas) if (f.$1.text.trim().isNotEmpty && f.$2.any((x) => x.text.trim().isNotEmpty)) {'talla': f.$1.text.trim(), 'valores': [for (final x in f.$2) x.text.trim()]}];
        if (buenas.isEmpty) throw ErrorServidor('Anota las medidas de al menos una talla.');
        final d = {'nombre': nombre.text.trim(), 'columnas': [for (final x in columnas) x.text.trim()], 'filas': buenas, 'nota': nota.text.trim().isEmpty ? null : nota.text.trim()};
        final id = g == null ? (await s.s.insertar('guias_medidas', {...d, 'tienda_id': s.id}))['id'] : g['id'];
        if (g != null) await s.s.actualizar('guias_medidas', d, {'id': id as String});
        for (final x in s.categorias) { if (categorias.contains(x.id) != (x.guiaId == id)) await s.s.actualizar('categorias', {'guia_id': categorias.contains(x.id) ? id : null}, {'id': x.id}); }
        await s.refrescarPrendas();
        if (c.mounted) Navigator.pop(c, true);
      }),
      if (g != null) Padding(padding: const EdgeInsets.only(top: 6), child: TextButton(style: TextButton.styleFrom(foregroundColor: Tinte.mal), onPressed: () async {
        if (!await confirmar(c, titulo: '¿Borrar esta guía?', texto: 'Sus prendas quedan sin guía de medidas.', si: 'Borrar', peligro: true) || !c.mounted) return;
        if (await intentar(c, () async { await s.s.borrar('guias_medidas', {'id': g['id'] as String}); await s.refrescarPrendas(); }) && c.mounted) Navigator.pop(c, false);
      }, child: const Text('Borrar'))),
    ]);
  }));
  if (ok == true && c.mounted) avisar(c, 'Guía guardada');
}
