import 'package:comun/comun.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'control.dart';
import 'marco_web.dart';
import 'paginas/bolsa.dart';
import 'paginas/catalogo.dart';
import 'paginas/comprobante.dart';
import 'paginas/inicio.dart';
import 'paginas/pedido.dart';
import 'paginas/prenda.dart';
import 'paginas/reclamos.dart';
import 'paginas/textos.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Config.rutasLimpias) usePathUrlStrategy();
  Archivos.base = Config.url;
  // ¿Es la web de una sola tienda? Por compilación o porque el dominio es suyo.
  final host = Uri.base.host.replaceFirst('www.', '');
  final compartido = host.isEmpty || host == 'localhost' || RegExp(r'^[\d.]+$').hasMatch(host) || host.endsWith('github.io') || host.endsWith('workers.dev');
  Mapa? propia;
  final clave = Config.tienda.isNotEmpty ? Config.tienda : (compartido ? '' : host);
  if (clave.isNotEmpty) {
    try {
      final r = await llamar('tienda_publica', {'p_clave': clave});
      if (r != null) propia = Mapa.from(r as Map);
    } catch (_) {/* se resuelve como tienda compartida y muestra el aviso */}
  }
  final c = Control(unica: propia != null || Config.tienda.isNotEmpty);
  if (propia != null) {
    c.clave = clave;
    await c.usar(propia);
  } else if (Config.tienda.isNotEmpty) {
    c.cargar(Config.tienda);
  }
  runApp(TiendaApp(c));
}

GoRouter crearRutas(Control c, {String? inicial}) {
  Page<void> pagina(GoRouterState s, Widget w) => NoTransitionPage(key: s.pageKey, child: w);
  Widget con(GoRouterState s, Widget Function() f) {
    final k = c.unica ? c.clave : (s.pathParameters['tienda'] ?? '');
    if (k != c.clave && !c.unica) WidgetsBinding.instance.addPostFrameCallback((_) => c.cargar(k));
    return f();
  }

  List<RouteBase> hijas() => [
    GoRoute(path: 'catalogo', pageBuilder: (_, s) => pagina(s, con(s, () => PaginaCatalogo(filtros: s.uri.queryParameters)))),
    GoRoute(path: 'prenda/:id', pageBuilder: (_, s) => pagina(s, con(s, () => PaginaPrenda(s.pathParameters['id']!, key: ValueKey(s.pathParameters['id']))))),
    GoRoute(path: 'bolsa', pageBuilder: (_, s) => pagina(s, con(s, () => const PaginaBolsa()))),
    GoRoute(path: 'pedido/:token', pageBuilder: (_, s) => pagina(s, con(s, () => PaginaPedido(s.pathParameters['token']!, key: ValueKey(s.pathParameters['token']))))),
    GoRoute(path: 'comprobante', pageBuilder: (_, s) => pagina(s, con(s, () => const PaginaBuscarComprobante()))),
    GoRoute(path: 'reclamos', pageBuilder: (_, s) => pagina(s, con(s, () => const PaginaReclamos()))),
    GoRoute(path: 'reclamo/:token', pageBuilder: (_, s) => pagina(s, con(s, () => PaginaReclamo(s.pathParameters['token']!)))),
    GoRoute(path: 'cambios', pageBuilder: (_, s) => pagina(s, con(s, () => const PaginaCambios()))),
    GoRoute(path: 'ubicacion', pageBuilder: (_, s) => pagina(s, con(s, () => const PaginaUbicacion()))),
    GoRoute(path: 'privacidad', pageBuilder: (_, s) => pagina(s, con(s, () => const PaginaPrivacidad()))),
    GoRoute(path: 'p/:pagina', pageBuilder: (_, s) => pagina(s, con(s, () => PaginaPropia(s.pathParameters['pagina']!)))),
  ];
  return GoRouter(initialLocation: inicial, routes: [
    GoRoute(path: '/cpe/:token', pageBuilder: (_, s) => pagina(s, PaginaComprobante(s.pathParameters['token']!))),
    if (c.unica) GoRoute(path: '/', pageBuilder: (_, s) => pagina(s, con(s, () => const PaginaPropia('inicio'))), routes: hijas())
    else ...[
      GoRoute(path: '/', pageBuilder: (_, s) => pagina(s, const PaginaSinTienda())),
      GoRoute(path: '/:tienda', pageBuilder: (_, s) => pagina(s, con(s, () => const PaginaPropia('inicio'))), routes: hijas()),
    ],
  ], errorBuilder: (context, _) => c.datos == null ? const PaginaSinTienda() : MarcoWeb(titulo: 'No encontrado', hijo: const _NoHay()));
}

class _NoHay extends StatelessWidget {
  const _NoHay();
  @override
  Widget build(BuildContext context) => Text('Esta página no existe. Usa el menú para seguir mirando.', style: EntornoWeb.de(context).estilo.cuerpo(t: 18));
}

class TiendaApp extends StatefulWidget {
  const TiendaApp(this.control, {super.key, this.inicial});
  final Control control;
  final String? inicial;
  @override
  State<TiendaApp> createState() => _TiendaAppState();
}

class _TiendaAppState extends State<TiendaApp> {
  late final rutas = crearRutas(widget.control, inicial: widget.inicial);
  @override
  Widget build(BuildContext context) => Alcance(control: widget.control, child: ListenableBuilder(listenable: widget.control, builder: (_, _) => MaterialApp.router(
    title: widget.control.datos?.nombre ?? 'Tienda', debugShowCheckedModeBanner: false, theme: widget.control.estilo.material, routerConfig: rutas,
    locale: const Locale('es', 'PE'), supportedLocales: const [Locale('es', 'PE'), Locale('es')], localizationsDelegates: GlobalMaterialLocalizations.delegates,
  )));
}
