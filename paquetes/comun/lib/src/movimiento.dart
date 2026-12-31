/// Lo que se mueve en la web. Con «reducir movimiento» activado en el equipo, todo queda quieto.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

/// Aparece una sola vez, cuando llega a la vista. [modo]: aparecer, subir, lado o crecer.
class Aparece extends StatefulWidget {
  const Aparece({super.key, required this.modo, required this.child});
  final String modo;
  final Widget child;
  @override
  State<Aparece> createState() => _ApareceState();
}

class _ApareceState extends State<Aparece> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final curva = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
  ScrollPosition? pos;
  Timer? tope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (a.value > 0) return;
    if (MediaQuery.disableAnimationsOf(context)) { a.value = 1; return; }
    pos?.removeListener(_mirar);
    pos = Scrollable.maybeOf(context)?.position?..addListener(_mirar);
    WidgetsBinding.instance.addPostFrameCallback((_) => _mirar());
    // Si algo impide medir, el contenido igual tiene que verse.
    if (pos == null) tope ??= Timer(const Duration(milliseconds: 600), () { if (mounted) a.forward(); });
  }

  void _mirar() {
    if (!mounted || a.value > 0 || a.isAnimating) return;
    final caja = context.findRenderObject();
    if (caja is! RenderBox || !caja.hasSize) return;
    final alto = MediaQuery.sizeOf(context).height;
    if (caja.localToGlobal(Offset.zero).dy < alto * .94) { a.forward(); pos?.removeListener(_mirar); }
  }

  @override
  void dispose() { pos?.removeListener(_mirar); tope?.cancel(); curva.dispose(); a.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: curva, child: widget.child, builder: (_, h) {
    final v = curva.value;
    if (v == 1) return h!;
    final w = Opacity(opacity: v, child: h);
    return switch (widget.modo) {
      'subir' => Transform.translate(offset: Offset(0, 28 * (1 - v)), child: w),
      'lado' => Transform.translate(offset: Offset(-36 * (1 - v), 0), child: w),
      'crecer' => Transform.scale(scale: .95 + .05 * v, child: w),
      _ => w,
    };
  });
}

/// Texto que pasa de derecha a izquierda sin fin. Se detiene al apuntarlo y queda quieto si el equipo pide menos movimiento.
class Marquesina extends StatefulWidget {
  const Marquesina({super.key, required this.child, required this.texto, this.porSegundo = 60});
  final Widget child;

  /// Lo que lee un lector de pantalla, una sola vez.
  final String texto;
  final double porSegundo;
  @override
  State<Marquesina> createState() => _MarquesinaState();
}

class _MarquesinaState extends State<Marquesina> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(seconds: 20));
  bool encima = false;
  double ancho = 0;

  void _poner() {
    final quieto = ancho <= 0 || encima || MediaQuery.disableAnimationsOf(context);
    if (ancho > 0) a.duration = Duration(milliseconds: (ancho / widget.porSegundo.clamp(10, 300) * 1000).round());
    if (quieto) { a.stop(); } else if (!a.isAnimating) { a.repeat(); }
  }

  @override
  void didUpdateWidget(Marquesina o) { super.didUpdateWidget(o); if (o.porSegundo != widget.porSegundo) { a.stop(); WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _poner(); }); } }
  @override
  void dispose() { a.dispose(); super.dispose(); }

  void _medir(double w) {
    if ((w - ancho).abs() <= .5) return;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) { setState(() => ancho = w); a.stop(); _poner(); } });
  }

  @override
  Widget build(BuildContext context) {
    final medido = _Medido(alMedir: _medir, child: widget.child);
    final corrido = AnimatedBuilder(animation: a, builder: (_, h) => _Corrido(avance: a.value, child: h), child: medido);
    return Semantics(label: widget.texto, excludeSemantics: true, child: MouseRegion(onEnter: (_) { encima = true; _poner(); }, onExit: (_) { encima = false; _poner(); }, child: ClipRect(child: corrido)));
  }
}

class _Medido extends SingleChildRenderObjectWidget {
  const _Medido({required this.alMedir, required super.child});
  final ValueChanged<double> alMedir;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMedido(alMedir);
  @override
  void updateRenderObject(BuildContext context, _RenderMedido r) => r.alMedir = alMedir;
}

class _RenderMedido extends RenderProxyBox {
  _RenderMedido(this.alMedir);
  ValueChanged<double> alMedir;
  @override
  void performLayout() { super.performLayout(); alMedir(size.width); }
}

/// Pinta al hijo las veces que haga falta para llenar el ancho, corrido según [avance].
class _Corrido extends SingleChildRenderObjectWidget {
  const _Corrido({required this.avance, required super.child});
  final double avance;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCorrido(avance);
  @override
  void updateRenderObject(BuildContext context, _RenderCorrido r) => r.avance = avance;
}

class _RenderCorrido extends RenderProxyBox {
  _RenderCorrido(this._avance);
  double _avance;
  set avance(double v) { if (v != _avance) { _avance = v; markNeedsPaint(); } }
  @override
  void performLayout() {
    child!.layout(const BoxConstraints(), parentUsesSize: true);
    size = constraints.constrain(Size(constraints.hasBoundedWidth ? constraints.maxWidth : child!.size.width, child!.size.height));
  }
  @override
  double computeMinIntrinsicWidth(double height) => 0;
  @override
  double computeMaxIntrinsicWidth(double height) => 0;
  @override
  void paint(PaintingContext context, Offset offset) {
    final w = child!.size.width;
    if (w <= 0) return;
    for (var x = -_avance * w; x < size.width; x += w) {
      context.paintChild(child!, offset + Offset(x, 0));
    }
  }
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => false;
}

/// Arma su contenido recién cuando está por verse. Así una lista larga de vistas pesadas abre rápido.
class AlVerse extends StatefulWidget {
  const AlVerse({super.key, required this.construir, required this.espera});
  final WidgetBuilder construir;
  final Widget espera;
  @override
  State<AlVerse> createState() => _AlVerseState();
}

class _AlVerseState extends State<AlVerse> {
  bool listo = false;
  ScrollPosition? pos;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (listo) return;
    pos?.removeListener(_mirar);
    pos = Scrollable.maybeOf(context)?.position?..addListener(_mirar);
    if (pos == null) { listo = true; } else { WidgetsBinding.instance.addPostFrameCallback((_) => _mirar()); }
  }

  void _mirar() {
    if (!mounted || listo) return;
    final caja = context.findRenderObject();
    if (caja is! RenderBox || !caja.hasSize) return;
    final y = caja.localToGlobal(Offset.zero).dy, alto = MediaQuery.sizeOf(context).height;
    if (y < alto + 300 && y + caja.size.height > -300) { pos?.removeListener(_mirar); setState(() => listo = true); }
  }

  @override
  void dispose() { pos?.removeListener(_mirar); super.dispose(); }
  @override
  Widget build(BuildContext context) => listo ? widget.construir(context) : widget.espera;
}
