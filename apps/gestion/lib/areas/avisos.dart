/// Clientes que pidieron que les avisen cuando llegue su talla.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/emision.dart';
import '../sesion.dart';
import '../tema.dart';

class PantallaAvisos extends StatefulWidget {
  const PantallaAvisos({super.key});
  @override
  State<PantallaAvisos> createState() => _PantallaAvisosState();
}

class _PantallaAvisosState extends State<PantallaAvisos> {
  int vuelta = 0;

  Future<void> _avisar(Mapa a, Mapa v, Mapa p) async {
    final s = Alcance.leer(context);
    await mandarWhatsapp(context, titulo: 'Avisar a ${a['nombre']}', celular: '${a['telefono']}', mensaje: s.redactarWa('llego_talla', {'cliente': '${a['nombre']}'.split(' ').first, 'prenda': '${p['nombre']}', 'talla': '${v['talla']}', 'color': '${v['color']}'.toLowerCase(), 'enlace': s.enlaceWeb('prenda/${p['id']}')}));
    if (!mounted) return;
    if (await confirmar(context, titulo: '¿Ya le escribiste?', texto: '${a['nombre']} saldrá de la lista.', si: 'Sí, ya le avisé') && mounted) { if (await intentar(context, () => s.s.rpc('marcar_aviso', {'p_id': a['id']})) && mounted) setState(() => vuelta++); }
  }

  @override
  Widget build(BuildContext context) => Pantalla(titulo: 'Esperan su talla', nota: 'Lo piden en tu web cuando una talla está agotada. También te dice qué conviene reponer.', ancho: 980, hijos: [
    Leer<List<Mapa>>(vuelta: vuelta, que: (s) => s.s.leer('avisos', campos: '*,variantes(id,talla,color,stock,reservado,prendas(id,nombre))', iguales: {'tienda_id': s.id, 'avisado_at': null}, orden: 'created_at', limite: 500), ver: (_, l, _) {
      if (l.isEmpty) return const Hoja(hijo: Vacio(silueta: 'vestido', texto: 'Nadie espera una talla por ahora.'));
      final por = <String, List<Mapa>>{};
      for (final a in l) { por.putIfAbsent('${a['variante_id']}', () => []).add(a); }
      int hay(List<Mapa> x) { final v = Mapa.from(x.first['variantes'] as Map); return entero(v['stock']) - entero(v['reservado'] ?? 0); }
      final grupos = por.values.toList()..sort((a, b) => (hay(b) > 0 ? 1 : 0) != (hay(a) > 0 ? 1 : 0) ? (hay(b) > 0 ? 1 : -1) : b.length.compareTo(a.length));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [for (final g in grupos) () {
        final v = Mapa.from(g.first['variantes'] as Map), p = Mapa.from(v['prendas'] as Map), n = hay(g);
        return Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Expanded(child: Text('${p['nombre']}, talla ${v['talla']} ${'${v['color']}'.toLowerCase()}', style: titular(18))), Estado(n > 0 ? 'Ya llegó: $n' : 'Agotada', n > 0 ? 'bien' : 'mal')]), const SizedBox(height: 6),
          for (final a in g) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [
            Expanded(child: Dos('${a['nombre']}', '${a['telefono']}, desde el ${momento(a['created_at'])}')),
            if (n > 0) OutlinedButton.icon(onPressed: () => _avisar(a, v, p), icon: const IconoWhatsapp(t: 19, color: Color(0xFF1B7F4B)), label: const Text('Avisar')),
            IconButton(tooltip: 'Quitar a ${a['nombre']}', onPressed: () async { final s = Alcance.leer(context); if (await intentar(context, () => s.s.rpc('marcar_aviso', {'p_id': a['id'], 'p_borrar': true})) && mounted) setState(() => vuelta++); }, icon: const Icon(Icons.close, size: 18)),
          ])),
        ]));
      }()]);
    }),
  ]);
}
