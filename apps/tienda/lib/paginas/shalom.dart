import 'dart:math';

import 'package:comun/comun.dart';
import 'package:comun/descarga.dart';
import 'package:material_ui/material_ui.dart';

import '../control.dart';

const rastreoShalom = 'https://shalom.com.pe/rastrea';

/// Una agencia de Shalom, tal como la publica su web.
class Agencia {
  Agencia(this.id, this.nombre, this.direccion, this.distrito, this.provincia, this.departamento, this.lat, this.lng, this.horario);
  factory Agencia.de(List l) => Agencia(entero(l[0]), '${l[1]}', '${l[2]}', '${l[3]}', '${l[4]}', '${l[5]}', (l[6] as num?)?.toDouble(), (l[7] as num?)?.toDouble(), '${l[8] ?? ''}');
  final int id;
  final String nombre, direccion, distrito, provincia, departamento, horario;
  final double? lat, lng;

  String get lugar => lugarDe(distrito, provincia, departamento);
  late final _todo = plano('$lugar $nombre $direccion'), _lugar = plano(lugar);
  static String plano(String s) => sinTildes(s).toLowerCase().replaceAll(RegExp(r'[^a-z0-9ñ ]+'), ' ');

  /// «La Esperanza, Trujillo, La Libertad», sin repetir cuando se llaman igual.
  static String lugarDe(Object? d, Object? p, Object? r) => {for (final x in [d, p, r]) if ('${x ?? ''}'.isNotEmpty) '$x'}.join(', ');

  double km(({double lat, double lng}) de) {
    double r(double x) => x * pi / 180;
    final a = pow(sin(r(lat! - de.lat) / 2), 2) + cos(r(de.lat)) * cos(r(lat!)) * pow(sin(r(lng! - de.lng) / 2), 2);
    return 12742 * asin(sqrt(a));
  }
}

/// Todas las palabras deben estar; primero las que coinciden en el lugar y no solo en la dirección.
List<Agencia> buscarAgencias(List<Agencia> l, String texto) {
  final p = Agencia.plano(texto).split(' ').where((x) => x.isNotEmpty).toList();
  if (p.isEmpty) return l;
  final enLugar = <Agencia>[], otras = <Agencia>[];
  for (final a in l) { if (p.every(a._lugar.contains)) { enLugar.add(a); } else if (p.every(a._todo.contains)) { otras.add(a); } }
  return [...enLugar, ...otras];
}

/// Buscador de agencias: por ciudad, distrito o calle, o por cercanía.
Future<Agencia?> elegirAgencia(BuildContext context, List<Agencia> todas) => showDialog<Agencia>(context: context, builder: (_) => _Buscador(todas));

class _Buscador extends StatefulWidget {
  const _Buscador(this.todas);
  final List<Agencia> todas;
  @override
  State<_Buscador> createState() => _BuscadorState();
}

class _BuscadorState extends State<_Buscador> {
  final texto = TextEditingController();
  ({double lat, double lng})? yo;
  bool ubicando = false;
  String? aviso;
  @override
  void dispose() { texto.dispose(); super.dispose(); }

  Future<void> _cerca() async {
    setState(() { ubicando = true; aviso = null; });
    final u = await dondeEstoy();
    if (mounted) setState(() { ubicando = false; yo = u; if (u != null) texto.clear(); aviso = u == null ? 'No pudimos ver tu ubicación. Escribe tu ciudad o distrito.' : null; });
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context).estilo, m = MediaQuery.sizeOf(context), chico = m.width < 700, de = yo;
    var l = buscarAgencias(widget.todas, texto.text);
    if (de != null) l = [for (final a in l) if (a.lat != null) a]..sort((a, b) => a.km(de).compareTo(b.km(de)));
    final cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 14, 8, 6), child: Row(children: [Expanded(child: Semantics(header: true, child: Text('Elige tu agencia Shalom', style: s.titulo('S')))), IconButton(tooltip: 'Cerrar', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: TextField(controller: texto, autofocus: !chico, onChanged: (_) => setState(() {}), textInputAction: TextInputAction.search, decoration: const InputDecoration(labelText: 'Ciudad, distrito o calle', prefixIcon: Icon(Icons.search)))),
      Padding(padding: const EdgeInsets.fromLTRB(12, 6, 20, 6), child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
        TextButton.icon(onPressed: ubicando ? null : de == null ? _cerca : () => setState(() => yo = null), icon: Icon(de == null ? Icons.near_me_outlined : Icons.close, size: 19), label: Text(ubicando ? 'Buscando dónde estás' : de == null ? 'Ver las más cercanas a mí' : 'Quitar cercanía')),
        Semantics(liveRegion: true, child: Text(aviso ?? (l.length == 1 ? '1 agencia' : '${l.length} agencias'), style: s.cuerpo(t: 14, color: s.tenue))),
      ])),
      Divider(height: 1, color: s.linea),
      Expanded(child: l.isEmpty ? Padding(padding: const EdgeInsets.all(24), child: Text('No hay agencias con ese nombre. Prueba con la provincia o el departamento.', style: s.cuerpo()))
          : ListView.separated(padding: const EdgeInsets.symmetric(vertical: 6), itemCount: l.length, separatorBuilder: (_, _) => Divider(height: 1, indent: 20, endIndent: 20, color: s.linea), itemBuilder: (_, i) { final a = l[i]; return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4), onTap: () => Navigator.pop(context, a),
              title: Text(a.nombre, style: s.cuerpo(peso: 700)), trailing: de == null ? null : Text(a.km(de) < 1 ? '${(a.km(de) * 1000).round()} m' : '${a.km(de).toStringAsFixed(a.km(de) < 10 ? 1 : 0)} km', style: s.cuerpo(t: 14, peso: 600)),
              subtitle: Text('${a.lugar}\n${a.direccion}', style: s.cuerpo(t: 14, color: s.tenue))); })),
    ]);
    return chico ? Dialog.fullscreen(backgroundColor: s.fondo, child: SafeArea(child: cuerpo)) : Dialog(backgroundColor: s.fondo, child: SizedBox(width: 620, height: min(720, m.height - 80), child: cuerpo));
  }
}

/// La agencia de un pedido: nombre, lugar, dirección, horario y cómo llegar.
class FichaAgencia extends StatelessWidget {
  const FichaAgencia({super.key, required this.nombre, this.lugar = '', this.direccion = '', this.horario = '', this.lat, this.lng, this.alCambiar});
  FichaAgencia.de(Agencia a, {super.key, this.alCambiar}) : nombre = a.nombre, lugar = a.lugar, direccion = a.direccion, horario = a.horario, lat = a.lat, lng = a.lng;
  FichaAgencia.pedido(Map a, {super.key}) : nombre = '${a['nombre']}', lugar = Agencia.lugarDe(a['distrito'], a['provincia'], a['departamento']), direccion = '${a['direccion'] ?? ''}', horario = '${a['horario'] ?? ''}', lat = (a['lat'] as num?)?.toDouble(), lng = (a['lng'] as num?)?.toDouble(), alCambiar = null;
  final String nombre, lugar, direccion, horario;
  final double? lat, lng;
  final VoidCallback? alCambiar;

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), s = c.estilo;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Agencia $nombre', style: s.cuerpo(t: 17, peso: 700)),
      for (final x in [lugar, direccion, horario]) if (x.isNotEmpty) Text(x, style: s.cuerpo(t: 15, color: s.tenue)),
      Wrap(spacing: 4, children: [
        if (alCambiar != null) TextButton(onPressed: alCambiar, child: const Text('Cambiar agencia')),
        if (lat != null && lng != null) TextButton.icon(onPressed: () => c.abrir(Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng')), icon: const Icon(Icons.place_outlined, size: 19), label: const Text('Ver en el mapa')),
      ]),
    ]);
  }
}
