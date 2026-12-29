/// Barra superior: las áreas cuelgan de un riel y la abierta es una etiqueta de prenda.
library;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'areas/caja.dart' show abrirCaja;
import 'areas/pendientes.dart';
import 'piezas/comunes.dart';
import 'sesion.dart';
import 'tema.dart';
import 'version.dart';

const _areas = [
  ('/hoy', 'Hoy', Icons.wb_sunny_outlined), ('/vender', 'Vender', Icons.sell_outlined), ('/prendas', 'Prendas', Icons.dry_cleaning_outlined),
  ('/ventas', 'Ventas', Icons.receipt_long_outlined), ('/web', 'Mi web', Icons.storefront_outlined),
];
const _secciones = {
  '/prendas': [('/prendas', 'Catálogo', false), ('/prendas/ingreso', 'Ingresar mercadería', true), ('/prendas/traslados', 'Traslados', true), ('/prendas/promociones', 'Promociones', true), ('/prendas/medidas', 'Medidas', true), ('/prendas/avisos', 'Esperan su talla', false)],
  '/ventas': [('/ventas', 'Comprobantes', false), ('/ventas/pedidos', 'Pedidos de la web', false), ('/ventas/separaciones', 'Separaciones', false), ('/ventas/caja', 'Caja', false), ('/ventas/cobrar', 'Por cobrar', false), ('/ventas/guias', 'Guías', false), ('/ventas/pagos', 'Yape y Plin', true), ('/ventas/gastos', 'Gastos', true), ('/ventas/clientes', 'Clientes', false), ('/ventas/reportes', 'Reportes', true)],
  '/web': [('/web', 'Publicación', true), ('/web/whatsapp', 'WhatsApp', true), ('/web/entregas', 'Entregas y pagos', true), ('/web/datos', 'Datos y redes', true), ('/web/cupones', 'Cupones', true), ('/web/visitas', 'Visitas', true), ('/web/reclamos', 'Reclamos', true)],
};

class Marco extends StatelessWidget {
  const Marco({super.key, required this.ruta, required this.hijo});
  final String ruta;
  final Widget hijo;

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    if (s.tienda == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final ancho = MediaQuery.sizeOf(context).width, angosto = ancho < 920;
    final areas = [for (final a in _areas) if (a.$1 != '/web' || s.esAdmin) a];
    final actual = areas.indexWhere((a) => ruta == a.$1 || ruta.startsWith('${a.$1}/'));
    final todas = actual < 0 ? null : _secciones[areas[actual].$1];
    final secciones = [for (final x in todas ?? const <(String, String, bool)>[]) if ((!x.$3 || s.esAdmin) && (x.$1 != '/prendas/traslados' || s.variosLocales) && (x.$1 != '/ventas/guias' || !s.personal)) x];
    final avisos = <Widget>[
      if (s.sinConexion || s.porEnviar.isNotEmpty) AvisoSinConexion(s),
      if (!s.activa) const Aviso('La tienda está suspendida: puedes consultar y descargar, pero no vender ni editar. Comunícate con quien te dio el servicio.', clase: 'mal'),
      if (s.plataforma && s.tiendas.every((t) => t['tienda_id'] != s.id)) Aviso('Estás ayudando en ${s.tienda!['nombre']} como plataforma.', clase: 'info', accion: TextButton(onPressed: () { s.cerrarTienda(); context.go('/plataforma'); }, child: const Text('Volver a las tiendas'))),
    ];
    return Scaffold(
      body: SafeArea(bottom: false, child: Column(children: [
        _Barra(areas: areas, actual: actual, angosto: angosto, apretado: ancho < 1180),
        if (secciones.length > 1) _Secciones(secciones, ruta),
        if (!s.sinConexion) const AvisoVersion(),
        for (final a in avisos) Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 0), child: a),
        Expanded(child: hijo),
      ])),
      bottomNavigationBar: !angosto ? null : NavigationBar(selectedIndex: actual < 0 ? 0 : actual, onDestinationSelected: (i) => context.go(areas[i].$1), destinations: [
        for (final a in areas) NavigationDestination(icon: Badge(isLabelVisible: a.$1 == '/ventas' && s.pedidosNuevos > 0, label: Text('${s.pedidosNuevos}'), child: Icon(a.$3)), label: a.$2),
      ]),
    );
  }
}

class _Barra extends StatelessWidget {
  const _Barra({required this.areas, required this.actual, required this.angosto, required this.apretado});
  final List<(String, String, IconData)> areas;
  final int actual;
  final bool angosto, apretado;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Container(color: Tinte.chilca, height: angosto ? 60 : 72, padding: EdgeInsets.only(left: angosto ? 16 : 28, right: angosto ? 6 : 18), child: Row(children: [
      ConstrainedBox(constraints: BoxConstraints(maxWidth: angosto ? 210 : (apretado ? 150 : 230)), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${s.tienda!['nombre']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: titular(s.variosLocales ? 19 : 22, color: Colors.white)),
        if (s.variosLocales) const _EnLocal(),
      ])),
      if (!angosto) ...[
        const SizedBox(width: 30),
        Expanded(child: Align(alignment: Alignment.bottomLeft, child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (i, a) in areas.indexed) _Etiqueta(a.$2, activa: i == actual, aviso: a.$1 == '/ventas' ? s.pedidosNuevos : 0, alTocar: () => context.go(a.$1)),
        ]))),
      ] else const Spacer(),
      if (!apretado || angosto) TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 10)),
        onPressed: () => s.caja == null ? abrirCaja(context) : context.go('/ventas/caja'),
        icon: Icon(s.caja == null ? Icons.lock_outline : Icons.point_of_sale, size: 19, color: s.caja == null ? Colors.white70 : Tinte.qolle), label: Text(angosto ? 'Caja' : (s.caja == null ? 'Abrir caja' : 'Caja abierta'))),
      const _MenuCuenta(),
    ]));
  }
}

/// El local donde se trabaja. Con la caja abierta no se cambia: lo vendido sale de ahí.
class _EnLocal extends StatelessWidget {
  const _EnLocal();
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), texto = Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.storefront_outlined, size: 15, color: Tinte.qolle), const SizedBox(width: 5),
      Flexible(child: Text('${s.local?['nombre'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white))), if (s.puedeCambiarLocal) const Icon(Icons.expand_more, size: 17, color: Colors.white70)]);
    if (!s.puedeCambiarLocal) return Tooltip(message: s.caja != null ? 'Tu caja está abierta en este local' : 'Tu local', child: texto);
    return PopupMenuButton<String>(tooltip: 'Cambiar de local', padding: EdgeInsets.zero, onSelected: (v) => intentar(context, () => s.cambiarLocal(v)),
      itemBuilder: (_) => [for (final l in s.locales) if (l['activo'] != false) CheckedPopupMenuItem(value: '${l['id']}', checked: l['id'] == s.localId, child: Text('${l['nombre']}'))], child: texto);
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.texto, {required this.activa, required this.alTocar, this.aviso = 0});
  final String texto;
  final bool activa;
  final int aviso;
  final VoidCallback alTocar;
  @override
  Widget build(BuildContext context) => Semantics(button: true, selected: activa, label: aviso > 0 ? '$texto, $aviso pedidos nuevos' : texto, excludeSemantics: true, child: CustomPaint(
    painter: activa ? _Papel() : null,
    child: InkWell(onTap: alTocar, hoverColor: activa ? Colors.transparent : Colors.white10, borderRadius: const BorderRadius.vertical(top: Radius.circular(10)), child: Padding(padding: const EdgeInsets.fromLTRB(20, 26, 20, 14), child: Row(mainAxisSize: MainAxisSize.min, children: [
      Text(texto, style: TextStyle(fontFamily: 'ArchivoVar', fontSize: 16.5, height: 1.2, color: activa ? Tinte.tinta : Colors.white, fontVariations: [FontVariation('wght', activa ? 720 : 520), FontVariation('wdth', activa ? 108 : 100)])),
      if (aviso > 0) Container(margin: const EdgeInsets.only(left: 7), padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: Tinte.qolle, borderRadius: BorderRadius.circular(10)), child: Text('$aviso', style: const TextStyle(fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w700, color: Tinte.tinta))),
    ])))));
}

/// Etiqueta de cartón: esquinas cortadas, ojal y cordón que sube hasta el borde.
class _Papel extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    const arriba = 10.0, corte = 11.0;
    final p = Path()..moveTo(0, s.height)..lineTo(0, arriba + corte)..lineTo(corte, arriba)..lineTo(s.width - corte, arriba)..lineTo(s.width, arriba + corte)..lineTo(s.width, s.height)..close();
    c.drawPath(p, Paint()..color = Colors.white);
    c.drawCircle(Offset(s.width / 2, arriba + 8), 3, Paint()..color = Tinte.chilca);
    c.drawPath(Path()..moveTo(s.width / 2, arriba + 7)..quadraticBezierTo(s.width / 2 - 5, 3, s.width / 2 - 1, -2), Paint()..color = Tinte.qolle..style = PaintingStyle.stroke..strokeWidth = 1.6);
  }
  @override
  bool shouldRepaint(_Papel o) => false;
}

class _Secciones extends StatelessWidget {
  const _Secciones(this.secciones, this.ruta);
  final List<(String, String, bool)> secciones;
  final String ruta;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), angosto = MediaQuery.sizeOf(context).width < 920;
    return Container(width: double.infinity, decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Tinte.linea))), child: SingleChildScrollView(scrollDirection: Axis.horizontal, padding: EdgeInsets.symmetric(horizontal: angosto ? 6 : 18), child: Row(children: [
      for (final (r, n, _) in secciones) () {
        final activa = r == ruta || (r == '/prendas' && ruta.startsWith('/prendas/') && !secciones.any((x) => x.$1 == ruta));
        return Semantics(selected: activa, child: InkWell(onTap: () => context.go(r), child: Container(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 11), decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 3, color: activa ? Tinte.cochinilla : Colors.transparent))),
          child: Text(r == '/ventas/pedidos' && s.pedidosNuevos > 0 ? '$n (${s.pedidosNuevos})' : n, style: TextStyle(fontWeight: activa ? FontWeight.w700 : FontWeight.w500, color: activa ? Tinte.tinta : Tinte.tenue)))));
      }(),
    ])));
  }
}

class _MenuCuenta extends StatelessWidget {
  const _MenuCuenta();
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return PopupMenuButton<String>(tooltip: 'Tu cuenta y ajustes', offset: const Offset(0, 52), icon: const Icon(Icons.account_circle_outlined, color: Colors.white, size: 27), itemBuilder: (_) => [
      PopupMenuItem(enabled: false, child: Dos(s.nombre, '${s.s.correo ?? ''}\n${s.tiendas.any((t) => t['tienda_id'] == s.id) ? nombresRol[s.rol] : 'Plataforma'}')),
      const PopupMenuDivider(),
      if (s.esAdmin) const PopupMenuItem(value: '/ajustes', child: Text('Ajustes de la tienda')),
      if (s.enLinea) const PopupMenuItem(value: 'web', child: Text('Ver mi web')),
      const PopupMenuItem(value: 'clave', child: Text('Cambiar mi contraseña')),
      if (s.plataforma) const PopupMenuItem(value: '/plataforma', child: Text('Todas las tiendas'))
      else if (s.tiendas.length > 1) const PopupMenuItem(value: '/elegir', child: Text('Cambiar de tienda')),
      const PopupMenuItem(value: 'salir', child: Text('Salir')),
    ], onSelected: (v) {
      switch (v) {
        case 'web': s.abrir(Uri.parse(s.enlaceWeb()));
        case 'clave': cambiarMiClave(context);
        case 'salir': intentar(context, s.salir);
        default: context.go(v);
      }
    });
  }
}

Future<void> cambiarMiClave(BuildContext c) {
  final a = TextEditingController(), b = TextEditingController();
  String? ea, eb;
  return abrirPanel(c, titulo: 'Cambiar mi contraseña', ancho: 420, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    CampoClave('Contraseña nueva', a, ayuda: 'Al menos 8 caracteres', error: ea, nueva: true), const SizedBox(height: 14),
    CampoClave('Escríbela otra vez', b, error: eb, nueva: true), const SizedBox(height: 18),
    BotonEspera('Guardar contraseña', alTocar: () async {
      pintar(() { ea = a.text.length < 8 ? 'Le faltan caracteres' : null; eb = a.text != b.text ? 'No es igual a la primera' : null; });
      if (ea != null || eb != null) return;
      await Alcance.leer(c).s.cambiarMiClave(a.text);
      if (c.mounted) { Navigator.pop(c); avisar(c, 'Contraseña cambiada'); }
    }),
  ])));
}
