library;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'areas/acceso.dart';
import 'areas/ajustes.dart';
import 'areas/caja.dart';
import 'areas/clientes.dart';
import 'areas/constructor.dart';
import 'areas/hoy.dart';
import 'areas/impresos.dart';
import 'areas/ingreso.dart';
import 'areas/pedidos.dart';
import 'areas/plataforma.dart';
import 'areas/prenda_editor.dart';
import 'areas/prendas.dart';
import 'areas/reportes.dart';
import 'areas/vender.dart';
import 'areas/ventas.dart';
import 'areas/avisos.dart';
import 'areas/creditos.dart';
import 'areas/guias.dart';
import 'areas/gastos.dart';
import 'areas/locales.dart';
import 'areas/medidas.dart';
import 'areas/pagos.dart';
import 'areas/promociones.dart';
import 'areas/separaciones.dart';
import 'areas/visitas.dart';
import 'areas/web.dart';
import 'areas/web_ajustes.dart';
import 'areas/web_reclamos.dart';
import 'marco.dart';
import 'sesion.dart';
import 'tema.dart';

const _soloAdmin = ['/web', '/ajustes', '/ventas/reportes', '/ventas/gastos', '/ventas/pagos', '/prendas/nueva', '/prendas/ingreso', '/prendas/traslados', '/prendas/promociones', '/prendas/medidas'];

/// Mientras abre. Si es la primera vez en este equipo y no hay internet, lo dice y deja reintentar.
class _Cargando extends StatelessWidget {
  const _Cargando(this.s);
  final Sesion s;
  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: ListenableBuilder(listenable: s, builder: (_, _) => s.errorInicio == null ? const CircularProgressIndicator() : Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
    const Icon(Icons.cloud_off_outlined, size: 46, color: Tinte.tenue), const SizedBox(height: 14), Text(s.errorInicio!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)), const SizedBox(height: 18), FilledButton(onPressed: s.iniciar, child: const Text('Intentar de nuevo')),
  ])))));
}

GoRouter crearRutas(Sesion s, {String? inicial}) {
  Page<void> p(GoRouterState st, Widget w) => NoTransitionPage(key: st.pageKey, child: w);
  GoRoute r(String ruta, Widget Function(GoRouterState) w) => GoRoute(path: ruta, pageBuilder: (_, st) => p(st, w(st)));
  return GoRouter(
    initialLocation: inicial, refreshListenable: s,
    redirect: (_, st) {
      final donde = st.matchedLocation;
      if (donde == '/clave') return null;          // el enlace del correo funciona sin sesión
      if (!s.lista) return donde == '/cargando' ? null : '/cargando?ir=${Uri.encodeComponent('${st.uri}')}';
      if (!s.dentro) return donde == '/entrar' ? null : '/entrar';
      final ir = st.uri.queryParameters['ir'];
      final inicio = s.tienda != null ? (s.sinConexion ? '/vender' : '/hoy') : (s.plataforma ? '/plataforma' : '/elegir');
      if (donde == '/cargando' && ir != null && !ir.startsWith('/cargando') && !ir.startsWith('/entrar') && ir != '/' && !(s.sinConexion && ir == '/hoy')) return ir;
      if (donde == '/entrar' || donde == '/cargando' || donde == '/') return inicio;
      if (donde == '/plataforma') return s.plataforma ? null : inicio;
      if (donde == '/elegir') return null;
      if (s.tienda == null) return inicio;
      if (!s.esAdmin && _soloAdmin.any((x) => donde == x || donde.startsWith('$x/'))) return '/hoy';
      return null;
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/hoy'),
      r('/cargando', (_) => _Cargando(s)),
      r('/entrar', (_) => const PantallaEntrar()),
      r('/clave', (st) => PantallaClave(st.uri.queryParameters['t'] ?? '')),
      r('/elegir', (_) => const PantallaElegir()),
      r('/plataforma', (_) => const PantallaPlataforma()),
      r('/web/diseno', (_) => const Constructor()),
      ShellRoute(pageBuilder: (_, st, hijo) => NoTransitionPage(child: Marco(ruta: st.uri.path, hijo: hijo)), routes: [
        r('/hoy', (_) => const PantallaHoy()),
        r('/mas', (_) => const PantallaMas()),
        r('/vender', (_) => const PantallaVender()),
        r('/prendas', (st) => PantallaPrendas(filtro: st.uri.queryParameters['ver'])),
        r('/prendas/nueva', (_) => const EditorPrenda()),
        r('/prendas/ingreso', (_) => const PantallaIngreso()),
        r('/prendas/traslados', (_) => const PantallaTraslados()),
        r('/prendas/promociones', (_) => const PantallaPromos()),
        r('/prendas/medidas', (_) => const PantallaMedidas()),
        r('/prendas/avisos', (_) => const PantallaAvisos()),
        r('/prendas/:id', (st) => EditorPrenda(key: ValueKey(st.pathParameters['id']), id: st.pathParameters['id'])),
        r('/ventas', (st) => PantallaVentas(filtro: st.uri.queryParameters['ver'])),
        r('/ventas/pedidos', (_) => const PantallaPedidos()),
        r('/ventas/separaciones', (_) => const PantallaSeparaciones()),
        r('/ventas/caja', (_) => const PantallaCaja()),
        r('/ventas/cobrar', (_) => const PantallaPorCobrar()),
        r('/ventas/guias', (_) => const PantallaGuias()),
        r('/ventas/pagos', (_) => const PantallaPagos()),
        r('/ventas/gastos', (_) => const PantallaGastos()),
        r('/ventas/clientes', (_) => const PantallaClientes()),
        r('/ventas/reportes', (_) => const PantallaReportes()),
        r('/web', (_) => const PantallaWeb()),
        r('/web/whatsapp', (_) => const WebWhatsapp()),
        r('/web/entregas', (_) => const WebEntregas()),
        r('/web/datos', (_) => const WebDatos()),
        r('/web/cupones', (_) => const WebCupones()),
        r('/web/visitas', (_) => const PantallaVisitas()),
        r('/web/reclamos', (_) => const WebReclamos()),
        r('/ajustes/comprobantes', (_) => const PantallaImpresos()),
        r('/ajustes', (st) => PantallaAjustes(ver: st.uri.queryParameters['ver'])),
      ]),
    ],
    errorBuilder: (c, _) => Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const Text('Esta página no existe.'), const SizedBox(height: 12), FilledButton(onPressed: () => c.go('/'), child: const Text('Ir al inicio'))]))),
  );
}
