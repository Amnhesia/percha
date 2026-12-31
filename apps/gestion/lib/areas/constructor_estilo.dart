/// Lo que se cambia una vez para toda la web: el menú, los colores del logo, las plantillas y sus vistas.
library;

import 'dart:ui' as ui;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../obra.dart';
import '../piezas/comunes.dart';
import '../piezas/imagenes.dart';
import '../sesion.dart';
import '../tema.dart';
import 'constructor_panel.dart';

// ---------- Logo ----------
/// Lee los colores de un logo ya subido. null si no se pudo abrir.
Future<ColoresLogo?> leerLogo(String ruta) async {
  final flujo = ResizeImage(NetworkImage(Archivos.url(ruta)), width: 200).resolve(ImageConfiguration.empty), listo = ValueNotifier<(ui.Image?, bool)>((null, false));
  final oyente = ImageStreamListener((i, _) => listo.value = (i.image, true), onError: (_, _) => listo.value = (null, true));
  flujo.addListener(oyente);
  try {
    for (var i = 0; i < 100 && !listo.value.$2; i++) { await Future<void>.delayed(const Duration(milliseconds: 80)); }
    final i = listo.value.$1;
    if (i == null) return null;
    final b = await i.toByteData(format: ui.ImageByteFormat.rawRgba);
    return b == null ? null : ColoresLogo.de(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes), i.width, i.height);
  } catch (_) {
    return null;
  } finally {
    flujo.removeListener(oyente);
    listo.dispose();
  }
}

/// Sube o cambia el logo y propone colores a partir de él.
Future<void> cambiarLogo(BuildContext c, {Obra? obra}) async {
  final s = Alcance.leer(c), r = await elegirImagenes(c);
  if (r == null || !c.mounted) return;
  if (await intentar(c, () => s.guardarWeb({'logo_path': r.first}), listo: 'Logo guardado') && c.mounted) await proponerColores(c, r.first, obra: obra, reciente: true);
}

/// Muestra los colores encontrados en el logo y cómo quedaría la web con ellos.
Future<void> proponerColores(BuildContext c, String logo, {Obra? obra, bool reciente = false}) async {
  final s = Alcance.leer(c), borrador = s.web['borrador'];
  if (obra == null && borrador == null) return;           // todavía no eligió plantilla: ahí se le ofrecerán
  final colores = await leerLogo(logo);
  if (!c.mounted) return;
  if (colores == null || !colores.hay) {
    if (!reciente) avisar(c, colores == null ? 'No pudimos leer el logo. Inténtalo otra vez.' : 'El logo es blanco o transparente: no tiene colores que tomar.', mal: colores == null);
    return;
  }
  final d = obra?.diseno ?? Diseno.de(Mapa.from(borrador as Map)), datos = s.datosWeb(todas: s.datosWeb().prendas.isEmpty);
  final p = await abrirPanel<PropuestaColor>(c, titulo: 'Los colores de tu logo', ancho: 900, cuerpo: (c) => _Propuestas(colores, d, datos));
  if (p == null || !c.mounted) return;
  final n = conPropuesta(d, p);
  if (obra != null) {
    obra.cambiar(n);
    avisar(c, 'Colores aplicados. Si no te convencen, deshazlo o cámbialos uno por uno.');
  } else {
    await intentar(c, () => s.guardarWeb({'borrador': n.aMapa()}), listo: 'Colores guardados en tu diseño. Publica para que se vean en tu web.');
  }
}

class _Propuestas extends StatelessWidget {
  const _Propuestas(this.colores, this.diseno, this.datos);
  final ColoresLogo colores;
  final Diseno diseno;
  final DatosTienda datos;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Wrap(spacing: 14, runSpacing: 10, children: [for (final h in colores.colores) Row(mainAxisSize: MainAxisSize.min, children: [Muestra(h, t: 30), const SizedBox(width: 8), Text(h, style: const TextStyle(color: Tinte.tenue, fontSize: 14))])]),
    const SizedBox(height: 14), const Text('Elige cómo usarlos. Después puedes cambiar cada color en Estilo.', style: TextStyle(fontSize: 16)), const SizedBox(height: 18),
    Campos([for (final p in colores.propuestas) () {
      final d = conPropuesta(diseno, p);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(button: true, label: 'Usar ${p.nombre}', child: Material(clipBehavior: Clip.antiAlias, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Tinte.linea)), child: InkWell(onTap: () => Navigator.pop(context, p), child: AspectRatio(aspectRatio: 1.4, child: MiniaturaWeb(d, datos))))),
        const SizedBox(height: 8), Text(p.nombre, style: titular(16)),
        Wrap(spacing: 5, children: [for (final k in const ['fondo', 'suave', 'primario', 'acento', 'texto']) Padding(padding: const EdgeInsets.only(top: 6), child: Muestra(p.tema[k] as String, t: 20))]),
      ]);
    }()], minimo: 250, separa: 20),
    const SizedBox(height: 20), TextButton(onPressed: () => Navigator.pop(context), child: const Text('Dejar mis colores como están')),
  ]);
}

// ---------- Plantillas ----------
/// La página de inicio en pequeño, tal como la verá el cliente.
class MiniaturaWeb extends StatelessWidget {
  const MiniaturaWeb(this.diseno, this.datos, {super.key, this.ancho = 1240, this.cuadros = 4});
  final Diseno diseno;
  final DatosTienda datos;
  final double ancho;
  final int cuadros;
  @override
  Widget build(BuildContext context) => ExcludeFocus(child: IgnorePointer(child: ExcludeSemantics(child: ClipRect(child: OverflowBox(alignment: Alignment.topLeft, maxHeight: double.infinity, child: FittedBox(fit: BoxFit.fitWidth, alignment: Alignment.topLeft, child: SizedBox(width: ancho, child: RepaintBoundary(child: PaginaVista(diseno, datos, ancho: ancho, cuadros: cuadros)))))))));
}

/// Una página completa, sin deslizar.
class PaginaVista extends StatelessWidget {
  const PaginaVista(this.diseno, this.datos, {super.key, required this.ancho, this.cuadros, this.pie = false});
  final Diseno diseno;
  final DatosTienda datos;
  final double ancho;
  final int? cuadros;
  final bool pie;
  @override
  Widget build(BuildContext context) {
    final e = Estilo(diseno.tema), l = diseno.inicio.bloques.where((b) => !sinNada(b, datos)).toList();
    return MediaQuery(data: MediaQuery.of(context).copyWith(size: Size(ancho, 900), disableAnimations: true), child: EntornoWeb(datos: datos, diseno: diseno, estilo: e, ir: (_) {}, whatsapp: (_) {}, editando: true,
      child: Theme(data: e.material, child: Material(color: e.fondo, child: DefaultTextStyle(style: e.cuerpo(), child: ArmazonWeb(suelto: true, actual: 'pagina:inicio', contenido: (_) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LienzoPagina(bloques: cuadros == null ? [for (final b in l) if (b.tipo != 'ventana') b] : l.take(cuadros!).toList()), if (pie) const PieWeb(),
      ])))))));
  }
}

class EscogerPlantilla extends StatefulWidget {
  const EscogerPlantilla({super.key, required this.datos, required this.alElegir, this.enPanel = false});
  final DatosTienda datos;
  final ValueChanged<Diseno> alElegir;
  final bool enPanel;
  @override
  State<EscogerPlantilla> createState() => _EscogerPlantillaState();
}

class _EscogerPlantillaState extends State<EscogerPlantilla> {
  String grupo = '';
  bool conLogo = false;
  ColoresLogo? logo;
  final hechos = <String, Diseno>{};

  @override
  void initState() {
    super.initState();
    final ruta = widget.datos.logo;
    if (ruta != null) leerLogo(ruta).then((c) { if (mounted && c != null && c.hay) setState(() => logo = c); });
  }

  Diseno _diseno(Plantilla p) { final d = hechos.putIfAbsent(p.clave, () => p.crear(widget.datos)); return conLogo && logo != null ? logo!.aplicar(d) : d; }

  Future<void> _ver(Plantilla p) async {
    final d = _diseno(p);
    await cargarLetras(d.letras);
    if (!mounted) return;
    final usar = await showDialog<bool>(context: context, builder: (_) => _VistaPrevia(p, d, widget.datos));
    if (usar == true && mounted) widget.alElegir(d);
  }

  @override
  Widget build(BuildContext context) {
    final l = [for (final p in [...plantillas.skip(6), ...plantillas.take(6)]) if (grupo.isEmpty || p.grupos.contains(grupo)) p];
    return SingleChildScrollView(padding: EdgeInsets.all(widget.enPanel ? 0 : 28), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1180), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Ya están armadas con tus prendas. Los textos son de ejemplo: cámbialos por lo que tu tienda sí ofrece.', style: TextStyle(fontSize: 16, color: Tinte.tenue)), const SizedBox(height: 16),
      Opciones(grupo, {'': 'Todas (${plantillas.length})', ...gruposPlantilla}, (v) => setState(() => grupo = v)),
      if (logo != null) Padding(padding: const EdgeInsets.only(top: 8), child: Interruptor('Verlas con los colores de mi logo', conLogo, (v) => setState(() => conLogo = v))),
      const SizedBox(height: 20),
      Campos([for (final p in l) _Plantilla(key: ValueKey('${p.clave}$conLogo'), p, _diseno(p), widget.datos, usar: () async { final d = _diseno(p); await cargarLetras(d.letras); widget.alElegir(d); }, ver: () => _ver(p))], minimo: 300, separa: 26),
    ]))));
  }
}

class _Plantilla extends StatefulWidget {
  const _Plantilla(this.p, this.diseno, this.datos, {super.key, required this.usar, required this.ver});
  final Plantilla p;
  final Diseno diseno;
  final DatosTienda datos;
  final VoidCallback usar, ver;
  @override
  State<_Plantilla> createState() => _PlantillaState();
}

class _PlantillaState extends State<_Plantilla> {
  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(button: true, label: 'Ver la plantilla ${w.p.nombre}', child: Material(clipBehavior: Clip.antiAlias, color: colorHex(w.diseno.tema.fondo), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Tinte.linea)), child: InkWell(onTap: w.ver, child: AspectRatio(aspectRatio: 1.18, child: AlVerse(
        espera: const SizedBox.expand(), construir: (_) => _ConLetras(w.diseno, child: MiniaturaWeb(w.diseno, w.datos))))))),
      const SizedBox(height: 10), Text(w.p.nombre, style: titular(18)), Text(w.p.para, style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [FilledButton(onPressed: w.usar, child: Text('Usar', semanticsLabel: 'Usar la plantilla ${w.p.nombre}')), OutlinedButton(onPressed: w.ver, child: const Text('Ver completa'))]),
    ]);
  }
}

/// Carga las letras de un diseño y lo vuelve a dibujar cuando llegan.
class _ConLetras extends StatefulWidget {
  const _ConLetras(this.d, {required this.child});
  final Diseno d;
  final Widget child;
  @override
  State<_ConLetras> createState() => _ConLetrasState();
}

class _ConLetrasState extends State<_ConLetras> {
  int vez = 0;
  @override
  void initState() { super.initState(); cargarLetras(widget.d.letras).then((_) { if (mounted) setState(() => vez++); }); }
  @override
  Widget build(BuildContext context) => KeyedSubtree(key: ValueKey(vez), child: widget.child);
}

class _VistaPrevia extends StatefulWidget {
  const _VistaPrevia(this.p, this.d, this.datos);
  final Plantilla p;
  final Diseno d;
  final DatosTienda datos;
  @override
  State<_VistaPrevia> createState() => _VistaPreviaState();
}

class _VistaPreviaState extends State<_VistaPrevia> {
  late double ancho = MediaQuery.sizeOf(context).width < 760 ? 390 : 1280;
  @override
  Widget build(BuildContext context) => Dialog(insetPadding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 760 ? 0 : 24), clipBehavior: Clip.antiAlias, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240), child: Column(children: [
    Padding(padding: const EdgeInsets.fromLTRB(18, 10, 8, 10), child: Row(children: [
      Expanded(child: Text(widget.p.nombre, style: titular(20), maxLines: 1, overflow: TextOverflow.ellipsis)),
      for (final (w, i, t) in const [(1280.0, Icons.desktop_windows_outlined, 'Computadora'), (390.0, Icons.phone_iphone, 'Celular')]) IconButton(tooltip: t, isSelected: ancho == w, style: IconButton.styleFrom(backgroundColor: ancho == w ? Tinte.qolle : null, foregroundColor: Tinte.tinta), onPressed: () => setState(() => ancho = w), icon: Icon(i)),
      const SizedBox(width: 8), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Usar esta')), IconButton(tooltip: 'Cerrar', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
    ])),
    Expanded(child: ColoredBox(color: const Color(0xFFDDE4DF), child: LayoutBuilder(builder: (_, m) {
      final w = ancho * (m.maxWidth < ancho ? m.maxWidth / ancho : 1);
      return SingleChildScrollView(child: Center(child: SizedBox(width: w, child: FittedBox(fit: BoxFit.fitWidth, alignment: Alignment.topCenter, child: SizedBox(width: ancho, child: ExcludeFocus(child: IgnorePointer(child: PaginaVista(widget.d, widget.datos, ancho: ancho, pie: true))))))));
    }))),
  ])));
}

// ---------- Menú ----------
class PanelMenu extends StatelessWidget {
  const PanelMenu({super.key, required this.obra, required this.datos});
  final Obra obra;
  final DatosTienda datos;

  static const _enlaces = Campo('items', 'Enlaces', TipoCampo.lista, sub: [Campo('texto', 'Texto', TipoCampo.texto), Campo('accion', 'Abre', TipoCampo.accion), Campo('icono', 'Ícono', TipoCampo.icono, def: '')]);
  static const _accion = Campo('accion', 'El botón abre', TipoCampo.accion);

  @override
  Widget build(BuildContext context) {
    final d = obra.diseno, m = d.menu;
    void poner(Mapa c, {String grupo = ''}) => obra.cambiar(d.con(menu: m.con(c)), grupo: grupo);
    Widget titulo(String x) => Padding(padding: const EdgeInsets.only(top: 22, bottom: 9), child: Text(x, style: titular(16)));
    Widget rotulo(String x) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 8), child: Text(x, style: const TextStyle(fontWeight: FontWeight.w500)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('¿Dónde va el menú?', style: titular(16)), const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 12, children: [for (final e in MenuWeb.lugares.entries) _Lugar(e.key, e.value, elegido: m.lugar == e.key, alTocar: () => poner({'lugar': e.key}))]),
      rotulo('En el celular'), Opciones(m.celular, const {'menu': 'Guardado en un botón', 'abajo': 'Pestañas abajo'}, (v) => poner({'celular': v})),
      titulo('Qué dice'),
      if (m.items.isEmpty) ...[
        Text('Ahora muestra: ${enlacesMenu(d, datos).map((x) => x.texto).join(', ')}.', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: () => poner({'items': [for (final x in enlacesMenu(d, datos)) {'texto': x.texto, 'accion': x.accion, 'icono': x.icono}]}), icon: const Icon(Icons.edit_outlined, size: 19), label: const Text('Escribir mis propios enlaces')),
      ] else ...[
        ControlCampo(_enlaces, m.items, (v) => poner({'items': v}, grupo: 'menu/items'), obra: obra, datos: datos),
        TextButton(onPressed: () => poner({'items': const <Mapa>[]}), child: const Text('Volver al menú automático')),
      ],
      titulo('Cómo se ve'),
      rotulo('Los enlaces'), Opciones(m.forma, MenuWeb.formas, (v) => poner({'forma': v})), const SizedBox(height: 14),
      ElegirFondo('Color del menú', m.fondo, d.tema, (v) => poner({'fondo': v}, grupo: 'menu/fondo')),
      rotulo('El nombre o logo va'), Opciones(d.encabezado, const {'izquierda': 'A la izquierda', 'centrado': 'Al centro'}, (v) => obra.cambiar(d.con(encabezado: v))), const SizedBox(height: 14),
      Barrita('Tamaño del logo', m.logo, 28, 110, (v) => poner({'logo': v}, grupo: 'menu/logo')),
      Interruptor('Se queda a la vista al bajar', m.fijo, (v) => poner({'fijo': v})), Interruptor('Con lupa para buscar', m.buscar, (v) => poner({'buscar': v})),
      titulo('Botón destacado'),
      CampoVivo(clave: 'menu/boton', etiqueta: 'Texto del botón', valor: m.boton, ayuda: 'Vacío = sin botón. En el celular no se muestra', alCambiar: (v) => poner({'boton': v}, grupo: 'menu/boton')),
      if (m.boton.trim().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: ControlCampo(_accion, m.accion, (v) => poner({'accion': v}), obra: obra, datos: datos)),
      titulo('Botón de WhatsApp'),
      Opciones(m.whatsapp, const {'derecha': 'A la derecha', 'izquierda': 'A la izquierda', 'no': 'No mostrar'}, (v) => poner({'whatsapp': v})),
      titulo('Aviso arriba de todo'),
      CampoVivo(clave: 'anuncio', etiqueta: 'Texto del aviso', valor: d.anuncio, ayuda: 'Vacío = sin aviso', alCambiar: (v) => obra.cambiar(obra.diseno.con(anuncio: v), grupo: 'anuncio')), const SizedBox(height: 30),
    ]);
  }
}

/// Una pantalla en miniatura con el menú en su sitio.
class _Lugar extends StatelessWidget {
  const _Lugar(this.k, this.nombre, {required this.elegido, required this.alTocar});
  final String k, nombre;
  final bool elegido;
  final VoidCallback alTocar;
  @override
  Widget build(BuildContext context) => SizedBox(width: 78, child: Semantics(button: true, selected: elegido, label: 'Menú: $nombre', excludeSemantics: true, child: InkWell(onTap: alTocar, borderRadius: BorderRadius.circular(8), child: Column(children: [
    Container(height: 54, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: elegido ? Tinte.cochinilla : Tinte.linea, width: elegido ? 3 : 1)), clipBehavior: Clip.antiAlias, child: CustomPaint(size: Size.infinite, painter: _PintorLugar(k))),
    const SizedBox(height: 6), Text(nombre, textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontSize: 13, height: 1.2, fontWeight: elegido ? FontWeight.w700 : FontWeight.w500)),
  ]))));
}

class _PintorLugar extends CustomPainter {
  const _PintorLugar(this.k);
  final String k;
  @override
  void paint(Canvas c, Size z) {
    final menu = Paint()..color = Tinte.chilca, linea = Paint()..color = Colors.white, gris = Paint()..color = const Color(0xFFD7E0DA);
    void r(double x, double y, double w, double h, Paint p, [double q = 1.5]) => c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(q)), p);
    final w = z.width, h = z.height, izq = k == 'izquierda', der = k == 'derecha', x0 = izq ? 25.0 : 6.0, x1 = der ? w - 25 : w - 6, y0 = k == 'arriba' || k == 'oculto' ? 17.0 : 6.0;
    for (var i = 0; i < 3; i++) { final a = (x1 - x0 - 8) / 3; r(x0 + i * (a + 4), y0, a, h - y0 - (k == 'abajo' ? 20 : 6), gris); }
    switch (k) {
      case 'izquierda' || 'derecha': final x = izq ? 0.0 : w - 20; r(x, 0, 20, h, menu, 0); for (var i = 0; i < 4; i++) { r(x + 4, 10.0 + i * 8, 12, 2.4, linea); }
      case 'abajo': r(w * .14, h - 15, w * .72, 10, menu, 5); for (var i = 0; i < 3; i++) { r(w * .24 + i * w * .19, h - 11.2, w * .13, 2.4, linea); }
      case 'oculto': for (var i = 0; i < 3; i++) { r(6, 5.0 + i * 3.4, 10, 1.8, menu); }
      default: r(0, 0, w, 12, menu, 0); for (var i = 0; i < 3; i++) { r(w * .4 + i * 13, 4.8, 9, 2.4, linea); }
    }
  }
  @override
  bool shouldRepaint(_PintorLugar o) => o.k != k;
}
