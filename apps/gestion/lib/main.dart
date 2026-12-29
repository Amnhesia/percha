import 'package:comun/comun.dart';
import 'package:comun/descarga.dart' show prepararSinConexion;
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'rutas.dart';
import 'servidor.dart';
import 'sesion.dart';
import 'tema.dart';
import 'version.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Config.rutasLimpias) usePathUrlStrategy();
  Archivos.base = Config.url;
  await Supabase.initialize(url: Config.url, publishableKey: Config.clave, postgrestOptions: const PostgrestClientOptions(schema: 'percha'));
  final s = Sesion(ServidorSupabase(Supabase.instance.client));
  runApp(GestionApp(s));
  if (!Config.demo) prepararSinConexion().ignore();
  Version.vigilar();
  await s.iniciar();
}

class GestionApp extends StatefulWidget {
  const GestionApp(this.sesion, {super.key, this.inicial});
  final Sesion sesion;
  final String? inicial;
  @override
  State<GestionApp> createState() => _GestionAppState();
}

class _GestionAppState extends State<GestionApp> {
  late final rutas = crearRutas(widget.sesion, inicial: widget.inicial);
  final tema = temaGestion();
  @override
  Widget build(BuildContext context) => Alcance(sesion: widget.sesion, child: MaterialApp.router(
    title: 'Percha', debugShowCheckedModeBanner: false, theme: tema, routerConfig: rutas,
    locale: const Locale('es', 'PE'), supportedLocales: const [Locale('es', 'PE'), Locale('es')], localizationsDelegates: GlobalMaterialLocalizations.delegates,
  ));
}
