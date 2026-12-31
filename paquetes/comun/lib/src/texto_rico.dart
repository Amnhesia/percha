/// Texto con **negrita**, *cursiva*, [enlaces](https://…) y viñetas con guion.
library;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

final _marcas = RegExp(r'\*\*(.+?)\*\*|\*(\S(?:.*?\S)?)\*|\[([^\]]+)\]\(([^)\s]+)\)');

class TextoRico extends StatefulWidget {
  const TextoRico(this.texto, {super.key, required this.estilo, required this.enlace, required this.ir, this.alinear = TextAlign.left});
  final String texto;
  final TextStyle estilo;
  final Color enlace;
  final TextAlign alinear;
  final void Function(String accion) ir;
  @override
  State<TextoRico> createState() => _TextoRicoState();
}

class _TextoRicoState extends State<TextoRico> {
  final _toques = <TapGestureRecognizer>[];
  void _soltar() { for (final t in _toques) { t.dispose(); } _toques.clear(); }
  @override
  void dispose() { _soltar(); super.dispose(); }

  List<InlineSpan> _partes(String t, [int fondo = 0]) {
    final r = <InlineSpan>[];
    var i = 0;
    for (final m in _marcas.allMatches(t)) {
      if (m.start > i) r.add(TextSpan(text: t.substring(i, m.start)));
      if (m.group(1) != null) {
        r.add(TextSpan(style: const TextStyle(fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)]), children: fondo > 2 ? [TextSpan(text: m.group(1))] : _partes(m.group(1)!, fondo + 1)));
      } else if (m.group(2) != null) {
        r.add(TextSpan(style: const TextStyle(fontStyle: FontStyle.italic), children: fondo > 2 ? [TextSpan(text: m.group(2))] : _partes(m.group(2)!, fondo + 1)));
      } else {
        final toque = TapGestureRecognizer()..onTap = () { final d = m.group(4)!; widget.ir(d.contains(':') || !d.contains('.') ? (RegExp(r'^(https?|mailto|tel):').hasMatch(d) ? 'url:$d' : d) : 'url:https://$d'); };
        _toques.add(toque);
        r.add(TextSpan(text: m.group(3), recognizer: toque, mouseCursor: SystemMouseCursors.click, style: TextStyle(color: widget.enlace, decoration: TextDecoration.underline, decorationColor: widget.enlace)));
      }
      i = m.end;
    }
    if (i < t.length) r.add(TextSpan(text: t.substring(i)));
    return r;
  }

  @override
  Widget build(BuildContext context) {
    _soltar();
    final grupos = <(bool, List<String>)>[];
    for (final l in widget.texto.split('\n')) {
      final vineta = l.startsWith('- ') || l.startsWith('• ');
      if (!vineta && grupos.isNotEmpty && !grupos.last.$1) { grupos.last.$2.add(l); } else { grupos.add((vineta, [vineta ? l.substring(2) : l])); }
    }
    Widget parrafo(String t) => Text.rich(TextSpan(children: _partes(t)), textAlign: widget.alinear, style: widget.estilo);
    if (grupos.length == 1 && !grupos.first.$1) return parrafo(widget.texto);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: widget.alinear == TextAlign.center ? CrossAxisAlignment.center : (widget.alinear == TextAlign.right ? CrossAxisAlignment.end : CrossAxisAlignment.start), children: [
      for (final (v, l) in grupos) v
          ? Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text('•  ', style: widget.estilo), Flexible(child: parrafo(l.first))]))
          : parrafo(l.join('\n')),
    ]);
  }
}
