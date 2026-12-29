import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

String _url(Uint8List b, String tipo) => web.URL.createObjectURL(web.Blob([b.toJS].toJS, web.BlobPropertyBag(type: tipo)));

void descargar(Uint8List bytes, String nombre, String tipo) {
  final u = _url(bytes, tipo);
  final a = web.HTMLAnchorElement()..href = u..download = nombre;
  web.document.body!.append(a);
  a.click();
  a.remove();
  Future<void>.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(u));
}

/// Abre el diálogo de impresión del navegador; si no puede (celulares), abre el PDF.
void imprimirPdf(Uint8List bytes) {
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
