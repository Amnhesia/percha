/// Encabezado, menú y pie de la web.
library;

import 'package:material_ui/material_ui.dart';

import 'bloques.dart';
import 'diseno.dart';
import 'iconos.dart';
import 'lienzo.dart';
import 'modelos.dart';
import 'tema.dart';

/// Un enlace del menú: texto, destino e ícono.
typedef EnlaceMenu = ({String texto, String accion, String icono});

/// Los enlaces que se ven: los propios de la tienda o, si no escribió ninguno, el catálogo y sus páginas.
List<EnlaceMenu> enlacesMenu(Diseno d, DatosTienda datos) {
  final propios = [for (final x in d.menu.items) if ('${x['texto'] ?? ''}'.trim().isNotEmpty) (texto: '${x['texto']}'.trim(), accion: '${x['accion'] ?? ''}'.isEmpty ? 'catalogo' : '${x['accion']}', icono: '${x['icono'] ?? ''}')];
  if (propios.isNotEmpty) return propios;
  return [
    (texto: 'Catálogo', accion: 'catalogo', icono: 'percha'),
    if (d.menu.lugar != 'arriba' && datos.prendas.any((p) => p.enOferta)) (texto: 'Ofertas', accion: 'ofertas', icono: 'oferta'),
    for (final p in d.paginas) if (p.enMenu && !p.esInicio) (texto: p.titulo, accion: 'pagina:${p.id}', icono: 'corazon'),
  ];
}

/// Dónde queda el menú en este ancho. En el celular solo puede ir en el botón o abajo.
String lugarMenu(Diseno d, double ancho) => ancho < 860 ? (d.menu.celular == 'abajo' ? 'abajo' : 'oculto') : d.menu.lugar;

/// Colores del menú: su fondo y lo que se lee encima.
({Color fondo, Color tinta, Color marca, bool propio}) coloresMenu(Estilo s, MenuWeb m) {
  final f = s.fondoDe(m.fondo), claro = f == null || m.fondo == 'suave';
  return (fondo: f ?? s.fondo, tinta: claro ? s.texto : sobre(f), marca: claro ? s.primario : (m.fondo == 'primario' ? s.acento : s.primario), propio: f != null);
}

/// Un enlace del menú, con la forma que eligió la tienda.
class BotonMenu extends StatefulWidget {
  const BotonMenu(this.x, {super.key, required this.elegido, required this.alTocar, this.ancho = false, this.conIcono = false});
  final EnlaceMenu x;
  final bool elegido, ancho, conIcono;
  final VoidCallback alTocar;
  @override
  State<BotonMenu> createState() => _BotonMenuState();
}

class _BotonMenuState extends State<BotonMenu> {
  bool encima = false;
  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, m = e.diseno.menu, c = coloresMenu(s, m), si = widget.elegido;
    final relleno = m.forma == 'pildora' && si ? c.marca : (encima && m.forma != 'linea' ? c.tinta.withValues(alpha: .08) : null);
    final tinta = m.forma == 'pildora' && si ? sobre(c.marca) : c.tinta;
    final cuerpo = AnimatedContainer(duration: const Duration(milliseconds: 140), width: widget.ancho ? double.infinity : null, constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: relleno, borderRadius: BorderRadius.circular(m.forma == 'pildora' ? 30 : s.radioBoton.clamp(0, 14)), border: m.forma == 'caja' ? Border.all(color: si ? c.tinta : c.tinta.withValues(alpha: .28)) : null),
      child: Row(mainAxisSize: widget.ancho ? MainAxisSize.max : MainAxisSize.min, children: [
        if (widget.conIcono && widget.x.icono.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 12), child: Icon(iconoWeb(widget.x.icono), size: 21, color: tinta)),
        Flexible(child: Container(padding: const EdgeInsets.only(bottom: 2), decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 2, color: m.forma == 'linea' && (si || encima) ? c.marca : Colors.transparent))),
          child: Text(widget.x.texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: s.cuerpo(t: 15.5, peso: si ? 700 : 600, altura: 1.2, color: tinta)))),
      ]));
    return Semantics(button: true, selected: si, label: widget.x.texto, excludeSemantics: true, child: MouseRegion(onEnter: (_) => setState(() => encima = true), onExit: (_) => setState(() => encima = false),
      child: Material(type: MaterialType.transparency, child: InkWell(onTap: widget.alTocar, borderRadius: BorderRadius.circular(m.forma == 'pildora' ? 30 : s.radioBoton.clamp(0, 14)), child: cuerpo))));
  }
}

/// Logo o nombre de la tienda.
class MarcaWeb extends StatelessWidget {
  const MarcaWeb({super.key, this.maximo = 260, this.centrada = false});
  final double maximo;
  final bool centrada;
  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, m = e.diseno.menu, c = coloresMenu(s, m);
    Widget nombre() => Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(e.datos.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: centrada ? TextAlign.center : null, style: s.titulo('S', color: c.tinta).copyWith(fontSize: 24)));
    return Semantics(button: true, label: 'Inicio de ${e.datos.nombre}', excludeSemantics: true, child: InkWell(onTap: () => e.ir('pagina:inicio'), child: e.datos.logo == null ? nombre()
        : ConstrainedBox(constraints: BoxConstraints(maxHeight: m.logo, maxWidth: maximo), child: Image.network(Archivos.url(e.datos.logo!), fit: BoxFit.contain, errorBuilder: (_, _, _) => nombre()))));
  }
}

class _Anuncio extends StatelessWidget {
  const _Anuncio();
  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo;
    return e.diseno.anuncio.trim().isEmpty ? const SizedBox.shrink()
        : Container(width: double.infinity, color: s.texto, padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 16), child: Text(e.diseno.anuncio, textAlign: TextAlign.center, style: s.cuerpo(t: 14, color: s.fondo, peso: 500, altura: 1.3)));
  }
}

class _Iconos extends StatelessWidget {
  const _Iconos({required this.enBolsa, this.buscar, this.conBolsa = true});
  final int enBolsa;
  final VoidCallback? buscar;
  final bool conBolsa;
  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, m = e.diseno.menu, c = coloresMenu(s, m);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (m.buscar) IconButton(tooltip: 'Buscar', onPressed: buscar ?? () => e.ir('catalogo'), icon: Icon(Icons.search, color: c.tinta)),
      if (conBolsa) IconButton(tooltip: 'Mi bolsa', onPressed: () => e.ir('bolsa'), icon: Badge(isLabelVisible: enBolsa > 0, label: Text('$enBolsa'), backgroundColor: c.marca, textColor: sobre(c.marca), child: Icon(Icons.shopping_bag_outlined, color: c.tinta))),
    ]);
  }
}

/// La franja de arriba: con enlaces, solo con la marca o con el botón del menú, según dónde vaya el menú.
class Encabezado extends StatelessWidget {
  const Encabezado({super.key, this.enBolsa = 0, this.abrirMenu, this.buscar, this.actual = '', this.conAnuncio = true});
  final int enBolsa;
  final VoidCallback? abrirMenu, buscar;

  /// Destino que se está viendo, para marcarlo.
  final String actual;
  final bool conAnuncio;

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, d = e.diseno, m = d.menu, c = coloresMenu(s, m);
    return LayoutBuilder(builder: (context, k) {
      final w = k.maxWidth, angosto = w < 860, margen = LienzoPagina.margen(w), lugar = lugarMenu(d, w), centrado = d.encabezado == 'centrado' && !angosto;
      final iconos = _Iconos(enBolsa: enBolsa, buscar: buscar, conBolsa: !(angosto && lugar == 'abajo'));
      final marca = MarcaWeb(maximo: angosto ? 170 : 300);
      final destacado = m.boton.trim().isEmpty || angosto ? null : Padding(padding: const EdgeInsets.only(left: 10), child: FilledButton(onPressed: () => e.ir(m.accion.isEmpty ? 'catalogo' : m.accion),
        style: FilledButton.styleFrom(backgroundColor: c.marca, foregroundColor: sobre(c.marca), minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 18)), child: Text(m.boton)));
      final enlaces = [for (final x in enlacesMenu(d, e.datos)) BotonMenu(x, elegido: x.accion == actual, alTocar: () => e.ir(x.accion))];
      final hamburguesa = IconButton(tooltip: 'Menú', onPressed: abrirMenu, icon: Icon(Icons.menu, color: c.tinta));
      final alto = m.logo + 12 > 56 ? m.logo + 12 : 56.0;
      final Widget fila;
      if (lugar == 'arriba' && centrado) {
        fila = Column(mainAxisSize: MainAxisSize.min, children: [Row(children: [const SizedBox(width: 96), Expanded(child: Center(child: marca)), iconos, ?destacado]), const SizedBox(height: 2), Wrap(alignment: WrapAlignment.center, spacing: 4, children: enlaces)]);
      } else if (lugar == 'arriba') {
        fila = SizedBox(height: alto, child: Row(children: [marca, const SizedBox(width: 24), Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(spacing: 4, children: enlaces))), iconos, ?destacado]));
      } else if (lugar == 'oculto') {
        fila = SizedBox(height: angosto ? (m.logo + 8 > 52 ? (m.logo + 8).clamp(52, 72) : 52) : alto, child: d.encabezado == 'centrado'
            ? Row(children: [SizedBox(width: m.buscar ? 96 : 48, child: Align(alignment: Alignment.centerLeft, child: hamburguesa)), Expanded(child: Center(child: marca)), iconos])
            : Row(children: [hamburguesa, Expanded(child: Align(alignment: Alignment.centerLeft, child: marca)), iconos, ?destacado]));
      } else {
        fila = SizedBox(height: angosto ? 52 : alto, child: d.encabezado == 'centrado' ? Row(children: [SizedBox(width: m.buscar ? 48 : 0), Expanded(child: Center(child: marca)), iconos, ?destacado])
            : Row(children: [SizedBox(width: angosto ? 10 : 0), Expanded(child: Align(alignment: Alignment.centerLeft, child: marca)), iconos, ?destacado]));
      }
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (conAnuncio) const _Anuncio(),
        Container(decoration: BoxDecoration(color: c.fondo, border: c.propio ? null : Border(bottom: BorderSide(color: s.linea))), padding: EdgeInsets.symmetric(horizontal: angosto ? 6 : margen, vertical: 8),
          child: Center(heightFactor: 1, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: s.tema.ancho), child: fila))),
      ]);
    });
  }
}

/// El menú al costado, para pantallas anchas.
class MenuLateral extends StatelessWidget {
  const MenuLateral({super.key, this.enBolsa = 0, this.actual = '', this.desliza = true, this.buscar});
  static const ancho = 236.0;
  final int enBolsa;
  final String actual;

  /// false en el editor y las miniaturas: crece con la página en vez de deslizarse.
  final bool desliza;
  final VoidCallback? buscar;

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, d = e.diseno, m = d.menu, c = coloresMenu(s, m), linea = BorderSide(color: c.propio ? Colors.transparent : s.linea), cats = e.datos.categorias;
    final centrada = d.encabezado == 'centrado';
    final contenido = Padding(padding: const EdgeInsets.fromLTRB(16, 22, 16, 28), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Align(alignment: centrada ? Alignment.center : Alignment.centerLeft, child: MarcaWeb(maximo: ancho - 32, centrada: centrada)), const SizedBox(height: 12),
      Align(alignment: centrada ? Alignment.center : Alignment.centerLeft, child: _Iconos(enBolsa: enBolsa, buscar: buscar)), const SizedBox(height: 12),
      for (final x in enlacesMenu(d, e.datos)) Padding(padding: const EdgeInsets.only(bottom: 4), child: BotonMenu(x, elegido: x.accion == actual, alTocar: () => e.ir(x.accion), ancho: true, conIcono: true)),
      if (m.items.isEmpty && cats.isNotEmpty) ...[
        Padding(padding: const EdgeInsets.fromLTRB(14, 16, 0, 4), child: Text('Categorías', style: s.cuerpo(t: 14, peso: 600, color: c.tinta.withValues(alpha: .7)))),
        for (final x in cats.take(10)) BotonMenu((texto: x.nombre, accion: 'categoria:${x.id}', icono: ''), elegido: actual == 'categoria:${x.id}', alTocar: () => e.ir('categoria:${x.id}'), ancho: true),
      ],
      if (m.boton.trim().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 18), child: FilledButton(onPressed: () => e.ir(m.accion.isEmpty ? 'catalogo' : m.accion), style: FilledButton.styleFrom(backgroundColor: c.marca, foregroundColor: sobre(c.marca)), child: Text(m.boton, textAlign: TextAlign.center))),
    ]));
    return Container(width: ancho, decoration: BoxDecoration(color: c.fondo, border: Border(right: m.lugar == 'izquierda' ? linea : BorderSide.none, left: m.lugar == 'derecha' ? linea : BorderSide.none)),
      child: desliza ? SingleChildScrollView(child: contenido) : contenido);
  }
}

/// El menú abajo: pestañas en el celular y una barra flotante en pantallas anchas.
class BarraAbajo extends StatelessWidget {
  const BarraAbajo({super.key, this.enBolsa = 0, this.actual = '', this.abrirMenu});
  final int enBolsa;
  final String actual;
  final VoidCallback? abrirMenu;

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, d = e.diseno, m = d.menu, c = coloresMenu(s, m), l = enlacesMenu(d, e.datos);
    return LayoutBuilder(builder: (context, k) {
      if (k.maxWidth >= 860) {
        return Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 18), child: Center(heightFactor: 1, child: Material(color: c.propio ? c.fondo : s.fondo, elevation: 10, shadowColor: Colors.black38, borderRadius: BorderRadius.circular(m.forma == 'pildora' ? 40 : s.radioBoton.clamp(0, 20)),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
            BotonMenu((texto: 'Inicio', accion: 'pagina:inicio', icono: 'casa'), elegido: actual == 'pagina:inicio', alTocar: () => e.ir('pagina:inicio'), conIcono: true),
            for (final x in l) BotonMenu(x, elegido: x.accion == actual, alTocar: () => e.ir(x.accion), conIcono: true),
            if (m.boton.trim().isNotEmpty) FilledButton(onPressed: () => e.ir(m.accion.isEmpty ? 'catalogo' : m.accion), style: FilledButton.styleFrom(backgroundColor: c.marca, foregroundColor: sobre(c.marca), minimumSize: const Size(48, 44)), child: Text(m.boton)),
          ]))))));
      }
      Widget pestana(String n, IconData i, String a, VoidCallback f, {int cuenta = 0}) {
        final si = a.isNotEmpty && a == actual, tinta = si ? c.marca : c.tinta.withValues(alpha: .82);
        return Expanded(child: Semantics(button: true, selected: si, label: cuenta > 0 ? '$n, $cuenta' : n, excludeSemantics: true, child: InkWell(onTap: f, child: Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Column(mainAxisSize: MainAxisSize.min, children: [
          Badge(isLabelVisible: cuenta > 0, label: Text('$cuenta'), backgroundColor: c.marca, textColor: sobre(c.marca), child: Icon(i, size: 24, color: tinta)), const SizedBox(height: 3),
          Text(n, maxLines: 1, overflow: TextOverflow.ellipsis, style: s.cuerpo(t: 12.5, peso: si ? 700 : 500, altura: 1.15, color: tinta)),
        ])))));
      }
      return Material(color: c.fondo, elevation: 0, child: DecoratedBox(decoration: BoxDecoration(border: Border(top: BorderSide(color: c.propio ? Colors.transparent : s.linea))), child: SafeArea(top: false, child: Row(children: [
        pestana('Inicio', Icons.home_outlined, 'pagina:inicio', () => e.ir('pagina:inicio')),
        for (final x in l.take(2)) pestana(x.texto, iconoWeb(x.icono.isEmpty ? 'percha' : x.icono), x.accion, () => e.ir(x.accion)),
        pestana('Bolsa', Icons.shopping_bag_outlined, 'bolsa', () => e.ir('bolsa'), cuenta: enBolsa),
        pestana('Menú', Icons.menu, '', abrirMenu ?? () {}),
      ]))));
    });
  }
}

/// Coloca el menú donde lo eligió la tienda, alrededor de [contenido].
class ArmazonWeb extends StatelessWidget {
  const ArmazonWeb({super.key, required this.contenido, this.enBolsa = 0, this.actual = '', this.abrirMenu, this.buscar, this.suelto = false, this.quieto = false});

  /// Recibe el encabezado cuando este debe irse junto con la página al bajar.
  final Widget Function(Widget? arriba) contenido;
  final int enBolsa;
  final String actual;
  final VoidCallback? abrirMenu, buscar;

  /// En el editor y las miniaturas la página crece y no se desliza. La barra de abajo la pone quien lo usa.
  final bool suelto;

  /// Al editar, el menú no responde a los toques.
  final bool quieto;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, k) {
    final e = EntornoWeb.de(context), d = e.diseno, lugar = lugarMenu(d, k.maxWidth), lado = lugar == 'izquierda' || lugar == 'derecha';
    Widget fijo(Widget w) => IgnorePointer(ignoring: quieto, child: w);
    if (lado) {
      final menu = MenuLateral(enBolsa: enBolsa, actual: actual, desliza: !suelto, buscar: buscar);
      if (suelto) {
        final c = coloresMenu(e.estilo, d.menu);
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [const _Anuncio(), Stack(children: [
          Positioned(left: lugar == 'izquierda' ? 0 : null, right: lugar == 'derecha' ? 0 : null, top: 0, bottom: 0, width: MenuLateral.ancho, child: DecoratedBox(decoration: BoxDecoration(color: c.fondo, border: c.propio ? null : Border(right: lugar == 'izquierda' ? BorderSide(color: e.estilo.linea) : BorderSide.none, left: lugar == 'derecha' ? BorderSide(color: e.estilo.linea) : BorderSide.none)))),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [if (lugar == 'izquierda') fijo(menu), Expanded(child: contenido(null)), if (lugar == 'derecha') fijo(menu)]),
        ])]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const _Anuncio(), Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [if (lugar == 'izquierda') menu, Expanded(child: contenido(null)), if (lugar == 'derecha') menu]))]);
    }
    final arriba = Encabezado(enBolsa: enBolsa, abrirMenu: abrirMenu, buscar: buscar, actual: actual);
    if (suelto) return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [fijo(arriba), contenido(null)]);
    final abajo = lugar == 'abajo' ? BarraAbajo(enBolsa: enBolsa, actual: actual, abrirMenu: abrirMenu) : null, cuerpo = contenido(d.menu.fijo ? null : arriba);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (d.menu.fijo) arriba,
      Expanded(child: abajo != null && k.maxWidth >= 860 ? Stack(children: [Positioned.fill(child: cuerpo), Positioned(left: 0, right: 0, bottom: 0, child: abajo)]) : cuerpo),
      if (abajo != null && k.maxWidth < 860) abajo,
    ]);
  });
}

class PieWeb extends StatelessWidget {
  const PieWeb({super.key});
  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, d = e.datos, t = d.tienda, w = d.web;
    final tinta = s.fondo;
    Widget enlace(String n, String accion) => TextButton(onPressed: () => e.ir(accion), style: TextButton.styleFrom(foregroundColor: tinta, alignment: Alignment.centerLeft, padding: EdgeInsets.zero, minimumSize: const Size(44, 40)), child: Text(n, style: s.cuerpo(t: 15, color: tinta)));
    Widget grupo(String n, List<Widget> h) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(n, style: s.cuerpo(t: 16, peso: 700, color: tinta)), const SizedBox(height: 6), ...h]);
    return ColoredBox(color: s.texto, child: LayoutBuilder(builder: (context, m) {
      final margen = LienzoPagina.margen(m.maxWidth), util = (m.maxWidth - margen * 2).clamp(0.0, s.tema.ancho), n = util < 620 ? 1 : 3, ancho = (util - 40 * (n - 1)) / n;
      final redes = [for (final x in const {'instagram': 'Instagram', 'facebook': 'Facebook', 'tiktok': 'TikTok'}.entries) if ('${w[x.key] ?? ''}'.isNotEmpty) enlace(x.value, 'url:${enlaceRed(x.key, '${w[x.key]}')}')];
      return Padding(padding: EdgeInsets.fromLTRB(margen, 48, margen, 96), child: Center(child: SizedBox(width: util, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 40, runSpacing: 36, children: [
          SizedBox(width: ancho - .01, child: grupo(d.nombre, [
            if (d.direccionCompleta.isNotEmpty) Text(d.direccionCompleta, style: s.cuerpo(t: 15, color: tinta.withValues(alpha: .85))),
            if ('${w['horario'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${w['horario']}', style: s.cuerpo(t: 15, color: tinta.withValues(alpha: .85)))),
            if (d.whatsapp != null) enlace('WhatsApp ${d.whatsapp}', 'whatsapp'),
            if ('${t['correo'] ?? ''}'.isNotEmpty) enlace('${t['correo']}', 'url:mailto:${t['correo']}'),
          ])),
          SizedBox(width: ancho - .01, child: grupo('Ayuda', [if (d.permiteMapa) enlace('Dónde estamos', 'ubicacion'), enlace('Cambios y devoluciones', 'cambios'), if (!d.personal) enlace('Busca tu comprobante', 'comprobante'), enlace('Libro de reclamaciones', 'reclamos')])),
          if (redes.isNotEmpty) SizedBox(width: ancho - .01, child: grupo('Síguenos', redes)),
        ]),
        const SizedBox(height: 36),
        Text(['${t['razon_social'] ?? d.nombre}', if ('${t['ruc'] ?? ''}'.isNotEmpty) 'RUC ${t['ruc']}'].join(', '), style: s.cuerpo(t: 14, color: tinta.withValues(alpha: .7))),
      ]))));
    }));
  }
}
