import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

String _url(Uint8List b, String tipo) => web.URL.createObjectURL(web.Blob([b.toJS].toJS, web.BlobPropertyBag(type: tipo)));

/// Lo que presta la app del celular (apps/cobros, Administrar.kt) cuando la gestión se abre dentro de ella.
extension type _App(JSObject o) implements JSObject {
  external int version();
  external void imprimir(String datos, String nombre);
  external void guardar(String datos, String nombre);
  external void cobros();
}
_App? get _app => web.window.has('PerchaApp') ? _App(web.window['PerchaApp']) : null;

/// La versión de Percha Cobros que tiene abierta la gestión, o null en un navegador.
int? versionApp() => _app?.version();
/// Vuelve a la pantalla de los cobros en la app.
void verCobros() => _app?.cobros();

void descargar(Uint8List bytes, String nombre, String tipo) {
  final app = _app;
  if (app != null) return app.guardar(base64Encode(bytes), nombre);
  final u = _url(bytes, tipo);
  final a = web.HTMLAnchorElement()..href = u..download = nombre;
  web.document.body!.append(a);
  a.click();
  a.remove();
  Future<void>.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(u));
}

/// Abre el diálogo de impresión del navegador; si no puede (celulares), abre el PDF.
void imprimirPdf(Uint8List bytes, {String nombre = 'percha.pdf'}) {
  final app = _app;
  if (app != null) return app.imprimir(base64Encode(bytes), nombre);
  final u = _url(bytes, 'application/pdf');
  final movil = RegExp('Android|iPhone|iPad').hasMatch(web.window.navigator.userAgent);
  if (movil) {
    web.window.open(u, '_blank');
    return;
  }
  web.document.getElementById('percha-impresion')?.remove();
  final f = web.HTMLIFrameElement()..id = 'percha-impresion'..src = u;
  f.style.cssText = 'position:fixed;width:1px;height:1px;right:0;bottom:0;border:0;opacity:0';
  f.onload = ((web.Event _) {
    f.contentWindow?.focus();
    f.contentWindow?.print();
  }).toJS;
  web.document.body!.append(f);
}

void tituloPagina(String t) => web.document.title = t;

/// Aviso corto de pedido nuevo.
void sonar() {
  try {
    final c = web.AudioContext();
    for (final (i, hz) in const [880.0, 1174.0].indexed) {
      final o = c.createOscillator(), g = c.createGain();
      o.frequency.value = hz;
      g.gain.value = .08;
      o.connect(g);
      g.connect(c.destination);
      o.start(c.currentTime + i * .18);
      o.stop(c.currentTime + i * .18 + .15);
    }
  } catch (_) {}
}

/// La ubicación del equipo, si la persona lo permite en el navegador.
Future<({double lat, double lng})?> dondeEstoy() {
  final r = Completer<({double lat, double lng})?>();
  web.window.navigator.geolocation.getCurrentPosition(
    ((web.GeolocationPosition p) => r.complete((lat: p.coords.latitude, lng: p.coords.longitude))).toJS,
    ((web.GeolocationPositionError _) => r.complete(null)).toJS,
    web.PositionOptions(enableHighAccuracy: true, timeout: 12000, maximumAge: 0));
  return r.future.timeout(const Duration(seconds: 20), onTimeout: () => null);
}

/// La página desde donde llegó, si el navegador la dice.
String paginaAnterior() => web.document.referrer;

// ---------- Sin internet ----------
// En la caché del navegador caben cientos de megas; en localStorage, cinco.
Future<web.Cache> _datos() => web.window.caches.open('percha-datos').toDart;
web.RequestInfo _ruta(String clave) => Uri.base.resolve('/percha-local/${Uri.encodeComponent(clave)}').toString().toJS;
Future<void> guardarLocal(String clave, String texto) async => (await _datos()).put(_ruta(clave), web.Response(texto.toJS)).toDart;
Future<String?> leerLocal(String clave) async { final r = await (await _datos()).match(_ruta(clave)).toDart; return r == null ? null : (await r.text().toDart).toDart; }
Future<void> borrarLocal(String clave) async => (await _datos()).delete(_ruta(clave)).toDart;
bool hayRed() => web.window.navigator.onLine;
void Function() alCambiarRed(void Function(bool hay) f) {
  final si = ((web.Event _) => f(true)).toJS, no = ((web.Event _) => f(false)).toJS;
  web.window..addEventListener('online', si)..addEventListener('offline', no);
  return () => web.window..removeEventListener('online', si)..removeEventListener('offline', no);
}

/// Guarda la aplicación en el equipo para poder abrirla sin internet (web/sw.js).
Future<void> prepararSinConexion() async {
  if (!web.window.isSecureContext) return;
  try {
    final sw = web.window.navigator.serviceWorker;
    await sw.register('sw.js'.toJS).toDart;
    final listo = await sw.ready.toDart;
    // La primera vez los archivos cargaron antes de que él existiera: se le dice cuáles son.
    final l = [Uri.base.removeFragment().toString(), for (final e in web.window.performance.getEntriesByType('resource').toDart) e.name];
    listo.active?.postMessage(l.jsify());
  } catch (_) {/* ventana privada o navegador viejo: se trabaja solo con internet */}
}

/// Recarga con lo último publicado (herramientas/numerar.mjs hace que no se use lo que ya estaba guardado).
Future<void> recargarTodo() async => web.window.location.reload();
