/// Promociones por cantidad: 2x1, 3x2 o un porcentaje al llevar varias. Se aplican solas en el mostrador y en la web.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';

const _canal = {'todo': 'Tienda y web', 'tienda': 'Solo tienda', 'web': 'Solo web'};

class PantallaPromos extends StatelessWidget {
  const PantallaPromos({super.key});

  String _donde(Sesion s, Mapa m) => switch (m['alcance']) {
    'categoria' => 'En ${s.categorias.where((c) => c.id == m['categoria_id']).firstOrNull?.nombre ?? 'una categoría'}',
    'prendas' => 'En ${(m['prenda_ids'] as List).length} prendas escogidas', _ => 'En toda la tienda',
  };

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), l = s.promociones, h = fechaIso(hoyLima());
    return Pantalla(titulo: 'Promociones', nota: 'Se aplican solas al armar la cuenta y en la bolsa de la web. Gana siempre la que más le conviene al cliente.', ancho: 980, acciones: [if (s.activa) FilledButton.icon(onPressed: () => editarPromo(context, null), icon: const Icon(Icons.add, size: 20), label: const Text('Crear promoción'))], hijos: [
      if (l.isEmpty) const Hoja(hijo: Vacio(texto: 'Todavía no hay promociones. Por ejemplo: 2x1 en polos, o 20 % al llevar tres prendas.'))
      else Hoja(relleno: 0, hijo: Column(children: [for (final m in l) () {
        final k = Promo.de(m), vencio = m['hasta'] != null && '${m['hasta']}'.compareTo(h) < 0, espera = '${m['desde'] ?? h}'.compareTo(h) > 0, activa = m['activa'] != false;
        return Fila(alTocar: s.activa ? () => editarPromo(context, m) : null, celdas: [
          Dos(k.nombre, k.larga), Dos(_donde(s, m), '${_canal[m['canal']]}${k.hasta == null ? '' : ', hasta el ${fecha(k.hasta!)}'}'),
          Align(alignment: Alignment.centerLeft, child: Estado(vencio ? 'Terminó' : !activa ? 'Apagada' : espera ? 'Empieza el ${fecha(DateTime.parse('${m['desde']}T00:00:00Z'))}' : 'Activa', vencio || !activa ? 'mal' : espera ? 'info' : 'bien')),
        ], despues: !s.activa ? null : Switch(value: activa, onChanged: (v) => intentar(context, () async { await s.s.actualizar('promociones', {'activa': v}, {'id': m['id'] as String}); await s.refrescarPrendas(); }, listo: v ? 'Promoción encendida' : 'Promoción apagada')));
      }()])),
    ]);
  }
}

Future<void> editarPromo(BuildContext c, Mapa? m) async {
  final s = Alcance.leer(c), nombre = TextEditingController(text: '${m?['nombre'] ?? ''}'), lleva = TextEditingController(text: '${m?['lleva'] ?? 2}'), paga = TextEditingController(text: '${m?['paga'] ?? 1}'), pct = TextEditingController(text: '${m?['porcentaje'] ?? 20}'), busca = TextEditingController();
  var tipo = '${m?['tipo'] ?? 'nxm'}', alcance = '${m?['alcance'] ?? 'todo'}', canal = '${m?['canal'] ?? 'todo'}', ofertas = m?['con_ofertas'] == true, categoria = m?['categoria_id'] as String? ?? s.categorias.firstOrNull?.id;
  DateTime desde = m?['desde'] == null ? hoyLima() : DateTime.parse('${m!['desde']}T00:00:00Z');
  DateTime? hasta = m?['hasta'] == null ? null : DateTime.parse('${m!['hasta']}T00:00:00Z');
  final prendas = {for (final x in (m?['prenda_ids'] as List? ?? const [])) '$x'};
  Mapa datos() => {
    'nombre': nombre.text.trim(), 'tipo': tipo, 'lleva': int.tryParse(lleva.text) ?? 0, 'paga': tipo == 'nxm' ? int.tryParse(paga.text) ?? 0 : null, 'porcentaje': tipo == 'nxm' ? null : int.tryParse(pct.text) ?? 0, 'alcance': alcance,
    'categoria_id': alcance == 'categoria' ? categoria : null, 'prenda_ids': alcance == 'prendas' ? prendas.toList() : <String>[], 'con_ofertas': ofertas, 'canal': canal, 'desde': fechaIso(desde), 'hasta': hasta == null ? null : fechaIso(hasta!)};
  /// Con las prendas más baratas que participan, para que se entienda antes de guardar.
  String ejemplo() {
    final d = datos();
    if (entero(d['lleva']) < 1 || (tipo == 'nxm' && (entero(d['paga']) < 1 || entero(d['paga']) >= entero(d['lleva'])))) return '';
    final k = Promo.de({...d, 'id': 'x'}), l = [for (final p in s.prendas) if (k.vale(p)) p]..sort((a, b) => a.precioFinal.compareTo(b.precioFinal));
    if (l.isEmpty) return 'Ninguna prenda participa todavía.';
    final n = k.lleva < 2 ? 1 : k.lleva, usa = [for (var i = 0; i < n; i++) l[i % l.length]], antes = redondear(usa.fold(0.0, (a, p) => a + p.precioFinal)), menos = redondear(aplicarPromos([k], [for (final p in usa) (p, 1, p.precioFinal)]).fold(0.0, (a, x) => a + x.$1));
    return 'Ejemplo: ${[for (final p in usa.toSet()) '${usa.where((x) => x == p).length} × ${p.nombre}'].join(' y ')} pasa de ${soles(antes)} a ${soles(redondear(antes - menos))}. Participan ${l.length} ${l.length == 1 ? 'prenda' : 'prendas'}.';
  }

  final ok = await abrirPanel<bool>(c, titulo: m == null ? 'Crear promoción' : 'Editar promoción', ancho: 560, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) {
    Widget t(String x) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 8), child: Text(x, style: const TextStyle(fontWeight: FontWeight.w600)));
    final muestra = ejemplo();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Opciones(tipo, const {'nxm': 'Lleva y paga (2x1)', 'porcentaje': 'Porcentaje por cantidad'}, (v) => pintar(() => tipo = v)), const SizedBox(height: 14),
      if (tipo == 'nxm') ...[
        Wrap(spacing: 8, runSpacing: 8, children: [for (final (a, b) in const [(2, 1), (3, 2), (3, 1), (4, 3)]) ActionChip(label: Text('${a}x$b'), onPressed: () => pintar(() { lleva.text = '$a'; paga.text = '$b'; }))]), const SizedBox(height: 12),
        Campos([CampoTexto('Lleva', lleva, teclado: TextInputType.number, max: 2, formatos: soloDigitos, alCambiar: (_) => pintar(() {})), CampoTexto('Paga', paga, teclado: TextInputType.number, max: 2, formatos: soloDigitos, ayuda: 'Se regalan las de menor precio', alCambiar: (_) => pintar(() {}))], minimo: 150),
      ] else Campos([CampoTexto('Desde cuántas prendas', lleva, teclado: TextInputType.number, max: 2, formatos: soloDigitos, alCambiar: (_) => pintar(() {})), CampoTexto('Descuento (%)', pct, teclado: TextInputType.number, max: 2, formatos: soloDigitos, alCambiar: (_) => pintar(() {}))], minimo: 150),
      const SizedBox(height: 14), CampoTexto('Nombre que verá el cliente', nombre, max: 60, pista: '2x1 en polos'),
      t('En qué prendas'), Opciones(alcance, {'todo': 'Todas', if (s.categorias.isNotEmpty) 'categoria': 'Una categoría', 'prendas': 'Las que escoja'}, (v) => pintar(() => alcance = v)),
      if (alcance == 'categoria') Padding(padding: const EdgeInsets.only(top: 12), child: Elegir('Categoría', categoria, {for (final x in s.categorias) x.id: x.nombre}, (v) => pintar(() => categoria = v))),
      if (alcance == 'prendas') ...[
        const SizedBox(height: 12), CampoTexto('Buscar', busca, alCambiar: (_) => pintar(() {})), const SizedBox(height: 6),
        SizedBox(height: 200, child: ListView(children: [for (final p in s.prendas) if (coincide('${p.nombre} ${p.codigo}', busca.text)) CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: prendas.contains(p.id), title: Text(p.nombre), subtitle: Text(soles(p.precioFinal)), onChanged: (v) => pintar(() => v == true ? prendas.add(p.id) : prendas.remove(p.id)))])),
      ],
      Interruptor('También en prendas con precio de oferta', ofertas, (v) => pintar(() => ofertas = v)),
      t('Dónde vale'), Opciones(canal, _canal, (v) => pintar(() => canal = v)), const SizedBox(height: 14),
      Campos([CampoFecha('Empieza', desde, (d) => pintar(() => desde = d ?? desde)), CampoFecha('Termina', hasta, (d) => pintar(() => hasta = d), quitar: true, vacio: 'Sin fecha')], minimo: 170),
      if (muestra.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: Aviso(muestra, clase: 'info')), const SizedBox(height: 18),
      BotonEspera('Guardar promoción', alTocar: () async {
        final d = datos();
        if ('${d['nombre']}'.length < 2) throw ErrorServidor('Escribe el nombre que verá el cliente.');
        if (tipo == 'nxm' && !(entero(d['paga']) >= 1 && entero(d['paga']) < entero(d['lleva']) && entero(d['lleva']) <= 24)) throw ErrorServidor('Lo que paga debe ser menos de lo que lleva.');
        if (tipo != 'nxm' && !(entero(d['lleva']) >= 1 && entero(d['lleva']) <= 24 && entero(d['porcentaje']) >= 1 && entero(d['porcentaje']) <= 90)) throw ErrorServidor('El descuento va de 1 a 90 %, desde 1 prenda.');
        if (alcance == 'prendas' && prendas.isEmpty) throw ErrorServidor('Escoge al menos una prenda.');
        if (hasta != null && hasta!.isBefore(desde)) throw ErrorServidor('La fecha en que termina va después de la que empieza.');
        m == null ? await s.s.insertar('promociones', {...d, 'tienda_id': s.id}) : await s.s.actualizar('promociones', d, {'id': m['id'] as String});
        await s.refrescarPrendas();
        if (c.mounted) Navigator.pop(c, true);
      }),
      if (m != null) Padding(padding: const EdgeInsets.only(top: 6), child: TextButton(style: TextButton.styleFrom(foregroundColor: Tinte.mal), onPressed: () async {
        if (!await confirmar(c, titulo: '¿Borrar esta promoción?', texto: 'Las ventas que ya la usaron no cambian.', si: 'Borrar', peligro: true) || !c.mounted) return;
        if (await intentar(c, () async { await s.s.borrar('promociones', {'id': m['id'] as String}); await s.refrescarPrendas(); }) && c.mounted) Navigator.pop(c, false);
      }, child: const Text('Borrar'))),
    ]);
  }));
  if (ok == true && c.mounted) avisar(c, 'Promoción guardada');
}
