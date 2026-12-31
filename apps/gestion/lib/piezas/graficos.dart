/// Gráficos de barras de una sola serie, con detalle al pasar o tocar.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../tema.dart';

double _tope(double m) {
  if (m <= 0) return 100;
  var e = 1.0;
  while (e * 10 <= m) { e *= 10; }
  while (e > m) { e /= 10; }
  for (final k in const [1, 1.5, 2, 3, 4, 5, 8, 10]) {
    if (m <= e * k) return e * k;
  }
  return e * 10;
}

/// Ventas por día. La última barra (hoy) va en cochinilla.
class BarrasDias extends StatefulWidget {
  const BarrasDias(this.puntos, {super.key, this.alto = 190, this.resaltarUltima = false, this.que = 'Ventas', this.valor = soles});
  final List<(DateTime, double)> puntos;
  final double alto;
  final bool resaltarUltima;
  /// Qué se cuenta y cómo se escribe cada valor.
  final String que;
  final String Function(double) valor;
  @override
  State<BarrasDias> createState() => _BarrasDiasState();
}

class _BarrasDiasState extends State<BarrasDias> {
  int? sobre;
  @override
  Widget build(BuildContext context) {
    final p = widget.puntos, tope = _tope(p.fold(0.0, (a, x) => x.$2 > a ? x.$2 : a));
    return LayoutBuilder(builder: (_, m) {
      const eje = 58.0;
      final util = m.maxWidth - eje, paso = util / p.length, cada = (p.length * 52 / util).ceil().clamp(1, 400);
      int? en(double x) => x < eje || x > m.maxWidth ? null : ((x - eje) / paso).floor().clamp(0, p.length - 1);
      final i = sobre;
      return Semantics(label: '${widget.que} por día: ${[for (final x in p) if (x.$2 != 0) '${fechaCorta(x.$1)} ${widget.valor(x.$2)}'].join(', ')}', excludeSemantics: true, child: MouseRegion(
        onHover: (e) => setState(() => sobre = en(e.localPosition.dx)), onExit: (_) => setState(() => sobre = null),
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTapDown: (e) => setState(() => sobre = en(e.localPosition.dx)), child: SizedBox(height: widget.alto + 28, child: Stack(clipBehavior: Clip.none, children: [
          for (final k in const [0.0, .5, 1.0]) Positioned(left: 0, right: 0, top: widget.alto * (1 - k), child: Row(children: [
            SizedBox(width: eje - 8, child: Transform.translate(offset: const Offset(0, -8), child: Text(tope * k >= 1000 ? '${numero2(tope * k / 1000).replaceAll(RegExp(r'\.?0+$'), '')} mil' : (tope * k).toStringAsFixed(tope < 4 ? 1 : 0), textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: Tinte.tenue, height: 1.3, fontFeatures: cifras)))),
            const SizedBox(width: 8), Expanded(child: Container(height: 1, color: k == 0 ? const Color(0xFFA9B6AF) : Tinte.linea)),
          ])),
          for (var j = 0; j < p.length; j++) Positioned(left: eje + paso * j + (paso > 6 ? 1 : 0), width: paso > 6 ? paso - 2 : paso, bottom: 28, height: widget.alto, child: Align(alignment: Alignment.bottomCenter, child: Container(
            width: paso > 26 ? 24 : null, height: p[j].$2 <= 0 ? 0 : (widget.alto * p[j].$2 / tope).clamp(2.0, widget.alto),
            decoration: BoxDecoration(color: (widget.resaltarUltima && j == p.length - 1 ? Tinte.cochinilla : Tinte.chilcaClaro).withValues(alpha: i == null || i == j ? 1 : .45), borderRadius: BorderRadius.vertical(top: Radius.circular(paso > 10 ? 4 : 1.5)))))),
          for (var j = p.length - 1; j >= 0; j -= cada) Positioned(left: eje + paso * (j + .5) - 30, width: 60, bottom: 0, child: Text(widget.resaltarUltima && j == p.length - 1 ? 'Hoy' : fechaCorta(p[j].$1), textAlign: TextAlign.center, maxLines: 1, style: const TextStyle(fontSize: 12, color: Tinte.tenue))),
          if (i != null) Positioned(left: (eje + paso * (i + .5) - 70).clamp(0.0, m.maxWidth - 140), width: 140, top: (widget.alto * (1 - (p[i].$2.clamp(0, tope)) / tope) - 58).clamp(-14.0, widget.alto), child: IgnorePointer(child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), decoration: BoxDecoration(color: Tinte.tinta, borderRadius: BorderRadius.circular(7)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [Text(fecha(p[i].$1), style: const TextStyle(fontSize: 12, color: Colors.white70, height: 1.3)), Text(widget.valor(p[i].$2), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white, height: 1.3, fontFeatures: cifras))])))),
        ])))));
    });
  }
}

/// Lista con barra proporcional: el nombre y el valor siempre a la vista.
class BarrasLista extends StatelessWidget {
  const BarrasLista(this.filas, {super.key, required this.valor, this.muestra});
  final List<(String, double)> filas;
  final String Function(double) valor;
  final Widget Function(String nombre)? muestra;
  @override
  Widget build(BuildContext context) {
    if (filas.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Text('Sin ventas en estas fechas.', style: TextStyle(color: Tinte.tenue)));
    final tope = filas.fold(0.0, (a, x) => x.$2 > a ? x.$2 : a);
    return Column(children: [for (final (n, v) in filas) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Expanded(child: muestra?.call(n) ?? Text(n, maxLines: 1, overflow: TextOverflow.ellipsis)), const SizedBox(width: 12), Text(valor(v), style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: cifras))]),
      const SizedBox(height: 5),
      ExcludeSemantics(child: FractionallySizedBox(widthFactor: tope <= 0 || v <= 0 ? .004 : (v / tope).clamp(.004, 1.0), child: Container(height: 8, decoration: const BoxDecoration(color: Tinte.chilcaClaro, borderRadius: BorderRadius.horizontal(right: Radius.circular(4)))))),
    ]))]);
  }
}
