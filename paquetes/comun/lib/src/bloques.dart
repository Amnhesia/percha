/// Cómo se ve cada cuadro.
library;

import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

import 'diseno.dart';
import 'formato.dart';
import 'iconos.dart';
import 'lienzo.dart';
import 'mapa.dart';
import 'mensajes.dart';
import 'modelos.dart';
import 'siluetas.dart';
import 'tema.dart';

CrossAxisAlignment _cruce(String a) => switch (a) { 'centro' => CrossAxisAlignment.center, 'derecha' => CrossAxisAlignment.end, _ => CrossAxisAlignment.start };
TextAlign _texto(String a) => switch (a) { 'centro' => TextAlign.center, 'derecha' => TextAlign.right, _ => TextAlign.left };
WrapAlignment _envoltura(String a) => switch (a) { 'centro' => WrapAlignment.center, 'derecha' => WrapAlignment.end, _ => WrapAlignment.start };

class BloqueVista extends StatelessWidget {
  const BloqueVista(this.b, {super.key, required this.ancho, required this.util, this.altoMinimo});
  final Bloque b;

  /// Ancho del cuadro y ancho del contenido (menor cuando va de borde a borde).
  final double ancho, util;
  final double? altoMinimo;

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo;
    final conFondo = s.fondoDe(b.t('fondo'));
    final tinta = conFondo == null ? s.texto : (b.t('fondo') == 'suave' ? s.texto : sobre(conFondo));
    final propio = const {'portada', 'banner', 'imagen', 'video', 'espacio', 'cinta'}.contains(b.tipo);
    final completo = ancho > util;
    final r = b.t('relleno', conFondo != null && !propio ? 'M' : (completo && b.tipo != 'colgador' ? 'M' : '0'));
    final aire = switch (r) { 'S' => 16.0, 'M' => ancho < 640 ? 24.0 : 32.0, 'L' => ancho < 640 ? 40.0 : 72.0, _ => 0.0 };
    // Con fondo y a lo ancho del contenido, el relleno lateral se descuenta del contenido.
    final lateral = propio || completo ? 0.0 : (conFondo == null ? 0.0 : (aire == 0 ? 0.0 : math.min(aire, 32.0)));
    final dentro = util - lateral * 2;
    Widget c = _Contenido(b, ancho: propio ? ancho : dentro, util: propio ? util : dentro, tinta: tinta, fondo: conFondo);
    if (!propio) {
      c = Padding(padding: EdgeInsets.symmetric(vertical: aire == 0 && completo ? 20 : aire, horizontal: lateral), child: completo && b.tipo != 'colgador' ? Center(child: SizedBox(width: util, child: c)) : c);
    }
    if (altoMinimo != null) c = ConstrainedBox(constraints: BoxConstraints(minHeight: altoMinimo!), child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: SizedBox(width: double.infinity, child: c)));
    c = DefaultTextStyle.merge(style: s.cuerpo(color: tinta), child: IconTheme.merge(data: IconThemeData(color: tinta), child: c));
    if (propio && b.tipo != 'cinta') return completo ? c : ClipRRect(borderRadius: s.radio, child: c);
    if (conFondo == null) return c;
    return DecoratedBox(decoration: BoxDecoration(color: conFondo, borderRadius: completo ? null : s.radio), child: c);
  }
}

class _Contenido extends StatelessWidget {
  const _Contenido(this.b, {required this.ancho, required this.util, required this.tinta, required this.fondo});
  final Bloque b;
  final double ancho, util;
  final Color tinta;
  final Color? fondo;

  Widget _titulo(Estilo s, String t, {String def = 'M', String? alin}) => t.isEmpty
      ? const SizedBox.shrink()
      : Semantics(header: true, child: Text(t, textAlign: _texto(alin ?? b.t('alineacion')), style: s.titulo(b.t('talla', def), color: tinta, disponible: util)));

  Widget _boton(EntornoWeb e, String texto, String accion, {bool principal = true, Color? base}) {
    if (texto.isEmpty) return const SizedBox.shrink();
    final s = e.estilo, sobreColor = base ?? fondo;
    // Sobre un fondo del mismo color primario, el botón se invierte para que se vea.
    final chocan = sobreColor != null && (sobreColor.computeLuminance() - s.primario.computeLuminance()).abs() < .12;
    final f = principal ? (chocan ? sobre(sobreColor) : s.primario) : Colors.transparent;
    void tocar() => accion == 'whatsapp' ? e.whatsapp(redactar('general', {'tienda': e.datos.nombre}, propios: e.datos.mensajes)) : e.ir(accion.isEmpty ? 'catalogo' : accion);
    return principal
        ? FilledButton(onPressed: tocar, style: FilledButton.styleFrom(backgroundColor: f, foregroundColor: sobre(f)), child: Text(texto))
        : OutlinedButton(onPressed: tocar, style: OutlinedButton.styleFrom(foregroundColor: tinta, side: BorderSide(color: tinta.withValues(alpha: .55), width: 1.2)), child: Text(texto));
  }

  Widget _tocable(EntornoWeb e, Widget w) {
    final a = b.t('accion');
    if (a.isEmpty) return w;
    return MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(onTap: () => a == 'whatsapp' ? e.whatsapp(redactar('general', {'tienda': e.datos.nombre}, propios: e.datos.mensajes)) : e.ir(a), child: w));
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
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 700), child: Text(b.t('texto'), textAlign: _texto(al), style: s.cuerpo(t: b.n('tamano', 17).toDouble(), color: tinta, altura: 1.6))));
      case 'imagen':
        final img = SizedBox(height: altoDe(b, ancho), child: b.t('imagen').isEmpty ? _SinImagen(mostrar: e.editando) : _red(b.t('imagen'), fit: b.t('ajuste') == 'contener' ? BoxFit.contain : BoxFit.cover));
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
      default: return const SizedBox.shrink();
    }
  }

  Widget _vacio(EntornoWeb e, String t) => Container(width: double.infinity, alignment: Alignment.center, padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(border: Border.all(color: tinta.withValues(alpha: .25)), borderRadius: e.estilo.radio), child: Text(t, textAlign: TextAlign.center, style: e.estilo.cuerpo(t: 15, color: tinta.withValues(alpha: .7))));

  /// Columnas que se apilan cuando no entran.
  Widget _columnas(int n, double g, List<Widget> hijos) {
    final c = math.max(1, math.min(n, (util / 230).floor())), w = (util - g * (c - 1)) / c;
    return Wrap(spacing: g, runSpacing: g, children: [for (final h in hijos) SizedBox(width: w - .01, child: h)]);
  }

  Widget _portada(EntornoWeb e, String al) {
    final s = e.estilo, img = b.t('imagen'), alto = altoDe(b, ancho, 'L'), colgar = b.si('colgador'), angosto = util < 820;
    final color = img.isNotEmpty ? Colors.white : tinta;
    final ps = colgar ? e.datos.seleccion(b.t('seleccion', 'nuevas'), ids: b.textos('ids'), max: angosto ? 6 : 8) : const <Prenda>[];
    final mitad = colgar && !angosto && ps.isNotEmpty;
    final anchoTexto = mitad ? util * .46 : math.min(util, 860.0);
    final textos = SizedBox(width: anchoTexto, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: _cruce(al), children: [
      if (b.t('titulo').isNotEmpty) Semantics(header: true, child: Text(b.t('titulo'), textAlign: _texto(al), style: s.titulo(b.t('talla', 'XL'), color: color, disponible: anchoTexto * (mitad ? 1.12 : 1)))),
      if (b.t('bajada').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 18), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: Text(b.t('bajada'), textAlign: _texto(al), style: s.cuerpo(t: 18, color: color.withValues(alpha: .88))))),
      if (b.t('boton').isNotEmpty || b.t('boton2').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 26), child: Wrap(spacing: 12, runSpacing: 12, alignment: _envoltura(al), children: [
        _boton(e, b.t('boton'), b.t('accion')), if (b.t('boton2').isNotEmpty) DefaultTextStyle.merge(style: TextStyle(color: color), child: _boton(e, b.t('boton2'), b.t('accion2'), principal: false)),
      ])),
    ]));
    final base = ColoredBox(color: fondo ?? s.suave, child: img.isEmpty ? null : Stack(fit: StackFit.expand, children: [_red(img), ColoredBox(color: Colors.black.withValues(alpha: b.n('oscurecer', 30) / 100))]));
    if (mitad) {
      final lado = (ancho - util) / 2;
      return Stack(children: [
        Positioned.fill(child: base),
        Positioned(left: lado + util * .48, right: 0, top: 0, bottom: 0, child: OverflowBox(minHeight: alto, maxHeight: alto, alignment: Alignment.topCenter, child: Colgador(prendas: ps, sangria: 12, tinta: color, alto: alto, enPortada: true))),
        ConstrainedBox(constraints: BoxConstraints(minHeight: alto), child: Padding(padding: EdgeInsets.fromLTRB(lado, 32, 0, 32), child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: textos))),
      ]);
    }
    final margen = math.max((ancho - util) / 2, ancho > util ? 0.0 : 20.0);
    return Stack(children: [
      Positioned.fill(child: base),
      ConstrainedBox(constraints: BoxConstraints(minHeight: colgar && ps.isNotEmpty ? 0 : alto), child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: EdgeInsets.fromLTRB(margen, 40, margen, 32), child: Align(alignment: al == 'centro' ? Alignment.center : (al == 'derecha' ? Alignment.centerRight : Alignment.centerLeft), heightFactor: 1, child: textos)),
        if (colgar && ps.isNotEmpty) Colgador(prendas: ps, sangria: margen, tinta: color, alto: 300, enPortada: true),
      ])),
    ]);
  }

  Widget _banner(EntornoWeb e, String al) {
    final s = e.estilo, img = b.t('imagen'), color = img.isNotEmpty ? Colors.white : tinta;
    final v = switch (b.t('vertical', 'abajo')) { 'arriba' => MainAxisAlignment.start, 'centro' => MainAxisAlignment.center, _ => MainAxisAlignment.end };
    final m = ancho > util ? math.max((ancho - util) / 2, 18.0) : (ancho < 420 ? 20.0 : 32.0);
    return _tocable(e, ConstrainedBox(constraints: BoxConstraints(minHeight: altoDe(b, ancho)), child: Stack(children: [
      Positioned.fill(child: ColoredBox(color: fondo ?? s.suave, child: img.isEmpty ? null : Stack(fit: StackFit.expand, children: [_red(img), ColoredBox(color: Colors.black.withValues(alpha: b.n('oscurecer', 30) / 100))]))),
      ConstrainedBox(constraints: BoxConstraints(minHeight: altoDe(b, ancho)), child: Padding(padding: EdgeInsets.symmetric(horizontal: m, vertical: 30), child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: v, crossAxisAlignment: _cruce(al), children: [
        SizedBox(width: double.infinity, child: Text(b.t('titulo'), textAlign: _texto(al), style: s.titulo(b.t('talla', 'M'), color: color, disponible: ancho - m * 2))),
        if (b.t('bajada').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(b.t('bajada'), textAlign: _texto(al), style: s.cuerpo(t: 16, color: color.withValues(alpha: .88)))),
        if (b.t('boton').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 18), child: _boton(e, b.t('boton'), b.t('accion'), base: img.isNotEmpty ? const Color(0xFF555555) : null)),
      ]))),
    ])));
  }

  Widget _prenda(EntornoWeb e) {
    final s = e.estilo, p = e.datos.prenda(b.t('prenda_id')) ?? (e.editando ? e.datos.prendas.firstOrNull : null);
    if (p == null) return e.editando ? _vacio(e, 'Escoge la prenda de este cuadro') : const SizedBox.shrink();
    final lado = b.t('forma') == 'lado' && util > 420, alto = altoDe(b, ancho);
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
    final id = RegExp(r'(?:v=|youtu\.be/|shorts/|embed/)([\w-]{11})').firstMatch(b.t('enlace'))?.group(1);
    if (id == null) return e.editando ? SizedBox(height: altoDe(b, ancho), child: _vacio(e, 'Pega el enlace de un video de YouTube')) : const SizedBox.shrink();
    return MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(onTap: () => e.ir('url:https://www.youtube.com/watch?v=$id'), child: SizedBox(height: altoDe(b, ancho), child: Stack(fit: StackFit.expand, children: [
      Image.network('https://img.youtube.com/vi/$id/hqdefault.jpg', fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xFF222222))),
      const ColoredBox(color: Color(0x44000000)),
      const Center(child: Icon(Icons.play_circle_fill, size: 72, color: Colors.white, semanticLabel: 'Ver video')),
      if (b.t('titulo').isNotEmpty) Positioned(left: 20, right: 20, bottom: 18, child: Text(b.t('titulo'), style: e.estilo.titulo('S', color: Colors.white))),
    ]))));
  }
}

/// Dónde estamos: el mapa de Google con la tienda y, si se quiere, lugares cercanos para ubicarse.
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
        child: abierta ? Padding(padding: const EdgeInsets.only(bottom: 20, right: 40), child: Text(widget.r, style: s.cuerpo(color: widget.tinta.withValues(alpha: .85)))) : const SizedBox(width: double.infinity)),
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
  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, p = widget.p, tinta = widget.tinta ?? s.texto, marco = s.tema.tarjeta == 'marco', etiqueta = s.tema.tarjeta == 'etiqueta';
    final agotada = p.stock == 0;
    final cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(borderRadius: marco ? BorderRadius.zero : s.radio, child: AspectRatio(aspectRatio: .82, child: Stack(fit: StackFit.expand, children: [
        Opacity(opacity: agotada ? .5 : 1, child: ImagenPrenda(p, color: color, fondo: tinta == s.texto ? s.suave : Colors.white.withValues(alpha: .92))),
        if (p.enOferta && !agotada && e.datos.conPrecios) Positioned(left: 0, top: 14, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), color: s.acento, child: Text('${p.descuento} % menos', style: s.cuerpo(t: 13, peso: 700, color: sobre(s.acento), altura: 1.2)))),
        if (!agotada && e.datos.conPrecios) if (e.datos.promoDe(p) case final k?) Positioned(left: 0, top: p.enOferta ? 46 : 14, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), color: s.primario, child: Text(k.corta, style: s.cuerpo(t: 13, peso: 700, color: sobre(s.primario), altura: 1.2)))),
        if (agotada) Positioned(left: 0, top: 14, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), color: s.texto, child: Text('Agotada', style: s.cuerpo(t: 13, peso: 600, color: s.fondo, altura: 1.2)))),
        if (etiqueta && e.datos.conPrecios && p.precio != null) Positioned(right: 10, bottom: 12, child: EtiquetaColgante(soles(p.precioFinal), fondo: s.primario)),
      ]))),
      Padding(padding: marco ? const EdgeInsets.all(12) : const EdgeInsets.only(top: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(p.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: s.cuerpo(t: widget.ancho < 180 ? 14.5 : 16, color: tinta, peso: 600, altura: 1.25)),
        if (!etiqueta && e.datos.conPrecios) Padding(padding: const EdgeInsets.only(top: 4), child: PrecioPrenda(p, tinta: tinta)),
        if (p.colores.length > 1) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 2, children: [
          for (final c in p.colores.take(6)) Tooltip(message: c.$1, child: Semantics(button: true, label: 'Ver en ${c.$1}', child: InkResponse(radius: 16, onTap: () => setState(() => color = c.$1), child: Padding(padding: const EdgeInsets.all(4), child: Container(width: 18, height: 18,
            decoration: BoxDecoration(color: colorHex(c.$2), shape: BoxShape.circle, border: Border.all(color: (color ?? p.colores.first.$1) == c.$1 ? tinta : tinta.withValues(alpha: .25), width: (color ?? p.colores.first.$1) == c.$1 ? 2 : 1))))))),
        ])),
      ])),
    ]);
    return Semantics(container: true, child: MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => e.ir('prenda:${p.id}'),
      child: marco ? DecoratedBox(decoration: BoxDecoration(border: Border.all(color: tinta.withValues(alpha: .2)), borderRadius: s.radio), child: ClipRRect(borderRadius: s.radio, child: cuerpo)) : cuerpo)));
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
