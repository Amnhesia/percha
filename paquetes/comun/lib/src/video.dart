/// Videos: de YouTube, TikTok, Instagram, Facebook o Vimeo por su enlace, o uno corto subido por la tienda.
library;

import 'package:material_ui/material_ui.dart';

import 'marco_nulo.dart' if (dart.library.js_interop) 'marco_html.dart';
import 'modelos.dart';

class VideoEnlace {
  const VideoEnlace(this.red, this.insertado, {this.vertical = false, this.miniatura});
  final String red, insertado;
  final bool vertical;

  /// Foto del video, si la red la da sin permiso.
  final String? miniatura;
}

/// Lee el enlace de un video. null: no es de una de estas redes, o es un enlace corto que no dice cuál video es.
VideoEnlace? videoDe(String enlace) {
  final u = Uri.tryParse(enlace.trim().startsWith('http') ? enlace.trim() : 'https://${enlace.trim()}');
  if (u == null || !u.host.contains('.')) return null;
  final casa = u.host.toLowerCase().replaceFirst(RegExp(r'^(www|m|web)\.'), ''), ruta = u.path;
  String? sacar(String patron, [String? de]) => RegExp(patron).firstMatch(de ?? ruta)?.group(1);
  switch (casa) {
    case 'youtube.com' || 'youtu.be' || 'youtube-nocookie.com' || 'music.youtube.com':
      final corto = sacar(r'/shorts/([\w-]{11})(?![\w-])');
      final id = corto ?? (casa == 'youtu.be' ? sacar(r'^/([\w-]{11})(?![\w-])') : sacar(r'^([\w-]{11})$', u.queryParameters['v'] ?? '') ?? sacar(r'/(?:embed|live|v)/([\w-]{11})(?![\w-])'));
      return id == null ? null : VideoEnlace('YouTube', 'https://www.youtube-nocookie.com/embed/$id?autoplay=1&rel=0&playsinline=1&modestbranding=1', vertical: corto != null, miniatura: 'https://img.youtube.com/vi/$id/hqdefault.jpg');
    case 'vimeo.com' || 'player.vimeo.com':
      final id = sacar(r'/(\d{6,12})(?:/|$)'), clave = sacar(r'/\d{6,12}/([0-9a-f]{6,})') ?? u.queryParameters['h'];
      return id == null ? null : VideoEnlace('Vimeo', 'https://player.vimeo.com/video/$id?autoplay=1${clave == null || !RegExp(r'^[0-9a-f]+$').hasMatch(clave) ? '' : '&h=$clave'}');
    case 'tiktok.com':
      final id = sacar(r'/(?:video|v1|v)/(\d{15,22})');
      return id == null ? null : VideoEnlace('TikTok', 'https://www.tiktok.com/player/v1/$id?autoplay=1&rel=0', vertical: true);
    case 'instagram.com':
      final id = sacar(r'/(?:reel|reels|p|tv)/([\w-]{5,40})');
      return id == null ? null : VideoEnlace('Instagram', 'https://www.instagram.com/reel/$id/embed/', vertical: true);
    case 'facebook.com':
      final id = sacar(r'/(?:videos/(?:[^/]+/)?|reel/)(\d{8,20})') ?? sacar(r'^(\d{8,20})$', u.queryParameters['v'] ?? '');
      if (id == null) return null;
      final reel = ruta.contains('/reel/');
      return VideoEnlace('Facebook', 'https://www.facebook.com/plugins/video.php?href=${Uri.encodeComponent(reel ? 'https://www.facebook.com/reel/$id' : 'https://www.facebook.com/watch/?v=$id')}&show_text=false&autoplay=true', vertical: reel);
    default:
      return null;
  }
}

/// Por qué no sirve un enlace, dicho para quien lo pegó. null si sirve o está vacío.
String? problemaVideo(String enlace) {
  final t = enlace.trim();
  if (t.isEmpty || videoDe(t) != null) return null;
  if (RegExp(r'(vm|vt)\.tiktok\.com|tiktok\.com/t/|fb\.watch|facebook\.com/share').hasMatch(t)) return 'Ese enlace es corto. Ábrelo en el navegador y copia el que aparece arriba.';
  return 'No reconocemos ese video. Usa el enlace de YouTube, TikTok, Instagram, Facebook o Vimeo.';
}

/// Página de otro sitio dentro de la web. Se carga recién cuando se muestra.
class MarcoVideo extends StatelessWidget {
  const MarcoVideo(this.url, {super.key, required this.titulo});
  final String url, titulo;
  @override
  Widget build(BuildContext context) => Semantics(label: titulo, child: MarcoExterno(url: url, titulo: titulo));
}

/// Video corto de la tienda. Con [solo], arranca sin sonido y se repite, como una portada que se mueve.
class VideoPropio extends StatelessWidget {
  const VideoPropio(this.ruta, {super.key, this.solo = false, this.portada, this.titulo = 'Video de la tienda', this.arrancar = false, this.contener = false});
  final String ruta, titulo;
  final bool solo, arrancar, contener;
  final String? portada;
  @override
  Widget build(BuildContext context) => Semantics(label: titulo, child: VideoHtml(
    url: Archivos.video(ruta), solo: solo && !MediaQuery.disableAnimationsOf(context), arrancar: arrancar, controles: !solo, contener: contener, titulo: titulo,
    portada: portada == null || portada!.isEmpty ? null : Archivos.url(portada!)));
}
