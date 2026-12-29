/// La talla escrita con su propio ancho: la S es angosta y la XL es ancha, como la ropa.
library;

import 'package:material_ui/material_ui.dart';

import 'tema.dart';

/// Orden en que se muestran las tallas: primero los números, luego de XS a XXXL.
int ordenTalla(String t) {
  const l = ['XXXS', 'XXS', 'XS', 'S', 'M', 'L', 'XL', 'XXL', 'XXXL', 'XXXXL'];
  final k = t.toUpperCase().trim().replaceAll('2XL', 'XXL').replaceAll('3XL', 'XXXL').replaceAll('4XL', 'XXXXL'), i = l.indexOf(k);
  if (i >= 0) return 1000 + i;
  final n = double.tryParse(RegExp(r'\d+(\.\d+)?').stringMatch(k) ?? '');
  return n == null ? 2000 : (n * 10).round().clamp(0, 999);
}

class TextoTalla extends StatelessWidget {
  const TextoTalla(this.talla, {super.key, this.t = 18, this.color, this.peso = 650, this.tachada = false});
  final String talla;
  final double t, peso;
  final Color? color;
  final bool tachada;
  @override
  Widget build(BuildContext context) => Text(talla, maxLines: 1, softWrap: false, style: TextStyle(fontFamily: 'ArchivoVar', fontSize: t, height: 1.1, color: color, decoration: tachada ? TextDecoration.lineThrough : null,
    fontVariations: [FontVariation('wght', peso), FontVariation('wdth', anchoDeTalla(talla))]));
}

/// Botón para elegir talla. Más ancho mientras más grande es la talla.
class BotonTalla extends StatelessWidget {
  const BotonTalla(this.talla, {super.key, required this.elegida, required this.disponible, required this.alTocar, required this.primario, required this.texto, this.nota, this.esperar = false});
  final String talla;
  final bool elegida, disponible;
  final VoidCallback? alTocar;
  final Color primario, texto;
  final String? nota;

  /// Una talla agotada se puede tocar para pedir que avisen cuando llegue.
  final bool esperar;
  @override
  Widget build(BuildContext context) {
    final c = elegida ? sobre(primario) : (disponible ? texto : texto.withValues(alpha: .6));
    return Semantics(button: true, selected: elegida, enabled: disponible || esperar, label: 'Talla $talla${disponible ? '' : ', agotada'}', excludeSemantics: true, child: Material(
      color: elegida ? primario : Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6), side: BorderSide(color: elegida ? primario : texto.withValues(alpha: disponible ? .4 : .18), width: 1.2)), clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: disponible || esperar ? alTocar : null, child: Container(constraints: BoxConstraints(minWidth: 34 + anchoDeTalla(talla) * .28, minHeight: 50), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Center(widthFactor: 1, heightFactor: 1, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextoTalla(talla, t: 19, color: c, tachada: !disponible), if (nota != null) Text(nota!, style: TextStyle(fontSize: 12, color: c, height: 1.2)),
      ]))))));
  }
}
