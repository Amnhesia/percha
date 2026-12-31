/// La gestión abierta dentro de Percha Cobros, la app del celular.
library;

import 'package:comun/descarga.dart';

class Celular {
  Celular._();
  /// La versión de la app que la abrió, o null en un navegador.
  static int? version = versionApp();
  static bool get enApp => version != null;
  /// La última publicada (versionCode en apps/cobros/app/build.gradle.kts).
  static const ultima = 6;
}
