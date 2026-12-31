part of 'bloques.dart';

/// Un dibujo que ocupa el lugar de una foto que todavía no existe.
class _Dibujo extends StatelessWidget {
  const _Dibujo(this.silueta, {required this.color});
  final String silueta;
  final Color color;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(painter: PintorPrenda(silueta, color), size: Size.infinite));
}

/// Color del dibujo que se distingue del fondo: el principal, el acento o el texto.
Color tonoDibujo(Estilo s, Color fondo) {
  double k(Color c) { final a = c.computeLuminance() + .05, b = fondo.computeLuminance() + .05; return a > b ? a / b : b / a; }
  final l = [s.primario, s.acento, s.suave, s.texto];
  return l.firstWhere((c) => k(c) >= 1.9, orElse: () => l.reduce((a, b) => k(a) >= k(b) ? a : b));
}

extension _Nuevos on _Contenido {
  Widget _mas(EntornoWeb e, String al) {
    final s = e.estilo;
    switch (b.tipo) {
      case 'botones':
        final l = b.lista('items').where((x) => '${x['texto'] ?? ''}'.trim().isNotEmpty).toList();
        if (l.isEmpty) return e.editando ? _vacio(e, 'Agrega tus botones') : const SizedBox.shrink();
        return Column(crossAxisAlignment: _cruce(al), children: [
          if (b.t('titulo').isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 16), child: _titulo(s, b.t('titulo'), def: 'S')),
          if (b.si('anchos')) for (final x in l) Padding(padding: const EdgeInsets.only(bottom: 10), child: SizedBox(width: math.min(util, 460), child: _unBoton(e, x)))
          else Wrap(spacing: 12, runSpacing: 12, alignment: _envoltura(al), children: [for (final x in l) _unBoton(e, x)]),
        ]);
      case 'carrusel':
        final l = b.lista('items');
        if (l.isEmpty) return e.editando ? _vacio(e, 'Agrega las diapositivas') : const SizedBox.shrink();
        return _Carrusel(b, l, ancho: ancho, util: util, alto: _alto('L'));
      case 'foto_texto': return _fotoTexto(e, al);
      case 'tarjetas': return _tarjetas(e, al);
      case 'pestanas': return _Pestanas(b, util: util, tinta: tinta, titulo: b.t('titulo').isEmpty ? null : _titulo(s, b.t('titulo')), vacio: _vacio(e, 'No hay prendas autorizadas en esta pestaña'));
      case 'cuenta': return _Cuenta(b, util: util, tinta: tinta, titulo: _titulo(s, b.t('titulo'), def: 'L'), boton: _boton(e, b.t('boton'), b.t('accion')), al: al);
      case 'puntos':
        if (b.t('imagen').isEmpty) return e.editando ? SizedBox(height: _alto('L'), child: const _SinImagen()) : const SizedBox.shrink();
        return _Puntos(b, alto: _alto('L'), util: util, foto: _red(b.t('imagen')), tinta: tinta, titulo: b.t('titulo').isEmpty ? null : _titulo(s, b.t('titulo')));
      case 'comparar':
        if (b.t('antes').isEmpty || b.t('despues').isEmpty) return e.editando ? SizedBox(height: _alto(), child: _vacio(e, 'Elige las dos fotos: antes y después')) : const SizedBox.shrink();
        return _Comparar(b, alto: _alto(), antes: _red(b.t('antes')), despues: _red(b.t('despues')));
      case 'cifras':
        final l = b.lista('items').where((x) => '${x['numero'] ?? ''}'.trim().isNotEmpty).toList();
        if (l.isEmpty) return e.editando ? _vacio(e, 'Escribe tus números') : const SizedBox.shrink();
        return Column(crossAxisAlignment: _cruce(al), children: [
          if (b.t('titulo').isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 20), child: _titulo(s, b.t('titulo'))),
          _columnas(l.length.clamp(1, 4), 24, [for (final x in l) Column(crossAxisAlignment: _cruce(al), children: [
            Text('${x['numero']}', textAlign: _texto(al), style: s.titulo('L', color: fondo == null ? s.primario : tinta, disponible: math.max(200, util / l.length.clamp(1, 4) * 1.6))), const SizedBox(height: 6),
            Text('${x['texto'] ?? ''}', textAlign: _texto(al), style: s.cuerpo(t: 15.5, color: tinta.withValues(alpha: .82)))])]),
        ]);
      case 'pasos':
        final l = b.lista('items').where((x) => '${x['titulo'] ?? ''}'.trim().isNotEmpty).toList();
        if (l.isEmpty) return e.editando ? _vacio(e, 'Escribe los pasos') : const SizedBox.shrink();
        final marca = fondo == null || b.t('fondo') == 'suave' ? s.primario : tinta;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (b.t('titulo').isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 22), child: _titulo(s, b.t('titulo'))),
          _columnas(l.length.clamp(1, 4), 26, [for (final (i, x) in l.indexed) Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 46, height: 46, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: marca), child: '${x['icono'] ?? ''}'.isEmpty ? Text('${i + 1}', style: s.cuerpo(t: 18, peso: 700, color: sobre(marca), altura: 1)) : Icon(iconoWeb('${x['icono']}'), color: sobre(marca), size: 23)),
              if (i < l.length - 1 && util >= 230 * l.length.clamp(1, 4)) Expanded(child: Container(height: 2, margin: const EdgeInsets.only(left: 12), color: marca.withValues(alpha: .25))),
            ]),
            const SizedBox(height: 14), Text('${x['titulo']}', style: s.cuerpo(t: 17, peso: 700, color: tinta, altura: 1.3)), const SizedBox(height: 4), Text('${x['texto'] ?? ''}', style: s.cuerpo(t: 15, color: tinta.withValues(alpha: .8))),
          ])]),
        ]);
      case 'marquesina':
        final l = [for (final x in b.t('texto').split('\n')) if (x.trim().isNotEmpty) x.trim()];
        if (l.isEmpty) return e.editando ? _vacio(e, 'Escribe el texto que pasa') : const SizedBox.shrink();
        final letra = s.titulo(b.t('talla', 'S'), color: tinta, familia: b.t('letra')), icono = b.t('icono', 'estrella');
        return _tocable(e, Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Marquesina(texto: l.join('. '), porSegundo: b.n('velocidad', 60).toDouble(), child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final x in l) ...[Padding(padding: const EdgeInsets.symmetric(horizontal: 26), child: Text(x, softWrap: false, style: letra)), Icon(iconoWeb(icono), size: (letra.fontSize ?? 22) * .7, color: tinta.withValues(alpha: .7))],
        ]))));
      case 'marcas':
        final l = b.textos('imagenes');
        if (l.isEmpty) return e.editando ? _vacio(e, 'Sube los logos de las marcas que vendes') : const SizedBox.shrink();
        Widget logo(String x) => SizedBox(width: 120, height: b.n('alto_px', 54).toDouble(), child: Image.network(Archivos.url(x), fit: BoxFit.contain, excludeFromSemantics: true, errorBuilder: (_, _, _) => const SizedBox.shrink()));
        return Column(crossAxisAlignment: _cruce(al), children: [
          if (b.t('titulo').isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 18), child: _titulo(s, b.t('titulo'), def: 'S')),
          Wrap(spacing: 36, runSpacing: 22, alignment: _envoltura(al), crossAxisAlignment: WrapCrossAlignment.center, children: [for (final x in l) b.si('gris') ? Opacity(opacity: .75, child: ColorFiltered(colorFilter: const ColorFilter.matrix([.2126, .7152, .0722, 0, 0, .2126, .7152, .0722, 0, 0, .2126, .7152, .0722, 0, 0, 0, 0, 0, 1, 0]), child: logo(x))) : logo(x)]),
        ]);
      case 'formulario': return _Formulario(b, util: util, tinta: tinta, titulo: _titulo(s, b.t('titulo')), al: al);
      case 'ventana': return _Ventana(b, tinta: s.texto);
      case 'separador': return SizedBox(height: b.n('alto_px', 60).toDouble(), width: double.infinity, child: CustomPaint(painter: _Corte(b.t('forma', 'onda'), fondo ?? s.suave, s.fondoDe(b.t('fondo2')), b.si('voltear'))));
      default: return const SizedBox.shrink();
    }
  }

  Widget _unBoton(EntornoWeb e, Mapa x) => _boton(e, '${x['texto']}', '${x['accion'] ?? ''}', estilo: '${x['estilo'] ?? ''}'.isEmpty ? null : '${x['estilo']}', icono: '${x['icono'] ?? ''}', tamano: b.t('tamano', 'M'));

  Widget _fotoTexto(EntornoWeb e, String al) {
    final s = e.estilo, img = b.t('imagen'), dibujo = b.t('dibujo'), cabe = util >= 640, alto = _alto(), base = s.fondoDe(b.t('fondo_foto')) ?? (fondo == null ? s.suave : tinta.withValues(alpha: .1));
    final Widget foto = ClipRRect(borderRadius: s.radio, child: SizedBox(height: alto, width: double.infinity, child: img.isNotEmpty ? _red(img)
        : dibujo.isEmpty ? _SinImagen(mostrar: e.editando) : ColoredBox(color: base, child: Padding(padding: const EdgeInsets.all(30), child: _Dibujo(dibujo, color: tonoDibujo(s, base.a < 1 ? Color.alphaBlend(base, fondo ?? s.fondo) : base))))));
    final textos = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: _cruce(al), children: [
      _titulo(s, b.t('titulo')), if (b.t('texto').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: _rico(e, b.t('texto'), s.cuerpo(t: 17, color: tinta.withValues(alpha: .88), altura: 1.6), al)),
      if (b.t('boton').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 22), child: _boton(e, b.t('boton'), b.t('accion'))),
    ]);
    if (!cabe) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [foto, const SizedBox(height: 22), textos]);
    final f = Expanded(flex: 6, child: foto), x = Expanded(flex: 5, child: textos);
    return Row(children: b.t('lado', 'izquierda') == 'derecha' ? [x, const SizedBox(width: 44), f] : [f, const SizedBox(width: 44), x]);
  }

  Widget _tarjetas(EntornoWeb e, String al) {
    final s = e.estilo, l = b.lista('items'), estilo = b.t('estilo', 'limpia'), alto = (altoPx[b.t('alto', 'S')] ?? 220.0);
    if (l.isEmpty) return e.editando ? _vacio(e, 'Agrega tus tarjetas') : const SizedBox.shrink();
    Widget una(Mapa x) {
      final img = '${x['imagen'] ?? ''}', dibujo = '${x['dibujo'] ?? ''}', a = '${x['accion'] ?? ''}', encima = estilo == 'encima', base = s.fondoDe('${x['fondo'] ?? ''}') ?? (fondo == null ? s.suave : Color.alphaBlend(tinta.withValues(alpha: .12), fondo!));
      final letra = encima ? (img.isNotEmpty ? Colors.white : sobre(base)) : tinta;
      final foto = SizedBox(height: alto, width: double.infinity, child: img.isNotEmpty ? _red(img) : dibujo.isNotEmpty ? ColoredBox(color: base, child: Padding(padding: EdgeInsets.fromLTRB(22, 22, 22, encima ? ('${x['texto'] ?? ''}'.isEmpty ? 66 : 92) : 22), child: _Dibujo(dibujo, color: tonoDibujo(s, base)))) : ColoredBox(color: base, child: _SinImagen(mostrar: e.editando)));
      final textos = Column(crossAxisAlignment: _cruce(al), mainAxisSize: MainAxisSize.min, children: [
        if ('${x['titulo'] ?? ''}'.isNotEmpty) Text('${x['titulo']}', textAlign: _texto(al), style: s.titulo('S', color: letra, disponible: 260)),
        if ('${x['texto'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${x['texto']}', textAlign: _texto(al), style: s.cuerpo(t: 15.5, color: letra.withValues(alpha: .82)))),
        if ('${x['boton'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: _boton(e, '${x['boton']}', a, principal: false, tamano: 'S', tintaPropia: letra)),
      ]);
      final Widget w = encima
          ? ClipRRect(borderRadius: s.radio, child: Stack(children: [foto, if (img.isNotEmpty) const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xC8000000)])))), Positioned(left: 18, right: 18, bottom: 16, child: textos)]))
          : estilo == 'caja'
          ? Container(clipBehavior: Clip.antiAlias, decoration: BoxDecoration(borderRadius: s.radio, border: Border.all(color: tinta.withValues(alpha: .2))), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [foto, Padding(padding: const EdgeInsets.all(18), child: textos)]))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [ClipRRect(borderRadius: s.radio, child: foto), const SizedBox(height: 14), textos]);
      return _Encima(activa: a.isNotEmpty, alTocar: a.isEmpty ? null : () => tocarAccion(e, a), etiqueta: '${x['titulo'] ?? ''}', child: w);
    }
    final n = b.n('columnas', 3), g = util < 640 ? 14.0 : 24.0, c = util < 560 ? (b.si('de_a_dos') ? 2 : 1) : math.min(n, math.max(2, (util / 210).floor())), w = (util - g * (c - 1)) / c;
    return Column(crossAxisAlignment: _cruce(al), children: [
      if (b.t('titulo').isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 20), child: _titulo(s, b.t('titulo'))),
      Wrap(spacing: g, runSpacing: g + 6, children: [for (final x in l) SizedBox(width: w - .01, child: una(x))]),
    ]);
  }
}

/// Reacciona al apuntarlo, según lo que eligió la tienda para sus prendas.
class _Encima extends StatefulWidget {
  const _Encima({required this.child, required this.activa, required this.alTocar, required this.etiqueta});
  final Widget child;
  final bool activa;
  final VoidCallback? alTocar;
  final String etiqueta;
  @override
  State<_Encima> createState() => _EncimaState();
}

class _EncimaState extends State<_Encima> {
  bool encima = false;
  @override
  Widget build(BuildContext context) {
    if (!widget.activa) return widget.child;
    final mueve = EntornoWeb.de(context).estilo.tema.pasar != 'nada' && !MediaQuery.disableAnimationsOf(context);
    return Semantics(button: true, label: widget.etiqueta, child: MouseRegion(cursor: SystemMouseCursors.click, onEnter: (_) => setState(() => encima = true), onExit: (_) => setState(() => encima = false),
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.alTocar, child: AnimatedSlide(duration: const Duration(milliseconds: 160), offset: Offset(0, encima && mueve ? -.015 : 0), child: widget.child))));
  }
}

class _Carrusel extends StatefulWidget {
  const _Carrusel(this.b, this.items, {required this.ancho, required this.util, required this.alto});
  final Bloque b;
  final List<Mapa> items;
  final double ancho, util, alto;
  @override
  State<_Carrusel> createState() => _CarruselState();
}

class _CarruselState extends State<_Carrusel> {
  int i = 0;
  Timer? reloj;
  bool encima = false;
  double corre = 0;

  @override
  void didChangeDependencies() { super.didChangeDependencies(); _andar(); }
  @override
  void didUpdateWidget(_Carrusel o) { super.didUpdateWidget(o); if (i >= widget.items.length) i = 0; if (o.b.n('segundos', 6) != widget.b.n('segundos', 6)) _andar(); }
  @override
  void dispose() { reloj?.cancel(); super.dispose(); }

  void _andar() {
    reloj?.cancel();
    final s = widget.b.n('segundos', 6);
    if (s <= 0 || widget.items.length < 2 || EntornoWeb.de(context).editando || MediaQuery.disableAnimationsOf(context)) return;
    reloj = Timer.periodic(Duration(seconds: s), (_) { if (mounted && !encima) setState(() => i = (i + 1) % widget.items.length); });
  }

  void _ir(int n) { setState(() => i = (n + widget.items.length) % widget.items.length); _andar(); }

  Widget _lamina(int n, Mapa x) {
    final b = widget.b;
    final p = <String, dynamic>{'vertical': 'centro', 'talla': b.t('talla', 'L'), 'alineacion': b.t('alineacion', 'izquierda'), 'alto': b.t('alto', 'L'), 'oscurecer': b.n('oscurecer', 30), 'letra': b.t('letra'), ...x};
    if ('${x['fondo'] ?? ''}'.isEmpty) p['fondo'] = b.t('fondo', 'suave');
    if (widget.ancho > widget.util) p['completo'] = true;
    if (widget.items.length > 1) p['aire_abajo'] = 40;
    final vista = BloqueVista(Bloque(id: '${b.id}$n', tipo: 'banner', p: p), ancho: widget.ancho, util: widget.util, alto: widget.alto);
    return ExcludeSemantics(excluding: n != i, child: IgnorePointer(ignoring: n != i, child: ExcludeFocus(excluding: n != i,
      child: AnimatedOpacity(opacity: n == i ? 1 : 0, duration: const Duration(milliseconds: 420), curve: Curves.easeInOut, child: vista))));
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.items, s = EntornoWeb.de(context).estilo, varias = l.length > 1;
    Widget flecha(IconData ic, String t, int d) => IconButton(tooltip: t, onPressed: () => _ir(i + d), visualDensity: VisualDensity.compact, icon: Icon(ic, size: 24, color: s.texto));
    Widget punto(int n) => Semantics(button: true, selected: n == i, label: 'Ver ${n + 1} de ${l.length}', child: InkResponse(radius: 14, onTap: () => _ir(n), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 9),
      child: AnimatedContainer(duration: const Duration(milliseconds: 200), width: n == i ? 22 : 8, height: 8, decoration: BoxDecoration(color: s.texto.withValues(alpha: n == i ? 1 : .35), borderRadius: BorderRadius.circular(4))))));
    // Todas ocupan el alto de la más alta: la página no salta al cambiar.
    final laminas = Stack(children: [for (final (n, x) in l.indexed) _lamina(n, x)]);
    return MouseRegion(onEnter: (_) => encima = true, onExit: (_) => encima = false, child: GestureDetector(
      onHorizontalDragStart: varias ? (_) => corre = 0 : null, onHorizontalDragUpdate: varias ? (d) => corre += d.delta.dx : null,
      onHorizontalDragEnd: varias ? (d) { if (corre.abs() > 40) _ir(i + (corre < 0 ? 1 : -1)); } : null,
      child: Stack(alignment: Alignment.center, children: [
        laminas,
        if (varias) Positioned(bottom: 12, child: Container(padding: const EdgeInsets.symmetric(horizontal: 4), decoration: BoxDecoration(color: s.fondo.withValues(alpha: .88), borderRadius: BorderRadius.circular(24)), child: Row(mainAxisSize: MainAxisSize.min, children: [
          flecha(Icons.chevron_left, 'Anterior', -1), for (var n = 0; n < l.length; n++) punto(n), flecha(Icons.chevron_right, 'Siguiente', 1)]))),
      ])));
  }
}

class _Pestanas extends StatefulWidget {
  const _Pestanas(this.b, {required this.util, required this.tinta, required this.titulo, required this.vacio});
  final Bloque b;
  final double util;
  final Color tinta;
  final Widget? titulo;
  final Widget vacio;
  @override
  State<_Pestanas> createState() => _PestanasState();
}

class _PestanasState extends State<_Pestanas> {
  int i = 0;
  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, b = widget.b, l = b.lista('items'), al = b.t('alineacion', 'izquierda');
    final con = [for (final x in l) (texto: '${x['titulo'] ?? ''}'.trim().isEmpty ? 'Prendas' : '${x['titulo']}', prendas: e.datos.seleccion('${x['seleccion'] ?? 'nuevas'}', max: b.n('cantidad', 8)))];
    final ver = e.editando ? con : con.where((x) => x.prendas.isNotEmpty).toList();
    if (ver.isEmpty) return e.editando ? widget.vacio : const SizedBox.shrink();
    final n = i.clamp(0, ver.length - 1);
    return Column(crossAxisAlignment: _cruce(al), children: [
      ?widget.titulo, if (widget.titulo != null) const SizedBox(height: 16),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [for (final (k, x) in ver.indexed) Semantics(button: true, selected: k == n, child: InkWell(onTap: () => setState(() => i = k), child: Container(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 3, color: k == n ? widget.tinta : widget.tinta.withValues(alpha: .16)))), child: Text(x.texto, style: s.cuerpo(t: 16, peso: k == n ? 700 : 500, altura: 1.2, color: widget.tinta)))))])),
      const SizedBox(height: 22),
      AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: KeyedSubtree(key: ValueKey(n), child: ver[n].prendas.isEmpty ? widget.vacio : CuadriculaPrendas(ver[n].prendas, ancho: widget.util, columnas: b.n('columnas', 4), tinta: widget.tinta))),
    ]);
  }
}

/// El momento en que termina una cuenta regresiva, en hora de Lima.
DateTime? finDeCuenta(String hasta) { final f = DateTime.tryParse(hasta.length == 16 ? '$hasta:00-05:00' : hasta); return f?.toUtc(); }

class _Cuenta extends StatefulWidget {
  const _Cuenta(this.b, {required this.util, required this.tinta, required this.titulo, required this.boton, required this.al});
  final Bloque b;
  final double util;
  final Color tinta;
  final Widget titulo, boton;
  final String al;
  @override
  State<_Cuenta> createState() => _CuentaState();
}

class _CuentaState extends State<_Cuenta> {
  Timer? reloj;
  @override
  void initState() { super.initState(); reloj = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() {}); }); }
  @override
  void dispose() { reloj?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, b = widget.b, al = widget.al, fin = finDeCuenta(b.t('hasta')), falta = fin?.difference(DateTime.now().toUtc()) ?? (e.editando ? const Duration(days: 7, hours: 12) : Duration.zero), acabo = fin == null ? !e.editando : falta.isNegative;
    if (acabo && !e.editando && (fin == null || b.t('final').isEmpty)) return const SizedBox.shrink();
    final partes = [('días', falta.inDays), ('horas', falta.inHours % 24), ('min', falta.inMinutes % 60), ('seg', falta.inSeconds % 60)];
    final chico = widget.util < 520, caja = widget.tinta.withValues(alpha: .09);
    final Widget cuenta = acabo
        ? Text(b.t('final').isEmpty ? 'Ya terminó: en tu web este cuadro no se ve' : b.t('final'), textAlign: _texto(al), style: s.cuerpo(t: 18, peso: 600, color: widget.tinta))
        : Semantics(label: 'Faltan ${falta.inDays} días y ${falta.inHours % 24} horas', excludeSemantics: true, child: Row(mainAxisSize: MainAxisSize.min, children: [for (final (i, (n, v)) in partes.indexed) Container(width: chico ? 66 : 92, margin: EdgeInsets.only(right: i < 3 ? 8 : 0), padding: const EdgeInsets.symmetric(vertical: 12), decoration: BoxDecoration(color: caja, borderRadius: BorderRadius.circular(s.tema.esquinas.clamp(0, 14))),
            child: Column(children: [Text('$v'.padLeft(2, '0'), style: s.titulo('M', color: widget.tinta).copyWith(fontSize: chico ? 26 : 38, fontFeatures: const [FontFeature.tabularFigures()])), Text(n, style: s.cuerpo(t: 13, color: widget.tinta.withValues(alpha: .8), altura: 1.3))]))]));
    final textos = Column(crossAxisAlignment: _cruce(al), mainAxisSize: MainAxisSize.min, children: [widget.titulo, if (b.t('bajada').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(b.t('bajada'), textAlign: _texto(al), style: s.cuerpo(t: 17, color: widget.tinta.withValues(alpha: .85))))]);
    return Column(crossAxisAlignment: _cruce(al), children: [textos, const SizedBox(height: 20), FittedBox(fit: BoxFit.scaleDown, child: cuenta), if (fin == null && e.editando) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Es un ejemplo: elige la fecha. Hasta entonces no se ve en tu web.', textAlign: _texto(al), style: s.cuerpo(t: 14, color: widget.tinta.withValues(alpha: .85)))), if (b.t('boton').isNotEmpty && !acabo) Padding(padding: const EdgeInsets.only(top: 22), child: widget.boton)]);
  }
}

/// Averigua la proporción de una foto (ancho entre alto) para mostrarla completa, sin recortes.
class FotoMedida extends StatefulWidget {
  const FotoMedida(this.ruta, {super.key, required this.construir});
  final String ruta;
  final Widget Function(BuildContext context, double proporcion) construir;
  @override
  State<FotoMedida> createState() => _FotoMedidaState();
}

class _FotoMedidaState extends State<FotoMedida> {
  double proporcion = .8;
  ImageStream? flujo;
  late final oyente = ImageStreamListener((i, _) { final p = i.image.width / i.image.height; i.dispose(); if (mounted && p != proporcion) setState(() => proporcion = p.clamp(.3, 3.5)); }, onError: (_, _) {});
  void _leer() { flujo?.removeListener(oyente); flujo = widget.ruta.isEmpty ? null : (NetworkImage(Archivos.url(widget.ruta)).resolve(ImageConfiguration.empty)..addListener(oyente)); }
  @override
  void initState() { super.initState(); _leer(); }
  @override
  void didUpdateWidget(FotoMedida o) { super.didUpdateWidget(o); if (o.ruta != widget.ruta) _leer(); }
  @override
  void dispose() { flujo?.removeListener(oyente); super.dispose(); }
  @override
  Widget build(BuildContext context) => widget.construir(context, proporcion);
}

/// Una foto con puntos que se tocan para ver cada prenda. La foto va completa, para que los puntos caigan siempre en su sitio.
class _Puntos extends StatefulWidget {
  const _Puntos(this.b, {required this.alto, required this.util, required this.foto, required this.tinta, this.titulo});
  final Bloque b;
  final double alto, util;
  final Widget foto;
  final Color tinta;
  final Widget? titulo;
  @override
  State<_Puntos> createState() => _PuntosState();
}

class _PuntosState extends State<_Puntos> {
  int? elegido;

  Widget _ficha(EntornoWeb e, int i, Prenda p) {
    final s = e.estilo, si = elegido == i;
    return Material(color: s.fondo, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(s.tema.esquinas.clamp(0, 18)), side: BorderSide(color: si ? s.primario : s.linea, width: si ? 2 : 1)), clipBehavior: Clip.antiAlias, child: InkWell(onTap: () => e.ir('prenda:${p.id}'), onHover: (v) { if (v) setState(() => elegido = i); }, child: Row(children: [
      SizedBox(width: 78, height: 92, child: ImagenPrenda(p, fondo: s.suave)), const SizedBox(width: 14),
      Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(p.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: s.cuerpo(t: 16, peso: 700, altura: 1.25)), if (e.datos.conPrecios) PrecioPrenda(p, tinta: s.texto)]))),
      Padding(padding: const EdgeInsets.all(12), child: Icon(Icons.chevron_right, color: s.texto)),
    ])));
  }

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, alLado = widget.util >= 820;
    final l = [for (final x in widget.b.lista('items')) if (e.datos.prenda('${x['prenda_id']}') case final p?) (p, decimal(x['x'] ?? 50).clamp(2, 98) / 100, decimal(x['y'] ?? 50).clamp(2, 98) / 100)];
    final foto = FotoMedida(widget.b.t('imagen'), construir: (_, r) => ConstrainedBox(constraints: BoxConstraints(maxHeight: alLado ? widget.alto * 1.25 : 720), child: AspectRatio(aspectRatio: r, child: ClipRRect(borderRadius: s.radio, child: LayoutBuilder(builder: (_, m) => Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(child: widget.foto),
      for (final (i, (p, x, y)) in l.indexed) Positioned(left: m.maxWidth * x - 22, top: m.maxHeight * y - 22, width: 44, height: 44, child: Semantics(button: true, selected: elegido == i, label: 'Ver ${p.nombre}', child: InkResponse(onTap: () => setState(() => elegido = elegido == i ? null : i), child: Center(child: AnimatedContainer(duration: const Duration(milliseconds: 160),
        width: elegido == i ? 34 : 26, height: elegido == i ? 34 : 26, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: s.primario, width: 7), boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8)])))))),
    ]))))));
    final fichas = [for (final (i, (p, _, _)) in l.indexed) if (alLado || elegido == i) Padding(padding: const EdgeInsets.only(bottom: 12), child: _ficha(e, i, p))];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (widget.titulo != null) Padding(padding: const EdgeInsets.only(bottom: 18), child: widget.titulo!),
      if (alLado) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Flexible(flex: 6, child: foto), const SizedBox(width: 28), Expanded(flex: 4, child: Column(children: fichas))])
      else ...[Center(child: foto), const SizedBox(height: 12), if (fichas.isEmpty && l.isNotEmpty) Text('Toca un punto para ver la prenda.', style: s.cuerpo(t: 15, color: widget.tinta.withValues(alpha: .8))), ...fichas],
      if (l.isEmpty && e.editando) Padding(padding: const EdgeInsets.only(top: 12), child: Text('Marca tus prendas sobre la foto', style: s.cuerpo(color: widget.tinta))),
    ]);
  }
}

/// Dos fotos y una línea que se arrastra entre ellas.
class _Comparar extends StatefulWidget {
  const _Comparar(this.b, {required this.alto, required this.antes, required this.despues});
  final Bloque b;
  final double alto;
  final Widget antes, despues;
  @override
  State<_Comparar> createState() => _CompararState();
}

class _CompararState extends State<_Comparar> {
  double x = .5;
  @override
  Widget build(BuildContext context) {
    final s = EntornoWeb.de(context).estilo;
    Widget nota(String t) => Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: s.fondo.withValues(alpha: .9), borderRadius: BorderRadius.circular(6)), child: Text(t, style: s.cuerpo(t: 14, peso: 600, altura: 1.2)));
    return SizedBox(height: widget.alto, child: LayoutBuilder(builder: (_, m) {
      final w = m.maxWidth;
      void mover(double dx) => setState(() => x = (dx / w).clamp(.02, .98));
      return Semantics(slider: true, label: 'Comparar antes y después', value: '${(x * 100).round()} %', onIncrease: () => mover((x + .1) * w), onDecrease: () => mover((x - .1) * w), child: GestureDetector(
        onHorizontalDragUpdate: (d) => mover(d.localPosition.dx), onTapDown: (d) => mover(d.localPosition.dx),
        child: Stack(children: [
          Positioned.fill(child: widget.despues), Positioned.fill(child: ClipRect(clipper: _Hasta(x), child: widget.antes)),
          if (b('texto_antes').isNotEmpty) Positioned(left: 12, top: 12, child: nota(b('texto_antes'))), if (b('texto_despues').isNotEmpty) Positioned(right: 12, top: 12, child: nota(b('texto_despues'))),
          Positioned(left: w * x - 1.5, top: 0, bottom: 0, width: 3, child: const ColoredBox(color: Colors.white)),
          Positioned(left: w * x - 23, top: widget.alto / 2 - 23, width: 46, height: 46, child: MouseRegion(cursor: SystemMouseCursors.resizeLeftRight, child: DecoratedBox(decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x55000000), blurRadius: 8)]), child: Icon(Icons.swap_horiz, color: s.primario.computeLuminance() > .6 ? Colors.black87 : s.primario)))),
        ])));
    }));
  }

  String b(String k) => widget.b.t(k, k == 'texto_antes' ? 'Antes' : 'Después');
}

class _Hasta extends CustomClipper<Rect> {
  const _Hasta(this.x);
  final double x;
  @override
  Rect getClip(Size s) => Rect.fromLTWH(0, 0, s.width * x, s.height);
  @override
  bool shouldReclip(_Hasta o) => o.x != x;
}

/// Pregunta lo que la tienda quiera y arma con eso un mensaje de WhatsApp. No guarda nada.
class _Formulario extends StatefulWidget {
  const _Formulario(this.b, {required this.util, required this.tinta, required this.titulo, required this.al});
  final Bloque b;
  final double util;
  final Color tinta;
  final Widget titulo;
  final String al;
  @override
  State<_Formulario> createState() => _FormularioState();
}

class _FormularioState extends State<_Formulario> {
  final campos = <int, TextEditingController>{};
  String? falta;
  @override
  void dispose() { for (final c in campos.values) { c.dispose(); } super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, b = widget.b, l = b.lista('items').where((x) => '${x['nombre'] ?? ''}'.trim().isNotEmpty).toList();
    void enviar() {
      final vacio = [for (final (i, x) in l.indexed) if (x['obligatorio'] == true && (campos[i]?.text.trim() ?? '').isEmpty) '${x['nombre']}'].firstOrNull;
      if (vacio != null) { setState(() => falta = vacio); return; }
      setState(() => falta = null);
      final inicio = b.t('mensaje').trim().isEmpty ? 'Hola, ${e.datos.nombre}. Les escribo desde su web:' : b.t('mensaje').trim();
      e.whatsapp([inicio, for (final (i, x) in l.indexed) if ((campos[i]?.text.trim() ?? '').isNotEmpty) '*${x['nombre']}:* ${campos[i]!.text.trim()}'].join('\n'));
    }
    final claro = s.fondo.computeLuminance() > .3;
    final cajas = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, x) in l.indexed) Padding(padding: const EdgeInsets.only(bottom: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${x['nombre']}', style: s.cuerpo(t: 15, peso: 600, color: widget.tinta, altura: 1.3)), const SizedBox(height: 6),
        TextField(controller: campos.putIfAbsent(i, TextEditingController.new), maxLines: x['largo'] == true ? 4 : 1, maxLength: x['largo'] == true ? 600 : 120, readOnly: e.editando, style: s.cuerpo(t: 16, altura: 1.35), onChanged: (_) { if (falta != null) setState(() => falta = null); },
          decoration: InputDecoration(filled: true, fillColor: claro ? Color.lerp(s.fondo, Colors.white, .5) : s.suave, counterText: '', errorText: falta == '${x['nombre']}' ? 'Completa este dato' : null, hintText: '${x['ayuda'] ?? ''}'.isEmpty ? null : '${x['ayuda']}')),
      ])),
      if (l.isEmpty) Text('Agrega lo que quieres preguntar', style: s.cuerpo(color: widget.tinta)),
      Align(alignment: Alignment.centerLeft, child: FilledButton.icon(onPressed: enviar, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0B7A5B), foregroundColor: Colors.white), icon: const IconoWhatsapp(t: 20), label: Text(b.t('boton', 'Enviar por WhatsApp')))),
    ]);
    final textos = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [widget.titulo, if (b.t('texto').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(b.t('texto'), style: s.cuerpo(t: 17, color: widget.tinta.withValues(alpha: .85))))]);
    return widget.util >= 760 ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 4, child: textos), const SizedBox(width: 48), Expanded(flex: 5, child: cajas)]) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [textos, const SizedBox(height: 22), cajas]);
  }
}

/// Ventana que sale sola con un anuncio. En el editor se ve su contenido, para poder cambiarlo.
class _Ventana extends StatefulWidget {
  const _Ventana(this.b, {required this.tinta});
  final Bloque b;
  final Color tinta;
  @override
  State<_Ventana> createState() => _VentanaState();
}

class _VentanaState extends State<_Ventana> {
  Timer? espera;
  bool lista = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final e = EntornoWeb.de(context);
    if (lista || e.editando) return;
    lista = true;
    espera = Timer(Duration(seconds: widget.b.n('segundos', 4)), () async {
      if (!mounted || !(await (e.toca?.call(widget.b.id, widget.b.t('cada', 'visita')) ?? Future.value(true))) || !mounted) return;
      if (ModalRoute.of(context)?.isCurrent == false) return;       // hay otra ventana abierta: no se encima
      final e2 = EntornoWeb.de(context), tema = Theme.of(context);
      await showDialog<void>(context: context, builder: (c) => Theme(data: tema, child: EntornoWeb(datos: e2.datos, diseno: e2.diseno, estilo: e2.estilo, ir: (a) { Navigator.of(c).pop(); e2.ir(a); }, whatsapp: (t) { Navigator.of(c).pop(); e2.whatsapp(t); },
        child: Dialog(backgroundColor: e2.estilo.fondo, clipBehavior: Clip.antiAlias, insetPadding: const EdgeInsets.all(20), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(e2.estilo.tema.esquinas.clamp(0, 28))), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Stack(children: [
          SingleChildScrollView(child: _CuerpoVentana(widget.b)),
          Positioned(right: 6, top: 6, child: IconButton(tooltip: 'Cerrar', style: IconButton.styleFrom(backgroundColor: e2.estilo.fondo.withValues(alpha: .9), foregroundColor: e2.estilo.texto), onPressed: () => Navigator.of(c).pop(), icon: const Icon(Icons.close))),
        ]))))));
    });
  }

  @override
  void dispose() { espera?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, b = widget.b;
    if (!e.editando) return const SizedBox.shrink();
    return Container(width: double.infinity, padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: s.texto.withValues(alpha: .1), borderRadius: s.radio), child: Column(children: [
      Text('Ventana que sale sola a los ${b.n('segundos', 4)} segundos', textAlign: TextAlign.center, style: s.cuerpo(t: 14, peso: 600)), const SizedBox(height: 12),
      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Material(color: s.fondo, elevation: 4, borderRadius: BorderRadius.circular(s.tema.esquinas.clamp(0, 28)), clipBehavior: Clip.antiAlias, child: _CuerpoVentana(b))),
    ]));
  }
}

class _CuerpoVentana extends StatelessWidget {
  const _CuerpoVentana(this.b);
  final Bloque b;
  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, base = s.fondoDe(b.t('fondo')) ?? s.fondo, tinta = b.t('fondo').isEmpty || b.t('fondo') == 'suave' ? s.texto : sobre(base);
    final c = _Contenido(b, ancho: 400, util: 340, tinta: tinta, fondo: b.t('fondo').isEmpty ? null : base);
    return ColoredBox(color: base, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (b.t('imagen').isNotEmpty) SizedBox(height: 210, child: c._red(b.t('imagen')))
      else if (b.t('dibujo').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 28), child: SizedBox(height: 130, child: _Dibujo(b.t('dibujo'), color: tonoDibujo(s, base)))),
      Padding(padding: const EdgeInsets.fromLTRB(28, 26, 28, 28), child: Column(children: [
        if (b.t('titulo').isNotEmpty) Text(b.t('titulo'), textAlign: TextAlign.center, style: s.titulo('M', color: tinta, disponible: 320)),
        if (b.t('texto').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(b.t('texto'), textAlign: TextAlign.center, style: s.cuerpo(t: 16, color: tinta.withValues(alpha: .86)))),
        if (b.t('boton').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 20), child: c._boton(e, b.t('boton'), b.t('accion'))),
      ])),
    ]));
  }
}

/// Borde con forma entre dos partes de la página.
class _Corte extends CustomPainter {
  const _Corte(this.forma, this.color, this.detras, this.voltear);
  final String forma;
  final Color color;
  final Color? detras;
  final bool voltear;
  @override
  void paint(Canvas canvas, Size z) {
    if (detras != null) canvas.drawRect(Offset.zero & z, Paint()..color = detras!);
    if (voltear) canvas..translate(0, z.height)..scale(1, -1);
    final w = z.width, h = z.height, p = Path()..moveTo(0, h);
    switch (forma) {
      case 'arco': p..lineTo(0, h * .75)..quadraticBezierTo(w / 2, -h * .7, w, h * .75);
      case 'diagonal': p..lineTo(0, h)..lineTo(w, 0);
      case 'zigzag':
        final n = math.max(4, (w / 46).round()), k = w / n;
        p.lineTo(0, h * .7);
        for (var i = 0; i < n; i++) { p..lineTo(k * (i + .5), h * .15)..lineTo(k * (i + 1), h * .7); }
      case 'festones':
        final n = math.max(4, (w / 62).round()), k = w / n;
        p.lineTo(0, h * .6);
        for (var i = 0; i < n; i++) { p.arcToPoint(Offset(k * (i + 1), h * .6), radius: Radius.elliptical(k / 2, math.min(h * .55, k / 2))); }
      default:
        p..lineTo(0, h * .55)..cubicTo(w * .22, h * .05, w * .33, h * .05, w * .5, h * .5)..cubicTo(w * .67, h * .95, w * .8, h * .95, w, h * .4);
    }
    canvas.drawPath(p..lineTo(w, h + 1)..lineTo(0, h + 1)..close(), Paint()..color = color);
  }
  @override
  bool shouldRepaint(_Corte o) => o.forma != forma || o.color != color || o.detras != detras || o.voltear != voltear;
}

/// Un video con su portada: se carga recién al tocarlo, para que la página abra rápido.
class CuadroVideo extends StatefulWidget {
  const CuadroVideo({super.key, this.enlace, this.archivo = '', this.portada = '', this.titulo = '', this.solo = false, this.quieto = false, required this.estilo});
  final VideoEnlace? enlace;
  final String archivo, portada, titulo;

  /// [solo]: arranca sin sonido y se repite. [quieto]: en el editor no se reproduce.
  final bool solo, quieto;
  final Estilo estilo;
  @override
  State<CuadroVideo> createState() => _CuadroVideoState();
}

class _CuadroVideoState extends State<CuadroVideo> {
  bool viendo = false;
  @override
  void didUpdateWidget(CuadroVideo o) { super.didUpdateWidget(o); if (o.enlace?.insertado != widget.enlace?.insertado || o.archivo != widget.archivo) viendo = false; }
  @override
  Widget build(BuildContext context) {
    final w = widget, s = w.estilo, v = w.enlace, nombre = w.titulo.isEmpty ? 'Video${v == null ? '' : ' de ${v.red}'}' : w.titulo;
    if (!w.quieto && w.archivo.isNotEmpty && w.solo) return VideoPropio(w.archivo, solo: true, portada: w.portada, titulo: nombre);
    if (viendo && !w.quieto) return w.archivo.isNotEmpty ? VideoPropio(w.archivo, arrancar: true, contener: true, portada: w.portada, titulo: nombre) : MarcoVideo(v!.insertado, titulo: nombre);
    final foto = w.portada.isNotEmpty ? Archivos.url(w.portada) : v?.miniatura;
    return Semantics(button: true, label: 'Ver $nombre', excludeSemantics: true, child: MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(onTap: () => setState(() => viendo = true), child: Stack(fit: StackFit.expand, children: [
      if (foto == null) DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(s.primario, Colors.black, .35)!, Color.lerp(s.primario, Colors.black, .7)!])))
      else Image.network(foto, fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xFF222222))),
      const ColoredBox(color: Color(0x44000000)),
      Center(child: Container(width: 74, height: 74, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: const Icon(Icons.play_arrow_rounded, size: 44, color: Color(0xFF16211E)))),
      if (w.titulo.isNotEmpty) Positioned(left: 20, right: 20, bottom: 18, child: Text(w.titulo, style: s.titulo('S', color: Colors.white)))
      else if (v != null) Positioned(left: 18, bottom: 16, child: Text('Ver en ${v.red}', style: s.cuerpo(t: 14, peso: 600, color: Colors.white))),
    ]))));
  }
}
