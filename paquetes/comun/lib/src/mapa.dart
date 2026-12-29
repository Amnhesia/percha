/// Dónde queda la tienda: coordenadas, enlaces de Google Maps y el mapa que se inserta en la web (no necesita clave).
library;

import 'package:material_ui/material_ui.dart';

import 'formato.dart';
import 'mapa_nulo.dart' if (dart.library.js_interop) 'mapa_web.dart';
import 'modelos.dart';

typedef Punto = ({double lat, double lng});

Punto? puntoDe(String? a, String? b) {
  final lat = double.tryParse(a ?? ''), lng = double.tryParse(b ?? '');
  return lat == null || lng == null || lat.abs() > 85 || lng.abs() > 180 ? null : (lat: lat, lng: lng);
}

/// Las coordenadas que haya en un texto: "-12.06, -77.01" o un enlace largo de Google Maps. Los enlaces cortos no las traen.
Punto? coordenadas(String? texto) {
  var t = (texto ?? '').trim();
  final suelto = RegExp(r'^\(?\s*(-?\d{1,2}\.\d{3,})\s*[,; ]\s*(-?\d{1,3}\.\d{3,})\s*\)?$').firstMatch(t);
  if (suelto != null) return puntoDe(suelto.group(1), suelto.group(2));
  if (!t.startsWith('http')) return null;
  try { t = Uri.decodeFull(t).replaceAll('%2C', ','); } catch (_) { /* se busca tal como vino */ }
  // El punto del lugar manda sobre el centro de lo que se estaba mirando.
  final lugar = RegExp(r'!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)').allMatches(t).lastOrNull ?? RegExp(r'[?&](?:q|query|ll|destination|center)=(-?\d+\.\d+),\s*(-?\d+\.\d+)').firstMatch(t) ?? RegExp(r'@(-?\d+\.\d+),(-?\d+\.\d+)').firstMatch(t);
  return lugar == null ? null : puntoDe(lugar.group(1), lugar.group(2));
}

String escribirPunto(Punto p) => '${p.lat.toStringAsFixed(6)},${p.lng.toStringAsFixed(6)}';

/// Lo que Google debe buscar para ubicar la tienda: el punto marcado, si permitió mostrarlo, o su dirección. Vacío si no hay ninguno.
String lugarDeTienda(DatosTienda d) {
  final m = d.permiteMapa ? '${d.web['mapa'] ?? ''}'.trim() : '', p = coordenadas(m);
  if (p != null) return escribirPunto(p);
  if (m.isNotEmpty && !m.startsWith('http')) return m;
  return '${d.tienda['direccion'] ?? ''}'.trim().isEmpty ? '' : '${d.direccionCompleta}, Perú';
}

String mapaInsertado(String lugar, {int zoom = 17}) => 'https://maps.google.com/maps?q=${Uri.encodeComponent(lugar)}&t=m&z=$zoom&output=embed&iwloc=near&hl=es';

/// Abre la ruta hasta la tienda. Si se guardó un enlace propio, se respeta.
String enlaceMapa(DatosTienda d) {
  final m = d.permiteMapa ? '${d.web['mapa'] ?? ''}'.trim() : '';
  if (m.startsWith('https://') && coordenadas(m) == null) return m;
  final l = lugarDeTienda(d);
  return 'https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(l.isEmpty ? d.nombre : l)}';
}

/// El mapa de Google dentro de la página. No se mueve hasta que se toca, para no atrapar a quien solo va bajando.
class MapaGoogle extends StatelessWidget {
  const MapaGoogle(this.lugar, {super.key, required this.titulo, this.zoom = 17, this.interactivo = true});
  final String lugar, titulo;
  final int zoom;
  final bool interactivo;
  @override
  Widget build(BuildContext context) => Semantics(label: titulo, child: MarcoMapa(url: mapaInsertado(lugar, zoom: zoom), titulo: titulo, interactivo: interactivo));
}

/// Dibujo que ocupa el lugar del mapa en las miniaturas.
class MapaDibujado extends StatelessWidget {
  const MapaDibujado(this.fondo, this.linea, this.pin, {super.key});
  final Color fondo, linea, pin;
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Calles(fondo, linea), child: Center(child: Icon(Icons.location_on, size: 48, color: pin)));
}

class _Calles extends CustomPainter {
  const _Calles(this.fondo, this.linea);
  final Color fondo, linea;
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = fondo);
    canvas.clipRect(Offset.zero & s);
    void calle(Offset a, Offset b, double g) => canvas.drawLine(a, b, Paint()..color = linea..strokeWidth = g);
    calle(Offset(0, s.height * .3), Offset(s.width, s.height * .18), 12);
    calle(Offset(0, s.height * .78), Offset(s.width, s.height * .64), 8);
    calle(Offset(s.width * .24, 0), Offset(s.width * .34, s.height), 9);
    calle(Offset(s.width * .7, 0), Offset(s.width * .78, s.height), 13);
    calle(Offset(s.width * .3, s.height * .54), Offset(s.width * .74, s.height * .46), 6);
  }

  @override
  bool shouldRepaint(_Calles o) => o.fondo != fondo || o.linea != linea;
}

/// "Jr. Gamarra 740, interior 12" se busca mejor como "Jirón Gamarra 740".
String calleParaBuscar(String direccion) {
  var t = enTitulo(direccion.split(RegExp(r',|\b(?:interior|int|stand|tienda|tda|piso|oficina|of|dpto|mz|lt)\b\.?', caseSensitive: false)).first.trim());
  const largas = {'jr': 'Jirón', 'av': 'Avenida', 'ca': 'Calle', 'cl': 'Calle', 'psje': 'Pasaje', 'pje': 'Pasaje', 'prol': 'Prolongación', 'urb': 'Urbanización', 'carr': 'Carretera'};
  t = t.replaceFirstMapped(RegExp(r'^([a-zA-Z]{2,5})\.?\s+'), (m) => largas[m.group(1)!.toLowerCase()] == null ? m.group(0)! : '${largas[m.group(1)!.toLowerCase()]} ');
  return t;
}
