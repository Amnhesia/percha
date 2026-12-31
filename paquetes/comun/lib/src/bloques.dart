/// Cómo se ve cada cuadro.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

import 'colores_logo.dart' show contraste;
import 'diseno.dart';
import 'formato.dart';
import 'iconos.dart';
import 'lienzo.dart';
import 'mapa.dart';
import 'mensajes.dart';
import 'modelos.dart';
import 'movimiento.dart';
import 'siluetas.dart';
import 'tema.dart';
import 'texto_rico.dart';
import 'video.dart';

part 'bloques_mas.dart';

/// Cuadros que pintan su propio fondo, de borde a borde.
const bloquesPropios = {'portada', 'banner', 'imagen', 'video', 'espacio', 'cinta', 'carrusel', 'marquesina', 'separador', 'comparar', 'ventana'};

CrossAxisAlignment _cruce(String a) => switch (a) { 'centro' => CrossAxisAlignment.center, 'derecha' => CrossAxisAlignment.end, _ => CrossAxisAlignment.start };
TextAlign _texto(String a) => switch (a) { 'centro' => TextAlign.center, 'derecha' => TextAlign.right, _ => TextAlign.left };
WrapAlignment _envoltura(String a) => switch (a) { 'centro' => WrapAlignment.center, 'derecha' => WrapAlignment.end, _ => WrapAlignment.start };

class BloqueVista extends StatelessWidget {
  const BloqueVista(this.b, {super.key, required this.ancho, required this.util, this.altoMinimo, this.alto});
  final Bloque b;

  /// Ancho del cuadro y ancho del contenido (menor cuando va de borde a borde).
  final double ancho, util;
  final double? altoMinimo;

  /// Alto propio según la pantalla, para que los cuadros de una fila midan lo mismo.
  final double? alto;

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo;
    final propio = bloquesPropios.contains(b.tipo), foto = propio ? '' : b.t('fondo_img');
    final conFondo = s.fondoDe(b.t('fondo')) ?? (foto.isEmpty ? null : s.texto), otro = s.fondoDe(b.t('fondo2'));
    // Sobre una foto manda el blanco; sobre un degradado, lo que se lea en la mezcla de los dos colores.
    final tinta = s.fondoDe(b.t('tinta')) ?? (foto.isNotEmpty ? Colors.white : conFondo == null ? s.texto : (b.t('fondo') == 'suave' && otro == null ? s.texto : otro == null ? sobre(conFondo) : _sobreMezcla(b, conFondo, otro)));
    final completo = ancho > util;
    final r = b.t('relleno', conFondo != null && !propio ? 'M' : (completo && b.tipo != 'colgador' ? 'M' : '0'));
    final aire = switch (r) { 'S' => 16.0, 'M' => ancho < 640 ? 24.0 : 32.0, 'L' => ancho < 640 ? 40.0 : 72.0, _ => 0.0 };
    // Con fondo y a lo ancho del contenido, el relleno lateral se descuenta del contenido.
    final lateral = propio || completo ? 0.0 : (conFondo == null ? 0.0 : (aire == 0 ? 0.0 : math.min(aire, 32.0)));
    final dentro = util - lateral * 2;
    Widget c = _Contenido(b, ancho: propio ? ancho : dentro, util: propio ? util : dentro, tinta: tinta, fondo: conFondo, alto: alto);
    if (!propio) {
      c = Padding(padding: EdgeInsets.symmetric(vertical: aire == 0 && completo ? 20 : aire, horizontal: lateral), child: completo && b.tipo != 'colgador' ? Center(child: SizedBox(width: util, child: c)) : c);
    }
    if (altoMinimo != null) c = ConstrainedBox(constraints: BoxConstraints(minHeight: altoMinimo!), child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: SizedBox(width: double.infinity, child: c)));
    c = DefaultTextStyle.merge(style: s.cuerpo(color: tinta), child: IconTheme.merge(data: IconThemeData(color: tinta), child: c));
    if (b.tipo == 'ventana' || b.tipo == 'separador') return c;
    if (propio && b.tipo != 'cinta' && b.tipo != 'marquesina') return completo ? c : ClipRRect(borderRadius: s.radio, child: c);
    if (conFondo == null) return c;
    final fondo = DecoratedBox(decoration: BoxDecoration(color: conFondo, gradient: degradado(b, conFondo, otro), borderRadius: completo ? null : s.radio), child: foto.isEmpty ? c : null);
    if (foto.isEmpty) return fondo;
    return ClipRRect(borderRadius: completo ? BorderRadius.zero : s.radio, child: Stack(children: [
      Positioned.fill(child: fondo), Positioned.fill(child: Image.network(Archivos.url(foto), fit: BoxFit.cover, excludeFromSemantics: true, errorBuilder: (_, _, _) => const SizedBox.shrink())),
      Positioned.fill(child: ColoredBox(color: Colors.black.withValues(alpha: b.n('oscurecer_fondo', 45) / 100))), c]));
  }
}

/// El color de texto que se lee en toda la zona del degradado donde va escrito.
Color _sobreMezcla(Bloque b, Color uno, Color dos) {
  final (desde, hasta) = b.t('fondo_dir').isEmpty ? (.2, .8) : switch (b.t('alineacion', b.tipo == 'redes' ? 'centro' : 'izquierda')) { 'centro' => (.25, .75), 'derecha' => (.45, 1.0), _ => (0.0, .55) };
  final zona = [for (var i = 0; i <= 4; i++) Color.lerp(uno, dos, desde + (hasta - desde) * i / 4)!];
  double peor(Color c) => zona.map((f) => contraste(c, f)).reduce(math.min);
  const oscuro = Color(0xFF14201D);
  return peor(Colors.white) >= peor(oscuro) ? Colors.white : oscuro;
}

/// Lo que hace un botón: abre un destino o escribe por WhatsApp.
void tocarAccion(EntornoWeb e, String accion) => accion == 'whatsapp' ? e.whatsapp(redactar('general', {'tienda': e.datos.nombre}, propios: e.datos.mensajes)) : e.ir(accion);

/// El degradado entre los dos colores de un cuadro, si eligió un segundo color.
Gradient? degradado(Bloque b, Color uno, Color? dos) => dos == null ? null : LinearGradient(colors: [uno, dos],
  begin: switch (b.t('fondo_dir')) { 'lado' => Alignment.centerLeft, 'esquina' => Alignment.topLeft, _ => Alignment.topCenter }, end: switch (b.t('fondo_dir')) { 'lado' => Alignment.centerRight, 'esquina' => Alignment.bottomRight, _ => Alignment.bottomCenter });

class _Contenido extends StatelessWidget {
  const _Contenido(this.b, {required this.ancho, required this.util, required this.tinta, required this.fondo, this.alto});
  final Bloque b;
  final double ancho, util;
  final double? alto;
  final Color tinta;
  final Color? fondo;

  double _alto([String def = 'M']) => alto ?? altoDe(b, ancho, def);

  Widget _titulo(Estilo s, String t, {String def = 'M', String? alin}) => t.isEmpty
      ? const SizedBox.shrink()
      : Semantics(header: true, child: Text(t, textAlign: _texto(alin ?? b.t('alineacion')), style: s.titulo(b.t('talla', def), color: tinta, disponible: util, familia: b.t('letra'))));

  Widget _boton(EntornoWeb e, String texto, String accion, {bool principal = true, Color? base, Color? tintaPropia, String? estilo, String icono = '', String tamano = 'M'}) {
    if (texto.isEmpty) return const SizedBox.shrink();
    final s = e.estilo, sobreColor = base ?? fondo, letra = tintaPropia ?? tinta;
    // Sobre un fondo del mismo color primario, el botón se invierte para que se vea.
    final chocan = sobreColor != null && (sobreColor.computeLuminance() - s.primario.computeLuminance()).abs() < .12;
    final color = chocan ? sobre(sobreColor) : s.primario, como = principal ? (estilo ?? s.tema.estiloBoton) : 'fino';
    void tocar() => tocarAccion(e, accion.isEmpty ? 'catalogo' : accion);
    final medida = switch (tamano) { 'S' => const Size(48, 44), 'L' => const Size(64, 60), _ => null }, aire = switch (tamano) { 'S' => const EdgeInsets.symmetric(horizontal: 18), 'L' => const EdgeInsets.symmetric(horizontal: 34), _ => null };
    final grande = tamano == 'L' ? s.cuerpo(t: 18, peso: 700, altura: 1.2) : null;
    final hijo = icono.isEmpty ? Text(texto, textAlign: TextAlign.center) : Row(mainAxisSize: MainAxisSize.min, children: [icono == 'whatsapp' ? IconoWhatsapp(t: 19, color: como == 'solido' ? sobre(color) : letra) : Icon(iconoWeb(icono), size: 20), const SizedBox(width: 9), Flexible(child: Text(texto))]);
    return switch (como) {
      'borde' => OutlinedButton(onPressed: tocar, style: OutlinedButton.styleFrom(foregroundColor: chocan || sobreColor != null ? letra : color, side: BorderSide(color: chocan || sobreColor != null ? letra : color, width: 1.8), minimumSize: medida, padding: aire, textStyle: grande), child: hijo),
      'suave' => FilledButton(onPressed: tocar, style: FilledButton.styleFrom(backgroundColor: letra.withValues(alpha: .1), foregroundColor: letra, minimumSize: medida, padding: aire, textStyle: grande), child: hijo),
      'texto' => TextButton(onPressed: tocar, style: TextButton.styleFrom(foregroundColor: letra, minimumSize: medida, textStyle: grande), child: DefaultTextStyle.merge(style: TextStyle(decoration: TextDecoration.underline, decorationColor: letra), child: hijo)),
      'fino' => OutlinedButton(onPressed: tocar, style: OutlinedButton.styleFrom(foregroundColor: letra, side: BorderSide(color: letra.withValues(alpha: .55), width: 1.2), minimumSize: medida, padding: aire, textStyle: grande), child: hijo),
      _ => FilledButton(onPressed: tocar, style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: sobre(color), minimumSize: medida, padding: aire, textStyle: grande), child: hijo),
    };
  }

  Widget _tocable(EntornoWeb e, Widget w) {
    final a = b.t('accion');
    if (a.isEmpty) return w;
    return MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(onTap: () => tocarAccion(e, a), child: w));
  }

  Widget _red(String ruta, {BoxFit fit = BoxFit.cover}) => Image.network(Archivos.url(ruta), fit: fit, width: double.infinity, height: double.infinity, excludeFromSemantics: true, errorBuilder: (_, _, _) => const _SinImagen());

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, al = b.t('alineacion', 'izquierda');
    switch (b.tipo) {
      case 'portada': return _portada(e, al);
      case 'banner': return _banner(e, al);
      case 'colgador':
        final ps = e.datos.seleccion(b.t('seleccion', 'nuevas'), ids: b.textos('ids'), max: b.n('cantidad', 10));
        return Padding(padding: const EdgeInsets.symmetric(vertical: 28), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (b.t('titulo').isNotEmpty) Center(child: SizedBox(width: util, child: Padding(padding: const EdgeInsets.only(bottom: 22), child: _titulo(s, b.t('titulo'))))),
          ps.isEmpty ? _vacio(e, 'Aquí se colgarán las prendas que autorices') : Colgador(prendas: ps, sangria: (ancho - util) / 2, tinta: tinta),
        ]));
      case 'prendas':
        final ps = e.datos.seleccion(b.t('seleccion', 'nuevas'), ids: b.textos('ids'), max: b.n('cantidad', 8));
        if (ps.isEmpty && !e.editando) return const SizedBox.shrink();
        return Column(crossAxisAlignment: _cruce(al), children: [
          if (b.t('titulo').isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 20), child: _titulo(s, b.t('titulo'))),
          ps.isEmpty ? _vacio(e, 'No hay prendas autorizadas en esta selección') : CuadriculaPrendas(ps, ancho: util, columnas: b.n('columnas', 4), tinta: tinta),
          if (b.t('boton').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 24), child: _boton(e, b.t('boton'), b.t('accion', 'catalogo'), principal: false)),
        ]);
      case 'prenda': return _prenda(e);
      case 'categorias': return _categorias(e, al);
      case 'titulo':
        return Column(crossAxisAlignment: _cruce(al), children: [
          _titulo(s, b.t('texto'), def: 'L'),
          if (b.t('bajada').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: Text(b.t('bajada'), textAlign: _texto(al), style: s.cuerpo(t: 17, color: tinta.withValues(alpha: .8))))),
        ]);
      case 'texto':
        return Align(alignment: al == 'centro' ? Alignment.center : (al == 'derecha' ? Alignment.centerRight : Alignment.centerLeft), heightFactor: 1,
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 700), child: _rico(e, b.t('texto'), s.cuerpo(t: b.n('tamano', 17).toDouble(), color: tinta, altura: 1.6), al)));
      case 'imagen':
        final img = SizedBox(height: _alto(), child: b.t('imagen').isEmpty ? _SinImagen(mostrar: e.editando) : _red(b.t('imagen'), fit: b.t('ajuste') == 'contener' ? BoxFit.contain : BoxFit.cover));
        if (b.t('imagen').isEmpty && b.t('dibujo').isNotEmpty) return _tocable(e, Container(height: _alto(), color: fondo ?? s.suave, padding: const EdgeInsets.all(28), child: _Dibujo(b.t('dibujo'), color: tonoDibujo(s, fondo ?? s.suave))));
        if (b.t('imagen').isEmpty && !e.editando) return const SizedBox.shrink();
        return _tocable(e, b.t('pie').isEmpty ? img : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [img, Padding(padding: const EdgeInsets.only(top: 10), child: Text(b.t('pie'), style: s.cuerpo(t: 15, color: s.tenue)))]));
      case 'galeria':
        final l = b.textos('imagenes');
        if (l.isEmpty) return e.editando ? SizedBox(height: 200, child: _SinImagen()) : const SizedBox.shrink();
        final n = util < 640 ? math.min(2, b.n('columnas', 4)) : b.n('columnas', 4), g = 12.0, w = (util - g * (n - 1)) / n;
        return Wrap(spacing: g, runSpacing: g, children: [for (final i in l) ClipRRect(borderRadius: s.radio, child: SizedBox(width: w - .01, height: altoDe(b, ancho, 'S'), child: _red(i)))]);
      case 'video': return _video(e);
      case 'ventajas': return _ventajas(e, al);
      case 'testimonios':
        final l = b.lista('items').where((x) => '${x['texto'] ?? ''}'.trim().isNotEmpty).toList();
        if (l.isEmpty) return e.editando ? _vacio(e, 'Escribe aquí lo que te han dicho tus clientes') : const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _titulo(s, b.t('titulo')), const SizedBox(height: 20),
          _columnas(l.length.clamp(1, 3), 28, [for (final x in l) Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('“${x['texto']}”', style: s.cuerpo(t: 18, color: tinta, altura: 1.45)), const SizedBox(height: 10), Text('${x['nombre'] ?? ''}', style: s.cuerpo(t: 14, color: tinta.withValues(alpha: .7), peso: 600)),
          ])]),
        ]);
      case 'preguntas':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _titulo(s, b.t('titulo')), const SizedBox(height: 8),
          for (final x in b.lista('items')) _Pregunta('${x['pregunta'] ?? ''}', '${x['respuesta'] ?? ''}', tinta),
        ]);
      case 'whatsapp':
        final fila = util > 760 && al == 'izquierda';
        final textos = Column(crossAxisAlignment: _cruce(al), mainAxisSize: MainAxisSize.min, children: [
          _titulo(s, b.t('titulo')), if (b.t('texto').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(b.t('texto'), textAlign: _texto(al), style: s.cuerpo(t: 17, color: tinta.withValues(alpha: .85)))),
        ]);
        final boton = FilledButton.icon(
          onPressed: () => e.whatsapp(b.t('mensaje').trim().isNotEmpty ? b.t('mensaje') : redactar('general', {'tienda': e.datos.nombre}, propios: e.datos.mensajes)),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0B7A5B), foregroundColor: Colors.white), icon: const IconoWhatsapp(t: 20), label: Text(b.t('boton', 'Escríbenos')));
        return fila ? Row(children: [Expanded(child: textos), const SizedBox(width: 24), boton]) : Column(crossAxisAlignment: _cruce(al), children: [textos, const SizedBox(height: 18), boton]);
      case 'ubicacion': return _Ubicacion(b, tinta, ancho, util);
      case 'cinta':
        return _tocable(e, Container(width: double.infinity, color: ancho > util ? null : null, padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18), child: Text(b.t('texto'), textAlign: TextAlign.center, style: s.cuerpo(t: 16, peso: 600, color: tinta, altura: 1.3))));
      case 'redes':
        final w = e.datos.web;
        final l = [for (final x in const {'instagram': 'Instagram', 'facebook': 'Facebook', 'tiktok': 'TikTok'}.entries) if ('${w[x.key] ?? ''}'.isNotEmpty) (x.value, enlaceRed(x.key, '${w[x.key]}'))];
        if (l.isEmpty && !e.editando) return const SizedBox.shrink();
        return Column(crossAxisAlignment: _cruce(al), children: [
          _titulo(s, b.t('titulo')), const SizedBox(height: 14),
          l.isEmpty ? _vacio(e, 'Escribe tus redes en Datos de la web') : Wrap(spacing: 10, runSpacing: 10, alignment: _envoltura(al), children: [for (final x in l) OutlinedButton(onPressed: () => e.ir('url:${x.$2}'), style: OutlinedButton.styleFrom(foregroundColor: tinta), child: Text(x.$1))]),
        ]);
      case 'espacio':
        return SizedBox(height: b.n('alto_px', 48).toDouble(), child: b.si('linea') ? Center(child: Container(height: 1, color: s.linea)) : null);
      default: return _mas(e, al);
    }
  }

  Widget _rico(EntornoWeb e, String t, TextStyle estilo, String al) => TextoRico(t, estilo: estilo, enlace: fondo == null ? e.estilo.primario : tinta, alinear: _texto(al), ir: (a) => tocarAccion(e, a));

  Widget _vacio(EntornoWeb e, String t) => Container(width: double.infinity, alignment: Alignment.center, padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(border: Border.all(color: tinta.withValues(alpha: .25)), borderRadius: e.estilo.radio), child: Text(t, textAlign: TextAlign.center, style: e.estilo.cuerpo(t: 15, color: tinta.withValues(alpha: .7))));

  /// Columnas que se apilan cuando no entran.
  Widget _columnas(int n, double g, List<Widget> hijos) {
    final c = math.max(1, math.min(n, (util / 230).floor())), w = (util - g * (c - 1)) / c;
    return Wrap(spacing: g, runSpacing: g, children: [for (final h in hijos) SizedBox(width: w - .01, child: h)]);
  }

  Widget _portada(EntornoWeb e, String al) {
    final s = e.estilo, img = b.t('imagen'), alto = _alto('L'), colgar = b.si('colgador'), angosto = util < 820, conFoto = img.isNotEmpty || b.t('video').isNotEmpty;
    final color = conFoto && b.t('tinta').isEmpty ? Colors.white : tinta;
    final ps = colgar ? e.datos.seleccion(b.t('seleccion', 'nuevas'), ids: b.textos('ids'), max: angosto ? 6 : 8) : const <Prenda>[];
    final mitad = colgar && !angosto && ps.isNotEmpty;
    final dibujo = !colgar && !conFoto ? b.t('dibujo') : '', alLado = dibujo.isNotEmpty && util >= 620;
    final anchoTexto = mitad ? util * .46 : alLado ? util * .54 : math.min(util, 860.0);
    final textos = SizedBox(width: anchoTexto, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: _cruce(al), children: [
      if (b.t('titulo').isNotEmpty) Semantics(header: true, child: Text(b.t('titulo'), textAlign: _texto(al), style: s.titulo(b.t('talla', 'XL'), color: color, disponible: anchoTexto * (mitad ? 1.12 : 1), familia: b.t('letra')))),
      if (b.t('bajada').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 18), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: Text(b.t('bajada'), textAlign: _texto(al), style: s.cuerpo(t: 18, color: color.withValues(alpha: .88))))),
      if (b.t('boton').isNotEmpty || b.t('boton2').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 26), child: Wrap(spacing: 12, runSpacing: 12, alignment: _envoltura(al), children: [
        _boton(e, b.t('boton'), b.t('accion'), base: conFoto ? const Color(0xFF555555) : null, tintaPropia: color), if (b.t('boton2').isNotEmpty) _boton(e, b.t('boton2'), b.t('accion2'), principal: false, tintaPropia: color),
      ])),
    ]));
    final base = _base(e, img, b.t('video'));
    if (mitad) {
      final lado = (ancho - util) / 2;
      return Stack(children: [
        Positioned.fill(child: base),
        Positioned(left: lado + util * .48, right: 0, top: 0, bottom: 0, child: OverflowBox(minHeight: alto, maxHeight: alto, alignment: Alignment.topCenter, child: Colgador(prendas: ps, sangria: 12, tinta: color, alto: alto, enPortada: true))),
        ConstrainedBox(constraints: BoxConstraints(minHeight: alto), child: Padding(padding: EdgeInsets.fromLTRB(lado, 32, 0, 32), child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: textos))),
      ]);
    }
    final margen = math.max((ancho - util) / 2, ancho > util ? 0.0 : 20.0);
    if (dibujo.isNotEmpty) {
      final figura = _Dibujo(dibujo, color: tonoDibujo(s, fondo ?? s.suave));
      return Stack(children: [Positioned.fill(child: base), ConstrainedBox(constraints: BoxConstraints(minHeight: alto), child: Padding(padding: EdgeInsets.symmetric(horizontal: margen, vertical: 36), child: alLado
          ? Row(children: [textos, SizedBox(width: util * .05), Expanded(child: SizedBox(height: alto * .82, child: figura))])
          : Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: _cruce(al), children: [textos, const SizedBox(height: 22), SizedBox(height: 210, width: double.infinity, child: figura)])))]);
    }
    return Stack(children: [
      Positioned.fill(child: base),
      ConstrainedBox(constraints: BoxConstraints(minHeight: colgar && ps.isNotEmpty ? 0 : alto), child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: EdgeInsets.fromLTRB(margen, 40, margen, 32), child: Align(alignment: al == 'centro' ? Alignment.center : (al == 'derecha' ? Alignment.centerRight : Alignment.centerLeft), heightFactor: 1, child: textos)),
        if (colgar && ps.isNotEmpty) Colgador(prendas: ps, sangria: margen, tinta: color, alto: 300, enPortada: true),
      ])),
    ]);
  }

  /// El fondo de una portada o un anuncio: color, degradado, foto o video corto.
  Widget _base(EntornoWeb e, String img, String video) {
    final s = e.estilo, uno = fondo ?? s.suave, foto = img.isNotEmpty || video.isNotEmpty;
    return DecoratedBox(decoration: BoxDecoration(color: uno, gradient: degradado(b, uno, s.fondoDe(b.t('fondo2')))), child: !foto ? const SizedBox.expand() : Stack(fit: StackFit.expand, children: [
      if (video.isNotEmpty && !e.editando) VideoPropio(video, solo: true, portada: img) else if (img.isNotEmpty) _red(img) else const ColoredBox(color: Color(0xFF3A3F45), child: Center(child: Icon(Icons.videocam_outlined, size: 54, color: Colors.white38))),
      ColoredBox(color: Colors.black.withValues(alpha: b.n('oscurecer', 30) / 100)),
    ]));
  }

  Widget _banner(EntornoWeb e, String al) {
    final s = e.estilo, img = b.t('imagen'), foto = img.isNotEmpty || b.t('video').isNotEmpty, color = foto && b.t('tinta').isEmpty ? Colors.white : tinta, alto = _alto();
    final v = switch (b.t('vertical', 'abajo')) { 'arriba' => MainAxisAlignment.start, 'centro' => MainAxisAlignment.center, _ => MainAxisAlignment.end };
    final m = ancho > util ? math.max((ancho - util) / 2, 18.0) : (ancho < 420 ? 20.0 : 32.0);
    final dibujo = foto ? '' : b.t('dibujo'), alLado = dibujo.isNotEmpty && ancho >= 460, figura = dibujo.isEmpty ? null : _Dibujo(dibujo, color: tonoDibujo(s, fondo ?? s.suave));
    final libre = ancho - m * 2, textos = alLado ? libre * .56 : libre;
    return _tocable(e, ConstrainedBox(constraints: BoxConstraints(minHeight: alto), child: Stack(fit: StackFit.passthrough, children: [
      Positioned.fill(child: _base(e, img, b.t('video'))),
      if (alLado) Positioned(right: m * .6, top: alto * .08, bottom: alto * .08, width: libre * .38, child: figura!),
      ConstrainedBox(constraints: BoxConstraints(minHeight: alto), child: Padding(padding: EdgeInsets.fromLTRB(m, 30, m + (alLado ? libre * .44 : 0), 30.0 + b.n('aire_abajo', 0)), child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: v, crossAxisAlignment: _cruce(al), children: [
        if (figura != null && !alLado) Padding(padding: const EdgeInsets.only(bottom: 18), child: SizedBox(height: math.max(120, alto * .42), width: libre, child: figura)),
        if (b.t('titulo').isNotEmpty) SizedBox(width: double.infinity, child: Semantics(header: true, child: Text(b.t('titulo'), textAlign: _texto(al), style: s.titulo(b.t('talla', 'M'), color: color, disponible: textos, familia: b.t('letra'))))),
        if (b.t('bajada').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: Text(b.t('bajada'), textAlign: _texto(al), style: s.cuerpo(t: 16, color: color.withValues(alpha: .88))))),
        if (b.t('boton').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 18), child: _boton(e, b.t('boton'), b.t('accion'), base: foto ? const Color(0xFF555555) : null, tintaPropia: color)),
      ]))),
    ])));
  }

  Widget _prenda(EntornoWeb e) {
    final s = e.estilo, p = e.datos.prenda(b.t('prenda_id')) ?? (e.editando ? e.datos.prendas.firstOrNull : null);
    if (p == null) return e.editando ? _vacio(e, 'Escoge la prenda de este cuadro') : const SizedBox.shrink();
    final lado = b.t('forma') == 'lado' && util > 420, alto = _alto();
    final img = GestureDetector(onTap: () => e.ir('prenda:${p.id}'), child: MouseRegion(cursor: SystemMouseCursors.click, child: b.t('imagen').isEmpty ? ImagenPrenda(p, margen: .06) : _red(b.t('imagen'))));
    final datos = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(b.t('titulo', '').isEmpty ? p.nombre : b.t('titulo'), style: s.titulo(b.t('talla', 'S'), color: tinta, disponible: lado ? util / 2 : util)),
      if (b.t('texto').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(b.t('texto'), style: s.cuerpo(t: 15, color: tinta.withValues(alpha: .8)))),
      if (e.datos.conPrecios) Padding(padding: const EdgeInsets.only(top: 8), child: PrecioPrenda(p, tinta: tinta, t: 20)),
      const SizedBox(height: 14),
      _boton(e, b.t('boton', 'Comprar'), 'prenda:${p.id}'),
    ]);
    return lado
        ? Row(children: [Expanded(child: SizedBox(height: alto, child: img)), const SizedBox(width: 24), Expanded(child: datos)])
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(height: alto * .8, width: double.infinity, child: img), const SizedBox(height: 16), datos]);
  }

  Widget _categorias(EntornoWeb e, String al) {
    final s = e.estilo, l = e.datos.categorias;
    if (l.isEmpty) return e.editando ? _vacio(e, 'Aquí saldrán tus categorías cuando autorices prendas') : const SizedBox.shrink();
    final n = util < 640 ? 2 : math.min(math.max(3, (util / 190).floor()), math.max(3, math.min(l.length, 6))), g = 14.0, w = (util - g * (n - 1)) / n;
    return Column(crossAxisAlignment: _cruce(al), children: [
      if (b.t('titulo').isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 20), child: _titulo(s, b.t('titulo'))),
      b.t('estilo') == 'botones'
          ? Wrap(spacing: 10, runSpacing: 10, alignment: _envoltura(al), children: [for (final c in l) OutlinedButton(onPressed: () => e.ir('categoria:${c.id}'), style: OutlinedButton.styleFrom(foregroundColor: tinta), child: Text(c.nombre))])
          : Wrap(spacing: g, runSpacing: g, children: [for (final (i, c) in l.indexed) SizedBox(width: w - .01, height: 148, child: Material(
              color: i.isEven ? s.suave : Color.lerp(s.acento, s.fondo, .55), borderRadius: s.radio, clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: () => e.ir('categoria:${c.id}'), child: Stack(children: [
                Positioned(right: -14, bottom: -26, width: 118, height: 138, child: CustomPaint(painter: PintorPrenda(c.silueta, Color.lerp(s.primario, s.fondo, .15)!))),
                Padding(padding: const EdgeInsets.all(14), child: Text(c.nombre, style: s.cuerpo(t: 16, peso: 700, altura: 1.2, color: i.isEven ? s.texto : sobre(Color.lerp(s.acento, s.fondo, .55)!)))),
              ]))))]),
    ]);
  }

  Widget _ventajas(EntornoWeb e, String al) {
    final s = e.estilo, l = b.lista('items');
    return _columnas(l.length.clamp(1, 4), 24, [for (final x in l) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(iconoWeb('${x['icono']}'), size: 28, color: tinta), const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${x['titulo'] ?? ''}', style: s.cuerpo(t: 16, peso: 700, color: tinta, altura: 1.3)), Text('${x['texto'] ?? ''}', style: s.cuerpo(t: 15, color: tinta.withValues(alpha: .78)))])),
    ])]);
  }

  Widget _video(EntornoWeb e) {
    final propio = b.t('archivo'), v = videoDe(b.t('enlace')), forma = b.t('forma', 'horizontal');
    if (propio.isEmpty && v == null) {
      return e.editando ? SizedBox(height: _alto(), child: _vacio(e, problemaVideo(b.t('enlace')) ?? 'Pega el enlace de un video o sube uno corto')) : const SizedBox.shrink();
    }
    final vertical = forma == 'vertical' || (forma == 'horizontal' && b.p['forma'] == null && (v?.vertical ?? false));
    final alto = vertical ? math.min(_alto() * 1.5, ancho * 16 / 9) : _alto();
    final w = CuadroVideo(enlace: propio.isEmpty ? v : null, archivo: propio, portada: b.t('portada'), titulo: b.t('titulo'), solo: b.si('solo'), quieto: e.editando, estilo: e.estilo);
    return SizedBox(height: alto, child: vertical ? ColoredBox(color: fondo ?? Colors.transparent, child: Center(child: AspectRatio(aspectRatio: 9 / 16, child: ClipRRect(borderRadius: e.estilo.radio, child: w)))) : w);
  }
}

class _Ubicacion extends StatefulWidget {
  const _Ubicacion(this.b, this.tinta, this.ancho, this.util);
  final Bloque b;
  final Color tinta;
  final double ancho, util;
  @override
  State<_Ubicacion> createState() => _UbicacionState();
}

class _UbicacionState extends State<_Ubicacion> {
  String? cerca;      // null = la tienda
  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, d = e.datos, b = widget.b, tinta = widget.tinta, img = b.t('imagen'), alto = altoDe(b, widget.ancho);
    final lugar = lugarDeTienda(d), conMapa = d.permiteMapa && lugar.isNotEmpty, distrito = enTitulo('${d.tienda['distrito'] ?? ''}');
    final lugares = [if (conMapa) for (final x in b.lista('lugares')) if ('${x['nombre'] ?? ''}'.trim().isNotEmpty) ('${x['nombre']}'.trim(), '${x['nota'] ?? ''}'.trim())];
    final visto = lugares.any((x) => x.$1 == cerca) ? cerca : null;
    Widget dato(IconData i, String t) => Padding(padding: const EdgeInsets.only(top: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(i, size: 22, color: tinta), const SizedBox(width: 12), Expanded(child: Text(t, style: s.cuerpo(t: 16, color: tinta)))]));
    Widget ver(IconData i, String t, String nota, String? cual) => Semantics(button: true, selected: visto == cual, child: InkWell(onTap: () => setState(() => cerca = cual), child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: visto == cual ? tinta.withValues(alpha: .07) : null, border: Border(bottom: BorderSide(color: tinta.withValues(alpha: .14)))),
      child: Row(children: [Icon(i, size: 20, color: tinta.withValues(alpha: visto == cual ? 1 : .65)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, style: s.cuerpo(t: 15, peso: visto == cual ? 700 : 500, color: tinta, altura: 1.3)), if (nota.isNotEmpty) Text(nota, style: s.cuerpo(t: 14, color: tinta.withValues(alpha: .75), altura: 1.3))]))]))));
    final angosto = widget.util <= 700;
    final datos = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!angosto || (img.isEmpty && !conMapa && !(e.editando && e.mapas))) ...[_titulo(s), const SizedBox(height: 8)],
      if (d.direccionCompleta.isNotEmpty) dato(Icons.place_outlined, d.direccionCompleta),
      if (b.t('referencia').trim().isNotEmpty) dato(Icons.signpost_outlined, b.t('referencia').trim()),
      if ('${d.web['horario'] ?? ''}'.isNotEmpty) dato(Icons.schedule, '${d.web['horario']}'),
      if ('${d.tienda['telefono'] ?? ''}'.isNotEmpty) dato(Icons.call_outlined, '${d.tienda['telefono']}'),
      const SizedBox(height: 18),
      Wrap(spacing: 10, runSpacing: 10, children: [
        OutlinedButton(onPressed: () => e.ir('url:${enlaceMapa(d)}'), style: OutlinedButton.styleFrom(foregroundColor: tinta), child: const Text('Cómo llegar')),
        TextButton(onPressed: () => e.whatsapp(redactar('ubicacion', {'tienda': d.nombre}, propios: d.mensajes)), style: TextButton.styleFrom(foregroundColor: tinta), child: const Text('Confirmar por WhatsApp')),
      ]),
      if (lugares.isNotEmpty) ...[
        const SizedBox(height: 22), Text('Ver en el mapa', style: s.cuerpo(t: 15, peso: 700, color: tinta)), const SizedBox(height: 6),
        ver(Icons.storefront_outlined, d.nombre, '', null), for (final x in lugares) ver(Icons.place_outlined, x.$1, x.$2, x.$1),
      ],
    ]);
    final foto = img.isEmpty ? null : ClipRRect(borderRadius: s.radio, child: SizedBox(height: conMapa ? alto * .62 : alto, width: double.infinity, child: Image.network(Archivos.url(img), fit: BoxFit.cover, excludeFromSemantics: true, errorBuilder: (_, _, _) => const _SinImagen())));
    final mapa = !conMapa ? (e.editando && e.mapas ? _pendiente(s, tinta) : null) : ClipRRect(borderRadius: s.radio, child: SizedBox(height: alto, child: e.mapas
        ? MapaGoogle(visto == null ? lugar : [visto, if (distrito.isNotEmpty) distrito, 'Perú'].join(', '), titulo: 'Mapa: ${visto ?? d.nombre}', interactivo: !e.editando)
        : MapaDibujado(s.suave, s.fondo, s.primario)));
    if (mapa == null && foto == null) return datos;
    if (angosto) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_titulo(s), const SizedBox(height: 16), mapa ?? foto!, const SizedBox(height: 8), datos, if (mapa != null && foto != null) ...[const SizedBox(height: 22), foto]]);
    return Row(crossAxisAlignment: mapa != null ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
      Expanded(flex: mapa != null ? 5 : 1, child: datos), const SizedBox(width: 36),
      Expanded(flex: mapa != null ? 7 : 1, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [?mapa, if (mapa != null && foto != null) const SizedBox(height: 14), ?foto])),
    ]);
  }

  Widget _pendiente(Estilo s, Color tinta) => Container(alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40), decoration: BoxDecoration(border: Border.all(color: tinta.withValues(alpha: .25)), borderRadius: s.radio),
    child: Text('Marca tu tienda en el mapa y permite mostrarlo para que salga aquí', textAlign: TextAlign.center, style: s.cuerpo(t: 15, color: tinta.withValues(alpha: .7))));

  Widget _titulo(Estilo s) => widget.b.t('titulo').isEmpty ? const SizedBox.shrink() : Semantics(header: true, child: Text(widget.b.t('titulo'), style: s.titulo(widget.b.t('talla', 'M'), color: widget.tinta, disponible: widget.util)));
}

String enlaceRed(String red, String usuario) {
  if (usuario.startsWith('https://')) return usuario;
  final u = Uri.encodeComponent(usuario.replaceAll('@', '').trim());
  return switch (red) { 'instagram' => 'https://www.instagram.com/$u', 'tiktok' => 'https://www.tiktok.com/@$u', _ => 'https://www.facebook.com/$u' };
}

class _SinImagen extends StatelessWidget {
  const _SinImagen({this.mostrar = true});
  final bool mostrar;
  @override
  Widget build(BuildContext context) => Container(color: const Color(0x14808080), alignment: Alignment.center, child: mostrar ? const Icon(Icons.add_photo_alternate_outlined, size: 40, color: Color(0xAA777777)) : null);
}

class _Pregunta extends StatefulWidget {
  const _Pregunta(this.p, this.r, this.tinta);
  final String p, r;
  final Color tinta;
  @override
  State<_Pregunta> createState() => _PreguntaState();
}

class _PreguntaState extends State<_Pregunta> {
  bool abierta = false;
  @override
  Widget build(BuildContext context) {
    final s = EntornoWeb.de(context).estilo;
    return DecoratedBox(decoration: BoxDecoration(border: Border(bottom: BorderSide(color: widget.tinta.withValues(alpha: .18)))), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(button: true, expanded: abierta, child: InkWell(onTap: () => setState(() => abierta = !abierta), child: Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Row(children: [
        Expanded(child: Text(widget.p, style: s.cuerpo(t: 17, peso: 600, color: widget.tinta, altura: 1.3))), AnimatedRotation(turns: abierta ? .125 : 0, duration: const Duration(milliseconds: 160), child: Icon(Icons.add, color: widget.tinta)),
      ])))),
      AnimatedSize(duration: const Duration(milliseconds: 180), alignment: Alignment.topLeft, curve: Curves.easeOut,
        child: abierta ? Padding(padding: const EdgeInsets.only(bottom: 20, right: 40), child: TextoRico(widget.r, estilo: s.cuerpo(color: widget.tinta.withValues(alpha: .85)), enlace: widget.tinta, ir: (a) => tocarAccion(EntornoWeb.de(context), a))) : const SizedBox(width: double.infinity)),
    ]));
  }
}

class PrecioPrenda extends StatelessWidget {
  const PrecioPrenda(this.p, {super.key, required this.tinta, this.t = 16});
  final Prenda p;
  final Color tinta;
  final double t;
  @override
  Widget build(BuildContext context) {
    final s = EntornoWeb.de(context).estilo;
    if (p.precio == null) return const SizedBox.shrink();
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
      Text(soles(p.precioFinal), style: s.cuerpo(t: t, peso: 700, color: tinta, altura: 1.25)),
      if (p.enOferta) Text(soles(p.precio!), semanticsLabel: 'Antes ${soles(p.precio!)}', style: s.cuerpo(t: t * .85, color: tinta.withValues(alpha: .62), altura: 1.25).copyWith(decoration: TextDecoration.lineThrough, decorationColor: tinta.withValues(alpha: .62))),
    ]);
  }
}

class CuadriculaPrendas extends StatelessWidget {
  const CuadriculaPrendas(this.prendas, {super.key, required this.ancho, this.columnas = 4, this.tinta});
  final List<Prenda> prendas;
  final double ancho;
  final int columnas;
  final Color? tinta;
  @override
  Widget build(BuildContext context) {
    final n = ancho < 560 ? math.min(columnas, 2) : (ancho < 900 ? math.min(columnas, 3) : columnas), g = ancho < 560 ? 12.0 : 22.0;
    final w = (ancho - g * (n - 1)) / n;
    return Wrap(spacing: g, runSpacing: g + 10, children: [for (final p in prendas) SizedBox(width: w - .01, child: TarjetaPrenda(p, ancho: w, tinta: tinta))]);
  }
}

/// Ficha pequeña de una prenda. Tocar un color cambia la imagen sin salir de la página.
class TarjetaPrenda extends StatefulWidget {
  const TarjetaPrenda(this.p, {super.key, required this.ancho, this.tinta});
  final Prenda p;
  final double ancho;
  final Color? tinta;
  @override
  State<TarjetaPrenda> createState() => _TarjetaPrendaState();
}

class _TarjetaPrendaState extends State<TarjetaPrenda> {
  String? color;
  bool encima = false;

  /// La segunda foto, la que se ve al apuntar la prenda.
  String? get _otra {
    final p = widget.p, actual = p.foto(color)?.path;
    return p.fotos.where((f) => f.path != actual && (color == null || f.color == null || f.color == color)).firstOrNull?.path;
  }

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, p = widget.p, m = s.tema, tarjeta = m.tarjeta, marco = tarjeta == 'marco' || tarjeta == 'sombra', etiqueta = tarjeta == 'etiqueta', sobreFoto = tarjeta == 'encima';
    final agotada = p.stock == 0, precio = e.datos.conPrecios, centro = m.textoTarjeta == 'centro', mueve = !MediaQuery.disableAnimationsOf(context);
    final base = tarjeta == 'sombra' ? Color.alphaBlend(Colors.white.withValues(alpha: s.fondo.computeLuminance() > .4 ? .7 : .06), s.fondo) : null;
    final tinta = tarjeta == 'sombra' ? s.texto : (widget.tinta ?? s.texto), letra = sobreFoto ? Colors.white : tinta, propia = widget.tinta == null || widget.tinta == s.texto;
    Widget cinta(String t, Color c, double y) => Positioned(left: 0, top: y, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), color: c, child: Text(t, style: s.cuerpo(t: 13, peso: 700, color: sobre(c), altura: 1.2))));
    final otra = m.pasar == 'foto' ? _otra : null;
    Widget imagen = ImagenPrenda(p, color: color, fondo: propia || tarjeta == 'sombra' ? s.suave : Colors.white.withValues(alpha: .92));
    if (m.pasar == 'acercar') imagen = AnimatedScale(scale: encima && mueve ? 1.06 : 1, duration: const Duration(milliseconds: 260), curve: Curves.easeOut, child: imagen);
    if (otra != null) imagen = Stack(fit: StackFit.expand, children: [imagen, AnimatedOpacity(opacity: encima ? 1 : 0, duration: const Duration(milliseconds: 200), child: Image.network(Archivos.url(otra), fit: BoxFit.cover, excludeFromSemantics: true, errorBuilder: (_, _, _) => const SizedBox.shrink()))]);
    final muestras = p.colores.length < 2 ? null : Wrap(spacing: 2, children: [
      for (final c in p.colores.take(6)) Tooltip(message: c.$1, child: Semantics(button: true, label: 'Ver en ${c.$1}', child: InkResponse(radius: 16, onTap: () => setState(() => color = c.$1), child: Padding(padding: const EdgeInsets.all(4), child: Container(width: 18, height: 18,
        decoration: BoxDecoration(color: colorHex(c.$2), shape: BoxShape.circle, border: Border.all(color: (color ?? p.colores.first.$1) == c.$1 ? letra : letra.withValues(alpha: .3), width: (color ?? p.colores.first.$1) == c.$1 ? 2 : 1))))))),
    ]);
    final textos = Column(crossAxisAlignment: centro ? CrossAxisAlignment.center : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(p.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: centro ? TextAlign.center : null, style: s.cuerpo(t: widget.ancho < 180 ? 14.5 : 16, color: letra, peso: 600, altura: 1.25)),
      if (!etiqueta && precio) Padding(padding: const EdgeInsets.only(top: 4), child: PrecioPrenda(p, tinta: letra)),
      if (muestras != null) Padding(padding: const EdgeInsets.only(top: 8), child: muestras),
      if (m.botonTarjeta.trim().isNotEmpty && !agotada) Padding(padding: const EdgeInsets.only(top: 10), child: _botonTarjeta(e, m.botonTarjeta.trim(), letra)),
    ]);
    final foto = AspectRatio(aspectRatio: s.proporcion, child: Stack(fit: StackFit.expand, children: [
      ClipRect(child: Opacity(opacity: agotada ? .5 : 1, child: imagen)),
      if (p.enOferta && !agotada && precio) cinta('${p.descuento} % menos', s.acento, 14),
      if (!agotada && precio) if (e.datos.promoDe(p) case final k?) cinta(k.corta, s.primario, p.enOferta ? 46 : 14),
      if (agotada) cinta('Agotada', s.texto, 14),
      if (etiqueta && precio && p.precio != null) Positioned(right: 10, bottom: 12, child: EtiquetaColgante(soles(p.precioFinal), fondo: s.primario)),
    ]));
    final radio = marco ? BorderRadius.zero : s.radio;
    final Widget cuerpo = sobreFoto
        ? ClipRRect(borderRadius: radio, child: Stack(children: [foto, Positioned(left: 0, right: 0, bottom: 0, child: Container(padding: const EdgeInsets.fromLTRB(12, 34, 12, 12), decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xB8000000), Color(0xDD000000)], stops: [0, .45, 1])), child: textos))]))
        : Column(crossAxisAlignment: centro ? CrossAxisAlignment.center : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [ClipRRect(borderRadius: radio, child: foto), Padding(padding: marco ? const EdgeInsets.all(12) : const EdgeInsets.only(top: 12), child: textos)]);
    Widget w = switch (tarjeta) {
      'marco' => DecoratedBox(decoration: BoxDecoration(border: Border.all(color: tinta.withValues(alpha: .2)), borderRadius: s.radio), child: ClipRRect(borderRadius: s.radio, child: cuerpo)),
      'sombra' => AnimatedContainer(duration: const Duration(milliseconds: 160), clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: base, borderRadius: s.radio, boxShadow: [BoxShadow(color: s.texto.withValues(alpha: encima ? .2 : .11), blurRadius: encima ? 22 : 12, offset: Offset(0, encima ? 8 : 4))]), child: cuerpo),
      _ => cuerpo,
    };
    if (m.pasar == 'levantar') w = AnimatedSlide(offset: Offset(0, encima && mueve ? -.02 : 0), duration: const Duration(milliseconds: 160), curve: Curves.easeOut, child: w);
    return Semantics(container: true, child: MouseRegion(cursor: SystemMouseCursors.click, onEnter: m.pasar == 'nada' ? null : (_) => setState(() => encima = true), onExit: m.pasar == 'nada' ? null : (_) => setState(() => encima = false),
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => e.ir('prenda:${p.id}'), child: SizedBox(width: double.infinity, child: w))));
  }

  Widget _botonTarjeta(EntornoWeb e, String texto, Color letra) {
    final s = e.estilo, borde = s.tema.estiloBoton == 'borde' || s.tema.tarjeta == 'encima', fondo = switch (s.tema.estiloBoton) { _ when borde => null, 'suave' => letra.withValues(alpha: .1), _ => s.primario }, tinta = borde || s.tema.estiloBoton == 'suave' ? letra : sobre(s.primario);
    return Semantics(button: true, label: '$texto, ${widget.p.nombre}', excludeSemantics: true, child: Material(color: fondo ?? Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(s.radioBoton), side: borde ? BorderSide(color: tinta, width: 1.4) : BorderSide.none), clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: () => e.ir('prenda:${widget.p.id}'), child: Container(width: double.infinity, constraints: const BoxConstraints(minHeight: 44), alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), child: Text(texto, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: s.cuerpo(t: 15, peso: 600, color: tinta, altura: 1.2))))));
  }
}

/// Etiqueta de cartón con su ojal, como la que cuelga de la prenda.
class EtiquetaColgante extends StatelessWidget {
  const EtiquetaColgante(this.texto, {super.key, required this.fondo, this.t = 16});
  final String texto;
  final Color fondo;
  final double t;
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _PintorEtiqueta(fondo), child: Padding(padding: EdgeInsets.fromLTRB(t * 1.7, t * .5, t * .8, t * .5),
    child: Text(texto, style: TextStyle(fontFamily: 'Archivo', fontSize: t, fontWeight: FontWeight.w700, color: sobre(fondo), height: 1.2))));
}

class _PintorEtiqueta extends CustomPainter {
  _PintorEtiqueta(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size z) {
    final k = z.height * .36;
    final p = Path()..fillType = PathFillType.evenOdd
      ..moveTo(k, 0)..lineTo(z.width, 0)..lineTo(z.width, z.height)..lineTo(k, z.height)..lineTo(0, z.height - k)..lineTo(0, k)..close()
      ..addOval(Rect.fromCircle(center: Offset(k * 1.15, z.height / 2), radius: z.height * .1));
    canvas.drawPath(p, Paint()..color = c);
  }
  @override
  bool shouldRepaint(_PintorEtiqueta o) => o.c != c;
}

/// Barra de donde cuelgan las prendas. Se arrastra con el dedo o el mouse.
class Colgador extends StatefulWidget {
  const Colgador({super.key, required this.prendas, required this.sangria, required this.tinta, this.alto = 380, this.enPortada = false});
  final List<Prenda> prendas;
  final double sangria, alto;
  final Color tinta;
  final bool enPortada;
  @override
  State<Colgador> createState() => _ColgadorState();
}

class _ColgadorState extends State<Colgador> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  bool lista = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (lista) return;
    lista = true;
    // Una sola vez: las prendas llegan por la barra y se asientan.
    if (EntornoWeb.de(context).editando || MediaQuery.disableAnimationsOf(context)) { a.value = 1; } else { a.forward(); }
  }

  @override
  void dispose() { a.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, alto = widget.alto;
    final barra = widget.enPortada ? alto * .13 : 14.0, w = ((alto - barra - 64) * .74).clamp(120.0, 270.0);
    return SizedBox(height: alto, child: Stack(children: [
      Positioned(left: 0, right: 0, top: barra, child: Container(height: 5, decoration: BoxDecoration(color: widget.tinta.withValues(alpha: .82), borderRadius: BorderRadius.circular(3)))),
      Positioned.fill(top: barra - 3, child: ScrollConfiguration(behavior: const _Arrastre(), child: ListView.separated(
        scrollDirection: Axis.horizontal, padding: EdgeInsets.symmetric(horizontal: math.max(12, widget.sangria)), itemCount: widget.prendas.length, separatorBuilder: (_, _) => SizedBox(width: w * .05),
        itemBuilder: (_, i) {
          final p = widget.prendas[i];
          return AnimatedBuilder(animation: a, builder: (_, h) {
            final t = ((a.value - i * .06) / .7).clamp(0.0, 1.0), k = Curves.easeOutCubic.transform(t);
            return Transform.translate(offset: Offset((1 - k) * 260, 0), child: Transform.rotate(alignment: const Alignment(0, -.96), angle: math.sin(t * math.pi * 4) * (1 - t) * .16, child: h));
          }, child: SizedBox(width: w, child: MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(onTap: () => e.ir('prenda:${p.id}'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: p.fotos.isEmpty ? ImagenPrenda(p, percha: widget.tinta.withValues(alpha: .82)) : FotoColgada(p, percha: widget.tinta.withValues(alpha: .82), esquinas: s.tema.esquinas.clamp(0, 16).toDouble())),
            const SizedBox(height: 6),
            Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: s.cuerpo(t: 14.5, peso: 600, color: widget.tinta, altura: 1.3)),
            if (e.datos.conPrecios && p.precio != null) Padding(padding: EdgeInsets.only(bottom: widget.enPortada ? 18 : 0), child: Text(soles(p.precioFinal), textAlign: TextAlign.center, style: s.cuerpo(t: 14.5, color: widget.tinta.withValues(alpha: .8), altura: 1.3))),
          ])))));
        },
      ))),
    ]));
  }
}

class _Arrastre extends MaterialScrollBehavior {
  const _Arrastre();
  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) => child;
}
