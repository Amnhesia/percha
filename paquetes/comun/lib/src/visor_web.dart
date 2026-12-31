import 'dart:js_interop';
import 'dart:typed_data';

extension type _Visor._(JSObject _) implements JSObject {
  external JSPromise<JSArray<JSUint8Array>> paginas(JSUint8Array bytes, int ancho, int tope);
}
Future<_Visor>? _visor;

/// Las primeras páginas de un PDF como imágenes PNG de [ancho] píxeles (web/pdfjs/visor.js).
Future<List<Uint8List>> paginasPdf(Uint8List pdf, {int ancho = 900, int tope = 1}) async {
  final v = await (_visor ??= importModule(Uri.base.resolve('pdfjs/visor.js').toString().toJS).toDart.then((m) => m as _Visor).onError((Object e, _) { _visor = null; throw e; }));
  // El lector se queda con los bytes: se le da una copia.
  final r = await v.paginas(Uint8List.fromList(pdf).toJS, ancho, tope).toDart;
  return [for (final x in r.toDart) x.toDart];
}
