/// Marcar la tienda en el mapa: se mueve el mapa y el pin queda al centro, sin copiar coordenadas.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:comun/comun.dart';
import 'package:comun/descarga.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../sesion.dart';
import '../tema.dart';
import 'comunes.dart';

/// Mapa y buscador de OpenStreetMap. Solo los usa quien ubica su tienda; la web muestra el mapa de Google.
class Cartografia {
  static http.Client cliente = http.Client();
  static String cuadro(int z, int x, int y) => 'https://tile.openstreetmap.org/$z/$x/$y.png';
  static DateTime _ultima = DateTime(2000);

  /// Lugares del Perú con ese nombre. El servicio pide no pasar de una consulta por segundo.
  static Future<List<({String nombre, Punto punto})>> buscar(String texto) async {
    final falta = const Duration(milliseconds: 1100) - DateTime.now().difference(_ultima);
    if (falta > Duration.zero) await Future<void>.delayed(falta);
    _ultima = DateTime.now();
    final r = await cliente.get(Uri.https('nominatim.openstreetmap.org', '/search', {'q': texto, 'countrycodes': 'pe', 'format': 'jsonv2', 'limit': '5', 'accept-language': 'es'})).timeout(const Duration(seconds: 9));
    if (r.statusCode != 200) throw http.ClientException('Estado ${r.statusCode}');
    return [for (final x in listaDe(jsonDecode(utf8.decode(r.bodyBytes)))) if (puntoDe('${x['lat']}', '${x['lon']}') case final p?) (nombre: '${x['display_name']}'.replaceAll(RegExp(r', (\d{5}, )?Perú$'), ''), punto: p)];
  }
}

const _lima = (lat: -12.046400, lng: -77.042800);

/// Abre el selector y guarda el punto, con el permiso para mostrarlo.
Future<void> ubicarTienda(BuildContext c) async {
  final s = Alcance.leer(c);
  final r = await abrirPanel<(Punto, bool)>(c, titulo: 'Ubica tu tienda en el mapa', ancho: 780, cuerpo: (_) => const UbicarTienda());
  if (r != null && c.mounted) await intentar(c, () => s.guardarWeb({'mapa': escribirPunto(r.$1), 'mostrar_mapa': r.$2}), listo: r.$2 ? 'Ubicación guardada. Tus clientes ya la ven en tu web.' : 'Ubicación guardada. No se muestra en tu web.');
}

/// Permiso para mostrar el mapa. Sin un punto marcado, primero pide marcarlo.
class PermisoMapa extends StatelessWidget {
  const PermisoMapa({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), marcada = coordenadas(s.web['mapa'] as String?) != null, si = marcada && s.web['mostrar_mapa'] == true;
    return Interruptor('Mostrar el mapa en mi web', si, (v) => marcada ? intentar(context, () => s.guardarWeb({'mostrar_mapa': v}), listo: v ? 'Tus clientes ya ven el mapa' : 'El mapa ya no se muestra') : ubicarTienda(context),
      nota: si ? 'Todos ven el punto exacto: está en el menú y al pie de tu web como «Dónde estamos»' : marcada ? 'Apagado: solo tú ves el punto' : 'Primero marca tu tienda con el pin');
  }
}

/// Ajustes de mapa: el punto de la tienda y el permiso para mostrarlo.
class AjustesMapa extends StatelessWidget {
  const AjustesMapa({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), p = coordenadas(s.web['mapa'] as String?), borrador = s.web['borrador'];
    final enPortada = borrador is Map && Diseno.de(Mapa.from(borrador)).inicio.bloques.any((b) => b.tipo == 'ubicacion');
    return Hoja(titulo: 'Mapa', nota: 'Marca con un pin el lugar exacto de tu tienda y decide si tus clientes lo ven.', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (p != null) ...[ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(height: 300, child: MapaGoogle(escribirPunto(p), titulo: 'Mapa de ${s.tienda!['nombre']}'))), const SizedBox(height: 14)],
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.icon(onPressed: s.activa ? () => ubicarTienda(context) : null, icon: const Icon(Icons.add_location_alt_outlined, size: 20), label: Text(p == null ? 'Marcar mi tienda' : 'Mover el pin')),
        if (p != null) TextButton(onPressed: () => intentar(context, () => s.guardarWeb({'mapa': null, 'mostrar_mapa': false}), listo: 'Punto quitado'), child: const Text('Quitar el pin')),
      ]),
      const Divider(height: 30), const PermisoMapa(),
      if (p != null && s.web['mostrar_mapa'] == true && !enPortada) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Para que salga también en tu portada, agrega el cuadro «Dónde estamos» en el constructor.', style: TextStyle(color: Tinte.tenue))),
    ]));
  }
}

class UbicarTienda extends StatefulWidget {
  const UbicarTienda({super.key});
  @override
  State<UbicarTienda> createState() => _UbicarTiendaState();
}

class _UbicarTiendaState extends State<UbicarTienda> {
  late final Sesion s = Alcance.leer(context);
  late final d = s.datosWeb();
  late final busca = TextEditingController(text: '${s.tienda!['direccion'] ?? ''}'.trim().isEmpty ? '' : [calleParaBuscar('${s.tienda!['direccion']}'), if ('${d.tienda['distrito'] ?? ''}'.isNotEmpty) enTitulo('${d.tienda['distrito']}')].join(', '));
  Punto centro = _lima;
  int zoom = 12;
  bool ocupado = false, tocado = false;
  late bool mostrar = coordenadas(s.web['mapa'] as String?) == null || s.web['mostrar_mapa'] == true;
  String nota = '';
  List<({String nombre, Punto punto})> hallados = const [];

  @override
  void initState() {
    super.initState();
    final p = coordenadas(s.web['mapa'] as String?);
    if (p != null) { centro = p; zoom = 18; } else { unawaited(_acercar()); }
  }

  @override
  void dispose() { busca.dispose(); super.dispose(); }

  void _ir(Punto p, int z) => setState(() { centro = p; zoom = z; hallados = const []; });

  /// La primera vez acerca el mapa a la dirección registrada y, si no la encuentra, a su distrito.
  Future<void> _acercar() async {
    final u = [d.tienda['distrito'], d.tienda['provincia'], d.tienda['departamento']].whereType<String>().toSet().map(enTitulo).join(', ');
    if (busca.text.isEmpty && u.isEmpty) return;
    ocupado = true;
    var hallado = false;
    for (final (q, z) in [if (busca.text.isNotEmpty) (busca.text, 18), if (u.isNotEmpty) (u, 15)]) {
      try {
        final r = await Cartografia.buscar(q);
        if (!mounted) return;
        if (tocado) break;
        if (r.isNotEmpty) { _ir(r.first.punto, z); hallado = true; break; }
      } catch (_) { break; }
    }
    if (mounted) setState(() { ocupado = false; if (!hallado && !tocado) nota = 'No encontramos tu dirección. Mueve el mapa hasta tu cuadra o busca un lugar cercano.'; });
  }

  Future<void> _buscar() async {
    final q = busca.text.trim();
    if (q.isEmpty || ocupado) return;
    final p = coordenadas(q);
    if (p != null) { setState(() => nota = ''); return _ir(p, 18); }
    if (q.startsWith('http')) return setState(() => nota = 'Ese enlace corto no trae el punto. Escribe tu dirección o mueve el mapa.');
    setState(() { ocupado = tocado = true; nota = ''; hallados = const []; });
    List<({String nombre, Punto punto})>? r;
    try { r = await Cartografia.buscar(q); } catch (_) { /* se avisa abajo */ }
    if (!mounted) return;
    setState(() {
      ocupado = false;
      if (r == null) { nota = 'El buscador no responde ahora. Puedes mover el mapa a mano.'; }
      else if (r.isEmpty) { nota = 'No encontramos ese lugar. Prueba con la calle y el distrito, sin el número.'; }
      else { hallados = r.length > 1 ? r : const []; centro = r.first.punto; zoom = 18; }
    });
  }

  Future<void> _aqui() async {
    setState(() { ocupado = tocado = true; nota = ''; });
    final p = await dondeEstoy();
    if (!mounted) return;
    setState(() { ocupado = false; if (p == null) { nota = 'No pudimos leer tu ubicación. Da permiso en el navegador o mueve el mapa.'; } else { centro = p; zoom = 19; hallados = const []; } });
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const Text('Mueve el mapa hasta que el pin quede en tu puerta.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
    CampoTexto('Busca tu dirección', busca, max: 400, alEnviar: (_) => _buscar(), ayuda: 'También puedes pegar un enlace de Google Maps', sufijo: ocupado ? const Esperando() : IconButton(tooltip: 'Buscar', onPressed: _buscar, icon: const Icon(Icons.search))),
    if (nota.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Semantics(liveRegion: true, child: Aviso(nota, clase: 'info'))),
    if (hallados.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final h in hallados) InkWell(onTap: () => setState(() { centro = h.punto; zoom = 18; }), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9), child: Row(children: [Icon(h.punto == centro ? Icons.radio_button_checked : Icons.radio_button_off, size: 19, color: Tinte.chilca), const SizedBox(width: 10), Expanded(child: Text(h.nombre, maxLines: 2, overflow: TextOverflow.ellipsis))])))])),
    const SizedBox(height: 12),
    ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(height: math.min(400, MediaQuery.sizeOf(context).height * .46), child: MapaMovible(centro: centro, zoom: zoom, alMover: (p, z) => setState(() { centro = p; zoom = z; tocado = true; })))),
    const SizedBox(height: 12),
    Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
      OutlinedButton.icon(onPressed: ocupado ? null : _aqui, icon: const Icon(Icons.my_location, size: 19), label: const Text('Estoy en la tienda ahora')),
      TextButton(onPressed: () => s.abrir(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(escribirPunto(centro))}')), child: const Text('Comprobar en Google Maps')),
    ]),
    const Divider(height: 28),
    Interruptor('Mostrar el mapa en mi web', mostrar, (v) => setState(() => mostrar = v), nota: mostrar ? 'Todos los que entren verán este punto exacto' : 'Solo tú lo verás. En tu web saldrá la dirección escrita.'), const SizedBox(height: 14),
    FilledButton(onPressed: zoom < 15 ? null : () => Navigator.pop(context, (centro, mostrar)), child: Text(zoom < 15 ? 'Acerca más el mapa para guardar' : 'Guardar esta ubicación')),
  ]);
}

/// Mapa que se arrastra con el dedo o el mouse. Se acerca con la rueda, con dos dedos, con los botones o con el teclado.
class MapaMovible extends StatefulWidget {
  const MapaMovible({super.key, required this.centro, required this.zoom, required this.alMover});
  final Punto centro;
  final int zoom;
  final void Function(Punto, int) alMover;
  static const menor = 5, mayor = 19;

  static double _ancho(int z) => 256.0 * (1 << z);
  static Offset aPixeles(Punto p, int z) { final s = math.sin(p.lat * math.pi / 180); return Offset((p.lng + 180) / 360, .5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * _ancho(z); }
  static Punto aPunto(Offset o, int z) { final n = math.pi * (1 - 2 * o.dy / _ancho(z)); return (lat: math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi, lng: o.dx / _ancho(z) * 360 - 180); }
  @override
  State<MapaMovible> createState() => _MapaMovibleState();
}

class _MapaMovibleState extends State<MapaMovible> {
  final dedos = <int, Offset>{};
  double? _separacion;
  double _rueda = 0;

  // Entre dos cuadros de pantalla llegan varios movimientos: se suman aquí, sin esperar a que se vuelva a dibujar.
  late Punto _centro = widget.centro;
  late int _zoom = widget.zoom;
  @override
  void didUpdateWidget(MapaMovible o) { super.didUpdateWidget(o); _centro = widget.centro; _zoom = widget.zoom; }

  void _correr(Offset d) { _centro = MapaMovible.aPunto(MapaMovible.aPixeles(_centro, _zoom) - d, _zoom); widget.alMover(_centro, _zoom); }
  void _acercar(int n) { final z = (_zoom + n).clamp(MapaMovible.menor, MapaMovible.mayor); if (z != _zoom) { _zoom = z; widget.alMover(_centro, z); } }
  double get _distancia { final l = dedos.values.toList(); return (l[0] - l[1]).distance; }

  void _mueve(PointerMoveEvent e) {
    if (!dedos.containsKey(e.pointer)) return;
    dedos[e.pointer] = e.localPosition;
    if (dedos.length == 1) return _correr(e.localDelta);
    if (dedos.length != 2 || _separacion == null) return;
    final r = _distancia / _separacion!;
    if (r > 1.4 || r < .7) { _separacion = _distancia; _acercar(r > 1 ? 1 : -1); }
  }

  void _suelta(PointerEvent e) { dedos.remove(e.pointer); _separacion = null; }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _correr(const Offset(50, 0)), const SingleActivator(LogicalKeyboardKey.arrowRight): () => _correr(const Offset(-50, 0)),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () => _correr(const Offset(0, 50)), const SingleActivator(LogicalKeyboardKey.arrowDown): () => _correr(const Offset(0, -50)),
      const CharacterActivator('+'): () => _acercar(1), const CharacterActivator('-'): () => _acercar(-1),
    },
    child: Focus(child: LayoutBuilder(builder: (_, m) {
      final t = m.biggest, z = widget.zoom, n = 1 << z, c = MapaMovible.aPixeles(widget.centro, z), o = c - Offset(t.width / 2, t.height / 2);
      Widget boton(IconData i, String que, VoidCallback? f) => Material(color: Colors.white, elevation: 2, borderRadius: BorderRadius.circular(8), child: IconButton(tooltip: que, onPressed: f, icon: Icon(i)));
      return Stack(clipBehavior: Clip.hardEdge, children: [
        // Se queda con el gesto: si no, el panel se desplazaría en vez del mapa.
        Positioned.fill(child: RawGestureDetector(
          gestures: {EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) { dedos[e.pointer] = e.localPosition; _separacion = dedos.length == 2 ? _distancia : null; },
            onPointerMove: _mueve, onPointerUp: _suelta, onPointerCancel: _suelta,
            onPointerSignal: (e) { if (e is PointerScrollEvent) GestureBinding.instance.pointerSignalResolver.register(e, (_) { _rueda += e.scrollDelta.dy; if (_rueda.abs() >= 60) { _acercar(_rueda < 0 ? 1 : -1); _rueda = 0; } }); },
            child: MouseRegion(cursor: SystemMouseCursors.grab, child: Semantics(label: 'Mapa. Muévelo hasta que el pin quede en tu tienda.', child: ColoredBox(color: const Color(0xFFE5EAE7), child: Stack(children: [
              for (var x = (o.dx / 256).floor(); x * 256 < o.dx + t.width; x++) for (var y = (o.dy / 256).floor(); y * 256 < o.dy + t.height; y++) if (y >= 0 && y < n)
                Positioned(key: ValueKey('$z/$x/$y'), left: x * 256 - o.dx, top: y * 256 - o.dy, width: 256, height: 256,
                  child: Image.network(Cartografia.cuadro(z, x % n, y), fit: BoxFit.fill, gaplessPlayback: true, excludeFromSemantics: true, errorBuilder: (_, _, _) => const SizedBox.shrink())),
            ])))),
          ))),
        Positioned(left: t.width / 2 - 4, top: t.height / 2 - 3, width: 8, height: 6, child: const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(color: Color(0x55000000), borderRadius: BorderRadius.all(Radius.circular(6)))))),
        Positioned(left: t.width / 2 - 25, top: t.height / 2 - 46, child: const IgnorePointer(child: Icon(Icons.location_on, size: 50, color: Tinte.cochinilla))),
        Positioned(right: 10, top: 10, child: Column(children: [boton(Icons.add, 'Acercar', z >= MapaMovible.mayor ? null : () => _acercar(1)), const SizedBox(height: 6), boton(Icons.remove, 'Alejar', z <= MapaMovible.menor ? null : () => _acercar(-1))])),
        Positioned(right: 0, bottom: 0, child: InkWell(onTap: () => Alcance.leer(context).abrir(Uri.parse('https://www.openstreetmap.org/copyright')), child: Container(color: const Color(0xDDFFFFFF), padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), child: const Text('© OpenStreetMap', style: TextStyle(fontSize: 12))))),
      ]);
    })),
  );
}
