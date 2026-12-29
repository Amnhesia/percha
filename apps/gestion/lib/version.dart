/// Avisa cuando se publicó una versión nueva: una pestaña abierta sigue con la que cargó, aunque pasen días.
library;

import 'dart:async';
import 'dart:convert';

import 'package:comun/descarga.dart' show recargarTodo;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'piezas/comunes.dart';

class Version {
  Version._();

  static final hayNueva = ValueNotifier(false);
  static AppLifecycleListener? _oye;
  static DateTime _ultima = DateTime(2000);

  /// Flutter deja en version.json el número con que se compiló lo que está publicado.
  static Future<int?> Function() publicada = () async {
    final r = await http.get(Uri.base.removeFragment().resolve('version.json')).timeout(const Duration(seconds: 15));
    return r.statusCode == 200 ? int.tryParse('${(jsonDecode(r.body) as Map)['build_number']}') : null;
  };

  static void vigilar() {
    if (Config.compilacion == 0 || _oye != null) return;
    _oye = AppLifecycleListener(onResume: () { if (DateTime.now().difference(_ultima).inMinutes >= 1) revisar().ignore(); });
    Timer.periodic(const Duration(minutes: 15), (_) => revisar().ignore());
    revisar().ignore();
  }

  static Future<void> revisar({int actual = Config.compilacion}) async {
    if (hayNueva.value) return;
    _ultima = DateTime.now();
    try { hayNueva.value = (await publicada() ?? 0) > actual; } catch (_) {/* sin internet: se vuelve a mirar después */}
  }
}

/// No recarga sola: podría haber una venta a medias.
class AvisoVersion extends StatelessWidget {
  const AvisoVersion({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: Version.hayNueva, builder: (_, hay, _) => !hay ? const SizedBox.shrink() : Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0), child: Aviso('Hay una versión nueva de Percha. Termina lo que estés haciendo y actualiza.', clase: 'info', accion: BotonEspera('Actualizar', alTocar: recargarTodo))));
}
