import 'dart:typed_data';

void descargar(Uint8List bytes, String nombre, String tipo) => throw UnsupportedError('Solo en el navegador');
void imprimirPdf(Uint8List bytes, {String nombre = 'percha.pdf'}) => throw UnsupportedError('Solo en el navegador');
void tituloPagina(String t) {}
void sonar() {}
Future<({double lat, double lng})?> dondeEstoy() async => null;
String paginaAnterior() => '';

final _memoria = <String, String>{};
Future<void> guardarLocal(String clave, String texto) async => _memoria[clave] = texto;
Future<String?> leerLocal(String clave) async => _memoria[clave];
Future<void> borrarLocal(String clave) async => _memoria.remove(clave);
bool hayRed() => true;
void Function() alCambiarRed(void Function(bool hay) f) => () {};
Future<void> prepararSinConexion() async {}
Future<void> recargarTodo() async {}

int? versionApp() => null;
void verCobros() {}
