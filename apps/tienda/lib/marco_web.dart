/// Lo que rodea a cada página: encabezado, menú, pie y el botón de WhatsApp.
library;

import 'package:comun/comun.dart';
import 'package:comun/descarga.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'control.dart';

void irA(BuildContext context, Control c, String accion) {
  ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
  if (accion == 'whatsapp') return c.escribir(redactar('general', {'tienda': c.datos!.nombre}, propios: c.datos!.mensajes));
  if (accion.startsWith('url:')) {
    final u = Uri.tryParse(accion.substring(4));
    if (u != null && const {'https', 'http', 'mailto', 'tel'}.contains(u.scheme)) c.abrir(u);
    return;
  }
  context.go(c.ruta(accion));
}

class MarcoWeb extends StatefulWidget {
  const MarcoWeb({super.key, required this.titulo, required this.hijo, this.mensaje, this.ancho = true});
  final String titulo;
  final Widget hijo;

  /// Mensaje del botón flotante según lo que se está mirando.
  final String Function()? mensaje;

  /// true: el contenido va centrado con márgenes. false: maneja sus propios bordes.
  final bool ancho;
  @override
  State<MarcoWeb> createState() => _MarcoWebState();
}

class _MarcoWebState extends State<MarcoWeb> {
  final llave = GlobalKey<ScaffoldState>();
  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context);
    if (c.datos == null) return EstadoTienda(c);
    final d = c.datos!, dis = c.diseno!, s = c.estilo;
    tituloPagina(widget.titulo.isEmpty ? d.nombre : '${widget.titulo}, ${d.nombre}');
    void ir(String a) => irA(context, c, a);
    final menu = dis.menu, actual = c.accionDe(GoRouterState.of(context).uri), derecha = menu.lugar == 'derecha', izquierda = menu.whatsapp == 'izquierda';
    void abrir() => derecha ? llave.currentState?.openEndDrawer() : llave.currentState?.openDrawer();
    final cajon = _Menu(actual: actual, ir: (a) { derecha ? llave.currentState?.closeEndDrawer() : llave.currentState?.closeDrawer(); ir(a); });
    return Theme(data: s.material, child: EntornoWeb(datos: d, diseno: dis, estilo: s, ir: ir, whatsapp: c.escribir, mapas: true, toca: c.tocaVentana, child: LayoutBuilder(builder: (context, k) {
      final abajo = lugarMenu(dis, k.maxWidth) == 'abajo';
      final boton = d.whatsapp == null || menu.whatsapp == 'no' ? null : _BotonWhatsapp(alTocar: () => c.escribir(widget.mensaje?.call() ?? redactar('general', {'tienda': d.nombre}, propios: d.mensajes)));
      return Scaffold(
        key: llave, drawer: derecha ? null : cajon, endDrawer: derecha ? cajon : null,
        // La barra de abajo no debe quedar tapada por el botón.
        floatingActionButton: boton == null ? null : Padding(padding: EdgeInsets.only(bottom: abajo ? 66 : 0), child: boton),
        floatingActionButtonLocation: izquierda ? FloatingActionButtonLocation.startFloat : FloatingActionButtonLocation.endFloat,
        body: Column(children: [
          if (Config.demo) const AvisoDemo(),
          // Solo el contenido se puede seleccionar: si abarca los avisos, falla al aparecer uno.
          Expanded(child: ArmazonWeb(enBolsa: c.enBolsa, actual: actual, abrirMenu: abrir, buscar: () => _buscar(context, c), contenido: (arriba) => SelectionArea(child: SingleChildScrollView(child: LayoutBuilder(builder: (context, m) {
            final margen = LienzoPagina.margen(m.maxWidth);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ?arriba,
              ConstrainedBox(constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height * .55), child: widget.ancho
                  ? Center(heightFactor: 1, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: s.tema.ancho + margen * 2), child: Padding(padding: EdgeInsets.fromLTRB(margen, 28, margen, 64), child: widget.hijo)))
                  : Padding(padding: const EdgeInsets.only(bottom: 56), child: widget.hijo)),
              const PieWeb(),
            ]);
          }))))),
        ]),
      );
    })));
  }

  /// La lupa: escribe y va directo a los resultados.
  Future<void> _buscar(BuildContext context, Control c) async {
    final s = c.estilo, t = TextEditingController();
    final q = await showDialog<String>(context: context, builder: (x) => Theme(data: s.material, child: Dialog(alignment: Alignment.topCenter, insetPadding: const EdgeInsets.fromLTRB(16, 24, 16, 24), backgroundColor: s.fondo, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: Padding(padding: const EdgeInsets.all(14), child: TextField(
      controller: t, autofocus: true, textInputAction: TextInputAction.search, onSubmitted: (v) => Navigator.pop(x, v.trim()),
      decoration: InputDecoration(hintText: 'Busca por prenda, color o marca', prefixIcon: const Icon(Icons.search), suffixIcon: IconButton(tooltip: 'Buscar ahora', icon: const Icon(Icons.arrow_forward), onPressed: () => Navigator.pop(x, t.text.trim())))))))));
    if (q != null && q.isNotEmpty && context.mounted) context.go(Uri(path: '${c.base}/catalogo', queryParameters: {'q': q}).toString());
  }
}

/// Para que nadie confunda la tienda de muestra con una de verdad.
class AvisoDemo extends StatelessWidget {
  const AvisoDemo({super.key});
  @override
  Widget build(BuildContext context) => Container(width: double.infinity, color: const Color(0xFF13211D), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: const Text(
    'Tienda de demostración: los pedidos no son reales. No pagues nada.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 14, height: 1.35, fontWeight: FontWeight.w600)));
}

class _Menu extends StatelessWidget {
  const _Menu({required this.ir, required this.actual});
  final void Function(String) ir;
  final String actual;
  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, d = e.datos, l = enlacesMenu(e.diseno, d), puestos = {for (final x in l) x.accion};
    Widget op(String n, String a, {bool chico = false, String icono = ''}) => ListTile(selected: a == actual, selectedColor: s.primario, leading: icono.isEmpty ? null : Icon(iconoWeb(icono), color: a == actual ? s.primario : s.texto),
      title: Text(n, style: (chico ? s.cuerpo(t: 16) : s.titulo('S')).copyWith(color: a == actual ? s.primario : null)), onTap: () => ir(a), minTileHeight: 48);
    bool falta(String a) => !puestos.contains(a);
    return Drawer(backgroundColor: s.fondo, child: SafeArea(child: ListView(padding: const EdgeInsets.symmetric(vertical: 16), children: [
      if (falta('pagina:inicio')) op('Inicio', 'pagina:inicio'),
      for (final x in l) op(x.texto, x.accion, icono: e.diseno.menu.items.isEmpty ? '' : x.icono),
      if (falta('ofertas') && d.prendas.any((p) => p.enOferta)) op('Ofertas', 'ofertas'),
      if (e.diseno.menu.boton.trim().isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 4), child: FilledButton(onPressed: () => ir(e.diseno.menu.accion.isEmpty ? 'catalogo' : e.diseno.menu.accion), child: Text(e.diseno.menu.boton))),
      if (d.categorias.any((c) => falta('categoria:${c.id}'))) const Divider(height: 24),
      for (final c in d.categorias) if (falta('categoria:${c.id}')) op(c.nombre, 'categoria:${c.id}', chico: true),
      const Divider(height: 24),
      for (final p in e.diseno.paginas) if (!p.esInicio && p.enMenu && falta('pagina:${p.id}')) op(p.titulo, 'pagina:${p.id}', chico: true),
      if (d.permiteMapa) op('Dónde estamos', 'ubicacion', chico: true), op('Cambios y devoluciones', 'cambios', chico: true), if (!d.personal) op('Busca tu comprobante', 'comprobante', chico: true), op('Libro de reclamaciones', 'reclamos', chico: true),
    ])));
  }
}

class EstadoTienda extends StatelessWidget {
  const EstadoTienda(this.c, {super.key});
  final Control c;
  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(28), child: c.cargando
      ? const SizedBox(width: 90, height: 110, child: _PerchaCargando())
      : ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.error == null ? 'Esta tienda no está disponible' : 'No pudimos cargar la tienda', style: Estilo(const Tema()).titulo('M')), const SizedBox(height: 12),
          Text(c.error ?? 'Puede que la dirección esté mal escrita o que la tienda todavía no publique su web.', style: Estilo(const Tema()).cuerpo()),
          if (c.error != null) Padding(padding: const EdgeInsets.only(top: 20), child: FilledButton(onPressed: () { final k = c.clave; c.clave = ''; c.cargar(k); }, child: const Text('Intentar de nuevo'))),
        ])))));
}

class _PerchaCargando extends StatefulWidget {
  const _PerchaCargando();
  @override
  State<_PerchaCargando> createState() => _PerchaCargandoState();
}

class _PerchaCargandoState extends State<_PerchaCargando> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() { a.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Semantics(label: 'Cargando', child: AnimatedBuilder(animation: a, builder: (_, h) => Transform.rotate(alignment: Alignment.topCenter, angle: (Curves.easeInOut.transform(a.value) - .5) * .16, child: h),
    child: CustomPaint(painter: PintorPrenda('polo', const Color(0xFFD5DCD8), percha: const Color(0xFF6B7772)), size: Size.infinite)));
}

/// Aviso breve al pie de la pantalla.
void avisar(BuildContext context, String t, {String? boton, VoidCallback? accion}) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating, width: MediaQuery.sizeOf(context).width > 560 ? 460 : null, persist: false, action: boton == null ? null : SnackBarAction(label: boton, onPressed: accion ?? () {})));

/// Fijo en la esquina. En el celular va solo el ícono, para no tapar las prendas.
class _BotonWhatsapp extends StatelessWidget {
  const _BotonWhatsapp({required this.alTocar});
  final VoidCallback alTocar;
  @override
  Widget build(BuildContext context) {
    const fondo = Color(0xFF0B7A5B), icono = IconoWhatsapp(t: 26);
    return MediaQuery.sizeOf(context).width < 720
        ? FloatingActionButton(tooltip: 'Escribir por WhatsApp', backgroundColor: fondo, foregroundColor: Colors.white, elevation: 3, onPressed: alTocar, child: icono)
        : FloatingActionButton.extended(tooltip: 'Escribir por WhatsApp', backgroundColor: fondo, foregroundColor: Colors.white, elevation: 3, onPressed: alTocar, icon: icono, label: Text('Escríbenos', style: Alcance.de(context).estilo.cuerpo(t: 15, peso: 600, color: Colors.white, altura: 1.2)));
  }
}
