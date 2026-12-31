/// El constructor de la web: plantilla, cuadros que se arrastran y todo personalizable.
/// Se ve exactamente lo que verá el cliente, porque usa los mismos cuadros que la web.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:comun/comun.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../obra.dart';
import '../piezas/comunes.dart';
import '../sesion.dart';
import '../tema.dart';
import 'constructor_estilo.dart';
import 'constructor_panel.dart';
import 'hoy.dart' show pasosMarcha;

/// Color de las guías del editor: no se confunde con los colores de la web.
const guia = Color(0xFF2B57C4);

class Constructor extends StatefulWidget {
  const Constructor({super.key});
  @override
  State<Constructor> createState() => _ConstructorState();
}

class _ConstructorState extends State<Constructor> {
  Obra? obra;
  double equipo = 1280;
  bool probando = false;
  String panel = 'cuadros';
  final desliza = ScrollController();
  final destino = ValueNotifier<(String, bool, bool)?>(null);
  final llaves = <String, GlobalKey>{};
  final columnasDe = <String, int>{};
  final lienzo = GlobalKey();
  double? _dedo;
  Timer? _auto;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = Alcance.leer(context);
    if (obra == null && s.tienda != null && s.web['borrador'] != null) _abrir(Diseno.de(Mapa.from(s.web['borrador'] as Map)));
  }

  void _abrir(Diseno d) {
    final s = Alcance.leer(context);
    obra = Obra(d, guardar: (b) async {
      await s.s.actualizar('tienda_web', {'borrador': b}, {'tienda_id': s.id});
      s.web = {...s.web, 'borrador': b};
    });
    cargarLetras(d.letras).then((_) { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    final o = obra;
    if (o != null && o.sinGuardar) {
      o.guardarYa().whenComplete(o.dispose).ignore();
    } else {
      o?.dispose();
    }
    _auto?.cancel();
    desliza.dispose();
    destino.dispose();
    super.dispose();
  }

  Future<void> _salir() async {
    final o = obra, s = Alcance.leer(context);
    if (o != null && !await o.guardarYa() && mounted) {
      if (!await confirmar(context, titulo: 'No se pudo guardar', texto: '${o.error} Si sales ahora perderás los últimos cambios.', si: 'Salir igual', peligro: true)) return;
    }
    s.refrescarMarcha().ignore();
    if (mounted) context.go('/web');
  }

  Future<void> _publicar() async {
    final o = obra!, s = Alcance.leer(context);
    final guardada = await o.guardarYa();
    if (!mounted) return;
    if (!guardada) return avisar(context, o.error ?? 'No se pudo guardar', mal: true);
    await s.refrescarMarcha();
    if (!mounted) return;
    await publicarWeb(context);
  }

  // ---------- Arrastre ----------
  void _empieza() {
    _auto?.cancel();
    _auto = Timer.periodic(const Duration(milliseconds: 16), (_) {
      final y = _dedo, caja = lienzo.currentContext?.findRenderObject() as RenderBox?;
      if (y == null || caja == null || !desliza.hasClients) return;
      final arriba = caja.localToGlobal(Offset.zero).dy, abajo = arriba + caja.size.height, p = desliza.position;
      final v = y < arriba + 80 ? -(arriba + 80 - y) / 6 : (y > abajo - 80 ? (y - abajo + 80) / 6 : 0.0);
      if (v != 0) desliza.jumpTo((p.pixels + v.clamp(-16, 16)).clamp(p.minScrollExtent, p.maxScrollExtent));
    });
  }

  void _termina() {
    _auto?.cancel();
    _dedo = null;
    destino.value = null;
  }

  void _soltar(String dato, String en, bool despues) {
    final (que, x) = (dato.substring(0, dato.indexOf(':')), dato.substring(dato.indexOf(':') + 1));
    que == 'nuevo' ? obra!.agregar(x, junto: en, despues: despues) : obra!.mover(x, en, despues: despues);
    _termina();
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent || obra == null) return KeyEventResult.ignored;
    final escribe = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null || FocusManager.instance.primaryFocus?.context?.widget is EditableText;
    final ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed, k = e.logicalKey;
    if (ctrl && k == LogicalKeyboardKey.keyZ) { HardwareKeyboard.instance.isShiftPressed ? obra!.rehacer() : obra!.deshacer(); return KeyEventResult.handled; }
    if (ctrl && k == LogicalKeyboardKey.keyY) { obra!.rehacer(); return KeyEventResult.handled; }
    if (escribe) return KeyEventResult.ignored;
    final id = obra!.elegido?.id;
    if (id == null) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) { obra!.quitar(id); return KeyEventResult.handled; }
    if (k == LogicalKeyboardKey.escape) { obra!.elegir(null); return KeyEventResult.handled; }
    if (HardwareKeyboard.instance.isAltPressed && (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown)) { obra!.correr(id, k == LogicalKeyboardKey.arrowUp ? -1 : 1); return KeyEventResult.handled; }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    if (s.tienda == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!s.gestionLista) return Scaffold(body: Column(children: [_barraSimple('Diseño de mi web'), const Expanded(child: SingleChildScrollView(child: FaltaGestion()))]));
    final datos = s.datosWeb(todas: s.datosWeb().prendas.isEmpty);
    if (obra == null) return Scaffold(backgroundColor: Colors.white, body: Column(children: [_barraSimple('Elige una plantilla'), Expanded(child: EscogerPlantilla(datos: datos, alElegir: (d) { setState(() => _abrir(d)); obra!.guardar(d.aMapa()).then((_) => s.refrescarMarcha()).ignore(); }))]));
    final ancho = MediaQuery.sizeOf(context).width, angosto = ancho < 940;
    return Focus(autofocus: true, onKeyEvent: _tecla, child: Scaffold(backgroundColor: const Color(0xFFDDE4DF), body: SafeArea(child: ListenableBuilder(listenable: obra!, builder: (_, _) => Column(children: [
      _barra(angosto, ancho < 420),
      if (datos.prendas.any((p) => p.webEstado != 'publicada')) Container(width: double.infinity, color: Tinte.alertaSuave, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9), child: const Text('Aquí ves tus prendas de muestra. En la web solo saldrán las que autorices.', style: TextStyle(color: Tinte.alerta, fontWeight: FontWeight.w500))),
      Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!angosto && !probando) SizedBox(width: 292, child: PanelIzquierdo(obra: obra!, datos: datos, abierto: panel, alAbrir: (p) => setState(() => panel = p), alArrastrar: (y) => _dedo = y, alEmpezar: _empieza, alTerminar: _termina, cambiarLogo: () => _logo(s))),
        Expanded(child: _lienzo(datos, angosto)),
        if (!angosto && !probando && ancho > 1180 || (!angosto && !probando && obra!.elegido != null)) SizedBox(width: 318, child: PanelDerecho(obra: obra!, datos: datos)),
      ])),
      if (angosto && !probando) _pieMovil(datos, s),
    ])))));
  }

  Future<void> _logo(Sesion s) => cambiarLogo(context, obra: obra);

  Widget _barraSimple(String t) => Material(color: Tinte.chilca, child: SafeArea(bottom: false, child: SizedBox(height: 62, child: Row(children: [const SizedBox(width: 6), IconButton(tooltip: 'Volver', onPressed: () => context.go('/web'), icon: const Icon(Icons.arrow_back, color: Colors.white)), const SizedBox(width: 6), Expanded(child: Text(t, style: titular(20, color: Colors.white)))]))));

  Widget _barra(bool angosto, bool minimo) {
    final o = obra!;
    Widget boton(IconData i, String t, VoidCallback? f, {bool activo = false}) => IconButton(tooltip: t, onPressed: f, style: IconButton.styleFrom(foregroundColor: activo ? Tinte.tinta : Colors.white, disabledForegroundColor: Colors.white30, backgroundColor: activo ? Tinte.qolle : null), icon: Icon(i, size: 22));
    return Container(color: Tinte.chilca, height: 62, padding: const EdgeInsets.symmetric(horizontal: 6), child: Row(children: [
      boton(Icons.arrow_back, 'Volver a la gestión', _salir),
      if (!angosto) ...[const SizedBox(width: 6), Text('Diseño de mi web', style: titular(19, color: Colors.white))],
      const SizedBox(width: 12),
      PopupMenuButton<String>(tooltip: 'Cambiar de página', onSelected: o.abrirPagina, itemBuilder: (_) => [for (final p in o.diseno.paginas) PopupMenuItem(value: p.id, child: Text(p.titulo))], child: Container(padding: const EdgeInsets.fromLTRB(12, 9, 6, 9), decoration: BoxDecoration(border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(8)), child: Row(mainAxisSize: MainAxisSize.min, children: [
        ConstrainedBox(constraints: BoxConstraints(maxWidth: angosto ? 76 : 180), child: Text(o.pagina.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))), const Icon(Icons.expand_more, color: Colors.white, size: 20)]))),
      const Spacer(),
      if (!angosto) ...[
        for (final (w, i, t) in const [(1280.0, Icons.desktop_windows_outlined, 'Computadora'), (820.0, Icons.tablet_outlined, 'Tableta'), (390.0, Icons.phone_iphone, 'Celular')]) boton(i, t, () => setState(() => equipo = w), activo: equipo == w),
        const SizedBox(width: 14),
      ],
      boton(Icons.undo, 'Deshacer (Ctrl+Z)', o.puedeDeshacer ? o.deshacer : null), if (!minimo) boton(Icons.redo, 'Rehacer (Ctrl+Y)', o.puedeRehacer ? o.rehacer : null),
      if (!angosto) SizedBox(width: 104, child: Text(o.error != null ? 'Sin guardar' : (o.guardando || o.sinGuardar ? 'Guardando' : 'Guardado'), textAlign: TextAlign.center, style: TextStyle(color: o.error != null ? Tinte.qolle : Colors.white70, fontSize: 14))),
      if (!angosto) TextButton.icon(style: TextButton.styleFrom(foregroundColor: Colors.white), onPressed: () { o.elegir(null); setState(() => probando = !probando); }, icon: Icon(probando ? Icons.edit_outlined : Icons.visibility_outlined, size: 20), label: Text(probando ? 'Seguir editando' : 'Ver como cliente'))
      else boton(probando ? Icons.edit_outlined : Icons.visibility_outlined, probando ? 'Seguir editando' : 'Ver como cliente', () { o.elegir(null); setState(() => probando = !probando); }),
      const SizedBox(width: 6), BotonEspera('Publicar', alTocar: _publicar), const SizedBox(width: 6),
    ]));
  }

  Widget _lienzo(DatosTienda datos, bool angosto) {
    final o = obra!, estilo = Estilo(o.diseno.tema);
    return LayoutBuilder(key: lienzo, builder: (_, m) {
      final w = angosto ? m.maxWidth : equipo, aire = angosto ? 0.0 : 22.0, escala = math.min(1.0, (m.maxWidth - aire * 2) / w), margenY = angosto ? 0.0 : 20.0;
      void ir(String a) { if (a.startsWith('pagina:') && o.diseno.pagina(a.substring(7)) != null) { o.abrirPagina(a.substring(7)); } else { avisar(context, 'En tu web, este botón abre otra página.'); } }
      final pagina = MediaQuery(data: MediaQuery.of(context).copyWith(size: Size(w, m.maxHeight / escala)), child: EntornoWeb(datos: datos, diseno: o.diseno, estilo: estilo, ir: ir, whatsapp: (t) => avisar(context, 'Abre WhatsApp con: "$t"'), editando: !probando, mapas: true,
        child: Theme(data: estilo.material, child: Material(color: estilo.fondo, child: DefaultTextStyle(style: estilo.cuerpo(), child: ArmazonWeb(suelto: true, actual: 'pagina:${o.pagina.id}', quieto: !probando, contenido: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          probando ? LienzoPagina(bloques: o.bloques) : _pagina(LienzoPagina(bloques: o.bloques, envolver: (b, c, col, hijo) => _cuadro(b, c, col, hijo, escala, w, angosto))),
          if (!probando) _final(escala),
          IgnorePointer(ignoring: !probando, child: const PieWeb()),
        ])))))));
      final hoja = GestureDetector(onTap: () => o.elegir(null), child: Scrollbar(controller: desliza, child: SingleChildScrollView(controller: desliza, padding: EdgeInsets.symmetric(vertical: margenY), child: Center(child: _Escalado(ancho: w, escala: escala, child: pagina)))));
      if (lugarMenu(o.diseno, w) != 'abajo') return hoja;
      // La barra de abajo queda fija sobre la hoja, como la verá el cliente.
      return Stack(children: [Positioned.fill(child: hoja), Positioned(left: 0, right: 0, bottom: 0, child: Center(heightFactor: 1, child: _Escalado(ancho: w, escala: escala, child: MediaQuery(data: MediaQuery.of(context).copyWith(size: Size(w, m.maxHeight / escala)), child: EntornoWeb(datos: datos, diseno: o.diseno, estilo: estilo, ir: ir, whatsapp: (_) {}, editando: !probando,
        child: Theme(data: estilo.material, child: IgnorePointer(ignoring: !probando, child: BarraAbajo(actual: 'pagina:${o.pagina.id}')))))))) ]);
    });
  }

  /// Soltar en un espacio libre (al lado de un cuadro angosto o entre filas) lo pone junto al más cercano.
  Widget _pagina(Widget hijo) => DragTarget<String>(
    onMove: (x) => destino.value = _cercano(x.offset, x.data),
    onLeave: (_) => destino.value = null,
    onAcceptWithDetails: (x) { final d = _cercano(x.offset, x.data); d == null ? _termina() : _soltar(x.data, d.$1, d.$2); },
    builder: (_, _, _) => hijo,
  );

  (String, bool, bool)? _cercano(Offset p, String dato) {
    (String, bool, bool)? r;
    var menor = double.infinity;
    for (final b in obra!.bloques) {
      final caja = llaves[b.id]?.currentContext?.findRenderObject() as RenderBox?;
      if (caja == null || !caja.hasSize) continue;
      final a = Rect.fromPoints(caja.localToGlobal(Offset.zero), caja.localToGlobal(caja.size.bottomRight(Offset.zero)));
      final dx = math.max(math.max(a.left - p.dx, p.dx - a.right), 0.0), dy = math.max(math.max(a.top - p.dy, p.dy - a.bottom), 0.0), d = dx + dy * 4;
      if (d >= menor) continue;
      menor = d;
      final entera = (columnasDe[b.id] ?? 12) >= 12;
      r = dato == 'mover:${b.id}' ? null : (b.id, entera ? p.dy > a.center.dy : p.dx > a.center.dx, entera);
    }
    return r;
  }

  /// Zona para soltar al final de la página (o en una página vacía).
  Widget _final(double escala) => DragTarget<String>(onAcceptWithDetails: (x) {
    final l = obra!.bloques;
    if (x.data.startsWith('nuevo:')) { obra!.agregar(x.data.substring(6), junto: l.lastOrNull?.id); } else { obra!.alFinal(x.data.substring(6)); }
    _termina();
  }, builder: (_, c, _) => Padding(padding: const EdgeInsets.all(24), child: Container(height: obra!.bloques.isEmpty ? 260 : 92, alignment: Alignment.center, decoration: BoxDecoration(color: c.isEmpty ? guia.withValues(alpha: .04) : guia.withValues(alpha: .16), borderRadius: BorderRadius.circular(8), border: Border.all(color: guia.withValues(alpha: .5), width: 1.4)),
    child: Text(obra!.bloques.isEmpty ? 'Página vacía. Arrastra aquí tu primer cuadro.' : 'Suelta aquí para ponerlo al final', style: TextStyle(fontFamily: 'Archivo', color: guia, fontSize: 15 / escala.clamp(.5, 1), fontWeight: FontWeight.w600)))));

  Widget _cuadro(Bloque b, int columnas, double col, Widget hijo, double escala, double anchoPagina, bool tactil) {
    final o = obra!, elegido = o.elegido?.id == b.id, k = 1 / escala, llave = llaves.putIfAbsent(b.id, GlobalKey.new);
    columnasDe[b.id] = columnas;
    final contenido = ConstrainedBox(constraints: const BoxConstraints(minHeight: 34), child: IgnorePointer(child: hijo));
    final tocable = MouseRegion(cursor: SystemMouseCursors.grab, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () { o.elegir(b.id); if (tactil) _hojaPropiedades(); }, child: contenido));
    final feedback = _Fantasma(tipoBloque(b.tipo));
    final fuera = Opacity(opacity: .3, child: contenido);
    final arrastrable = tactil || defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS
        ? LongPressDraggable<String>(data: 'mover:${b.id}', dragAnchorStrategy: pointerDragAnchorStrategy, feedback: feedback, childWhenDragging: fuera, onDragStarted: _empieza, onDragUpdate: (d) => _dedo = d.globalPosition.dy, onDragEnd: (_) => _termina(), child: tocable)
        : Draggable<String>(data: 'mover:${b.id}', dragAnchorStrategy: pointerDragAnchorStrategy, feedback: feedback, childWhenDragging: fuera, onDragStarted: _empieza, onDragUpdate: (d) => _dedo = d.globalPosition.dy, onDragEnd: (_) => _termina(), child: tocable);
    final oculto = anchoPagina < 640 && b.t('movil') == 'oculto';
    return DragTarget<String>(
      key: llave,
      onWillAcceptWithDetails: (x) => x.data != 'mover:${b.id}',
      onMove: (x) {
        if (x.data == 'mover:${b.id}') return;
        final r = llave.currentContext?.findRenderObject() as RenderBox?;
        if (r == null) return;
        final p = r.globalToLocal(x.offset), vertical = columnas >= 12;
        destino.value = (b.id, vertical ? p.dy > r.size.height / 2 : p.dx > r.size.width / 2, vertical);
      },
      onLeave: (_) { if (destino.value?.$1 == b.id) destino.value = null; },
      onAcceptWithDetails: (x) { final d = destino.value; _soltar(x.data, b.id, d?.$1 == b.id ? d!.$2 : true); },
      builder: (_, _, _) => Stack(clipBehavior: Clip.none, fit: StackFit.passthrough, children: [
        Opacity(opacity: oculto ? .35 : 1, child: arrastrable),
        if (oculto) Positioned(left: 10, bottom: 10, child: Estado('No sale en el celular', 'info')),
        if (elegido) Positioned.fill(child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: guia, width: 2.4 * k))))),
        ValueListenableBuilder(valueListenable: destino, builder: (_, d, _) {
          if (d?.$1 != b.id) return const SizedBox.shrink();
          final (_, despues, vertical) = d!;
          final g = 6 * k;
          return Positioned(left: vertical || !despues ? (vertical ? 0 : -g) : null, right: vertical || despues ? (vertical ? 0 : -g) : null, top: vertical && despues ? null : (vertical ? -g / 2 : 0), bottom: vertical && !despues ? null : (vertical ? -g / 2 : 0), width: vertical ? null : g, height: vertical ? g : null, child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(color: guia, borderRadius: BorderRadius.circular(g)))));
        }),
        if (elegido && !tactil) Positioned(left: 0, top: 0, child: Transform.scale(scale: k, alignment: Alignment.topLeft, child: _Herramientas(o, b))),
        if (elegido && !tactil && anchoPagina >= 980) Positioned(right: -9 * k, top: 0, bottom: 0, width: 20 * k, child: _Tirador(k: k, columnas: b.ancho, col: col, alCambiar: (n) => o.ancho(b.id, n))),
      ]),
    );
  }

  // ---------- Celular ----------
  Widget _pieMovil(DatosTienda datos, Sesion s) => Material(color: Colors.white, elevation: 8, child: SafeArea(top: false, child: SizedBox(height: 62, child: Row(children: [
    for (final (k, t, i) in const [('cuadros', 'Agregar', Icons.add_box_outlined), ('paginas', 'Páginas', Icons.article_outlined), ('menu', 'Menú', Icons.menu_open), ('estilo', 'Estilo', Icons.palette_outlined)]) Expanded(child: InkWell(onTap: () => _hoja((c) => PanelIzquierdo(obra: obra!, datos: datos, abierto: k, soloEste: true, alAbrir: (_) {}, alArrastrar: (_) {}, alEmpezar: () {}, alTerminar: () {}, cambiarLogo: () => _logo(s), alAgregar: () => Navigator.pop(c))), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(i, color: Tinte.chilca), Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))]))),
  ]))));

  Future<void> _hoja(Widget Function(BuildContext) f) => showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true, barrierColor: Colors.black26, builder: (c) => SizedBox(height: MediaQuery.sizeOf(c).height * .62, child: Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom), child: f(c))));
  void _hojaPropiedades() { final s = Alcance.leer(context), d = s.datosWeb(todas: s.datosWeb().prendas.isEmpty); _hoja((c) => PanelDerecho(obra: obra!, datos: d, movil: true)).then((_) { if (mounted) obra?.elegir(null); }); }
}

/// Dibuja a tamaño real y lo achica para que entre, conservando los toques en su sitio.
class _Escalado extends StatelessWidget {
  const _Escalado({required this.ancho, required this.escala, required this.child});
  final double ancho, escala;
  final Widget child;
  @override
  Widget build(BuildContext context) => SizedBox(width: ancho * escala, child: FittedBox(fit: BoxFit.fitWidth, alignment: Alignment.topCenter, child: SizedBox(width: ancho, child: child)));
}

class _Fantasma extends StatelessWidget {
  const _Fantasma(this.t);
  final TipoBloque t;
  @override
  Widget build(BuildContext context) => Transform.translate(offset: const Offset(12, 10), child: Material(elevation: 8, borderRadius: BorderRadius.circular(8), color: guia, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(t.icono, color: Colors.white, size: 20), const SizedBox(width: 9), Text(t.nombre, style: const TextStyle(fontFamily: 'Archivo', fontSize: 15, color: Colors.white, fontWeight: FontWeight.w600))]))));
}

class _Herramientas extends StatelessWidget {
  const _Herramientas(this.o, this.b);
  final Obra o;
  final Bloque b;
  @override
  Widget build(BuildContext context) {
    final i = o.bloques.indexWhere((x) => x.id == b.id);
    Widget boton(IconData ic, String t, VoidCallback? f) => Tooltip(message: t, child: InkWell(onTap: f, child: Padding(padding: const EdgeInsets.all(8), child: Icon(ic, size: 18, color: f == null ? Colors.white38 : Colors.white, semanticLabel: t))));
    return Material(color: guia, borderRadius: const BorderRadius.only(bottomRight: Radius.circular(8)), child: Row(mainAxisSize: MainAxisSize.min, children: [
      Padding(padding: const EdgeInsets.fromLTRB(9, 0, 4, 0), child: Row(children: [const Icon(Icons.drag_indicator, size: 17, color: Colors.white70), const SizedBox(width: 4), Text(tipoBloque(b.tipo).nombre, style: const TextStyle(fontFamily: 'Archivo', fontSize: 13.5, height: 1.2, color: Colors.white, fontWeight: FontWeight.w600))])),
      boton(Icons.arrow_upward, 'Mover antes', i > 0 ? () => o.correr(b.id, -1) : null), boton(Icons.arrow_downward, 'Mover después', i < o.bloques.length - 1 ? () => o.correr(b.id, 1) : null),
      boton(Icons.copy_all_outlined, 'Duplicar', () => o.duplicar(b.id)), boton(Icons.delete_outline, 'Quitar', () => o.quitar(b.id)),
    ]));
  }
}

/// Se jala del borde derecho para cambiar el ancho del cuadro, de 2 a 12 columnas.
class _Tirador extends StatefulWidget {
  const _Tirador({required this.k, required this.columnas, required this.col, required this.alCambiar});
  final double k, col;
  final int columnas;
  final ValueChanged<int> alCambiar;
  @override
  State<_Tirador> createState() => _TiradorState();
}

class _TiradorState extends State<_Tirador> {
  double x = 0;
  int inicio = 0;
  bool jalando = false;
  @override
  Widget build(BuildContext context) => MouseRegion(cursor: SystemMouseCursors.resizeLeftRight, child: GestureDetector(
    behavior: HitTestBehavior.opaque,
    onHorizontalDragStart: (_) => setState(() { x = 0; inicio = widget.columnas; jalando = true; }),
    onHorizontalDragUpdate: (d) { x += d.delta.dx; final n = (inicio + (x / widget.col).round()).clamp(2, 12); if (n != widget.columnas) widget.alCambiar(n); },
    onHorizontalDragEnd: (_) => setState(() => jalando = false), onHorizontalDragCancel: () => setState(() => jalando = false),
    child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
      Container(width: 9 * widget.k, height: 46 * widget.k, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5 * widget.k), border: Border.all(color: guia, width: 2.4 * widget.k))),
      if (jalando) Positioned(right: 24 * widget.k, child: Container(padding: EdgeInsets.symmetric(horizontal: 9 * widget.k, vertical: 5 * widget.k), decoration: BoxDecoration(color: guia, borderRadius: BorderRadius.circular(6 * widget.k)), child: Text('${widget.columnas} de 12', maxLines: 1, softWrap: false, style: TextStyle(fontFamily: 'Archivo', fontSize: 13.5 * widget.k, height: 1.2, color: Colors.white, fontWeight: FontWeight.w600)))),
    ])));
}

/// Publica o explica qué falta.
Future<void> publicarWeb(BuildContext c) async {
  final s = Alcance.leer(c);
  if (!s.webLista) {
    final faltan = [for (final x in [...listaDe(s.marcha['gestion']), ...listaDe(s.marcha['web'])]) if (x['hecho'] != true) pasosMarcha[x['clave']]!];
    await abrirPanel<void>(c, titulo: 'Antes de publicar falta', ancho: 480, cuerpo: (p) => Column(children: [for (final (t, n, r) in faltan) ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.radio_button_unchecked, color: Tinte.cochinilla), title: Text(t, style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text(n), trailing: const Icon(Icons.chevron_right), onTap: () { Navigator.pop(p); c.go(r); })]));
    return;
  }
  final primera = !s.enLinea;
  if (primera && !await confirmar(c, titulo: '¿Publicar tu web?', texto: 'Cualquiera con el enlace podrá verla y hacer pedidos.', si: 'Publicar')) return;
  if (!c.mounted || !await intentar(c, s.publicar) || !c.mounted) return;
  if (!primera) return avisar(c, 'Cambios publicados', accion: SnackBarAction(label: 'Ver', textColor: Tinte.qolle, onPressed: () => s.abrir(Uri.parse(s.enlaceWeb()))));
  final e = s.enlaceWeb();
  await abrirPanel<void>(c, titulo: 'Tu web está en línea', ancho: 480, cuerpo: (p) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const Text('Compártela en tus redes y pega el enlace en tu perfil de WhatsApp.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 14), Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Tinte.fondo, borderRadius: BorderRadius.circular(8)), child: SelectableText(e, style: const TextStyle(fontWeight: FontWeight.w600))), const SizedBox(height: 16),
    FilledButton.icon(onPressed: () => s.abrir(Uri.parse(e)), icon: const Icon(Icons.open_in_new, size: 19), label: const Text('Ver mi web')), const SizedBox(height: 10), OutlinedButton.icon(onPressed: () => copiar(p, e, 'Enlace copiado'), icon: const Icon(Icons.copy, size: 19), label: const Text('Copiar el enlace')),
  ]));
}

/// Aviso cuando todavía no toca la web.
class FaltaGestion extends StatelessWidget {
  const FaltaGestion({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Padding(padding: const EdgeInsets.all(20), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Vacio(silueta: 'casaca', texto: 'Tu web se arma con lo que hay en la gestión. Complétala primero y esta parte se abre sola.'),
      for (final p in listaDe(s.marcha['gestion'])) () { final (t, n, r) = pasosMarcha[p['clave']]!; final h = p['hecho'] == true; return ListTile(leading: Icon(h ? Icons.check_circle : Icons.radio_button_unchecked, color: h ? Tinte.bien : Tinte.cochinilla), title: Text(t, style: TextStyle(fontWeight: FontWeight.w600, color: h ? Tinte.tenue : Tinte.tinta)), subtitle: h ? null : Text(n), trailing: h ? null : const Icon(Icons.chevron_right), onTap: h ? null : () => context.go(r)); }(),
    ])))));
  }
}
