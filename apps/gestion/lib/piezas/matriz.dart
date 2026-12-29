/// La cuadrícula de tallas por color: el control central de la gestión.
library;

import 'package:comun/comun.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../tema.dart';

class Matriz extends StatelessWidget {
  const Matriz({super.key, required this.colores, required this.tallas, required this.celda, this.anchoCelda = 64, this.altoCelda = 50, this.pieFila});
  final List<(String, String)> colores;
  final List<String> tallas;
  final Widget Function(String talla, String color) celda;
  final double anchoCelda, altoCelda;
  final Widget Function(String color)? pieFila;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, m) {
    final angosto = m.maxWidth < 520, nombre = angosto ? 74.0 : 132.0;
    return SingleChildScrollView(scrollDirection: Axis.horizontal, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [SizedBox(width: nombre), for (final t in tallas) SizedBox(width: anchoCelda + 6, height: 32, child: Center(child: TextoTalla(t, t: 17)))]),
      for (final (c, hex) in colores) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(children: [
        SizedBox(width: nombre, child: Flex(direction: angosto ? Axis.vertical : Axis.horizontal, crossAxisAlignment: angosto ? CrossAxisAlignment.start : CrossAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
          Container(width: 18, height: 18, decoration: BoxDecoration(shape: BoxShape.circle, color: colorDe(hex), border: Border.all(color: Colors.black26))),
          SizedBox(width: angosto ? 0 : 9, height: angosto ? 3 : 0),
          angosto ? Text(c, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 1.2)) : Flexible(child: Text(c, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500, height: 1.2))),
        ])),
        for (final t in tallas) Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: SizedBox(width: anchoCelda, height: altoCelda, child: celda(t, c))),
        ?pieFila?.call(c),
      ])),
    ]));
  });
}

/// Fondo de una celda según cuánto queda.
Color fondoStock(int stock, int alerta) => stock <= 0 ? const Color(0xFFF4F5F4) : (stock <= alerta ? Tinte.alertaSuave : Tinte.bienSuave);

/// Celda que se toca para vender: muestra lo que queda y cuántas van en la venta.
class CeldaVenta extends StatelessWidget {
  const CeldaVenta({super.key, required this.variante, required this.llevadas, required this.alerta, required this.sinLimite, required this.alTocar, required this.alQuitar});
  final Variante? variante;
  final int llevadas, alerta;
  final bool sinLimite;
  final VoidCallback alTocar, alQuitar;
  @override
  Widget build(BuildContext context) {
    final v = variante;
    if (v == null) return const Center(child: Text('–', style: TextStyle(color: Tinte.tenue)));
    final quedan = v.disponible - llevadas, puede = sinLimite || quedan > 0, lleva = llevadas > 0;
    return Semantics(button: true, enabled: puede, label: 'Talla ${v.talla} ${v.color}, quedan $quedan${lleva ? ', llevas $llevadas' : ''}', excludeSemantics: true, child: Material(
      color: lleva ? Tinte.chilca : fondoStock(quedan, alerta), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: lleva ? Tinte.chilca : (v.disponible <= 0 ? Tinte.linea : Colors.transparent))), clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: puede ? alTocar : null, onLongPress: lleva ? alQuitar : null, child: Stack(children: [
        Center(child: Text(lleva ? '$llevadas' : (quedan <= 0 && !sinLimite ? 'Agotada' : '$quedan'), style: TextStyle(fontSize: lleva ? 20 : (quedan <= 0 && !sinLimite ? 12 : 17), fontWeight: FontWeight.w700, color: lleva ? Colors.white : (quedan <= 0 ? Tinte.tenue : Tinte.tinta), fontFeatures: cifras))),
        if (lleva) Positioned(right: 0, top: 0, child: InkWell(onTap: alQuitar, child: const Padding(padding: EdgeInsets.all(3), child: Icon(Icons.remove_circle_outline, size: 17, color: Colors.white70)))),
      ]))));
  }
}

/// Celda para escribir una cantidad. Conserva lo escrito aunque la cuadrícula cambie alrededor.
class CeldaNumero extends StatefulWidget {
  const CeldaNumero({super.key, required this.valor, required this.alCambiar, required this.etiqueta, this.vacio = '', this.resaltar = false});
  final int? valor;
  final ValueChanged<int?> alCambiar;
  final String etiqueta, vacio;
  final bool resaltar;
  @override
  State<CeldaNumero> createState() => _CeldaNumeroState();
}

class _CeldaNumeroState extends State<CeldaNumero> {
  late final t = TextEditingController(text: widget.valor?.toString() ?? '');
  final f = FocusNode();
  @override
  void initState() {
    super.initState();
    f.addListener(() { if (f.hasFocus) t.selection = TextSelection(baseOffset: 0, extentOffset: t.text.length); });
  }

  @override
  void didUpdateWidget(CeldaNumero v) {
    super.didUpdateWidget(v);
    if (widget.valor != int.tryParse(t.text) && !(widget.valor == null && t.text.isEmpty)) t.text = widget.valor?.toString() ?? '';
  }

  @override
  void dispose() { t.dispose(); f.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Semantics(label: widget.etiqueta, child: TextField(controller: t, focusNode: f, textAlign: TextAlign.center, keyboardType: TextInputType.number, textInputAction: TextInputAction.next,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)], style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, fontFeatures: cifras, color: widget.resaltar ? Tinte.cochinilla : Tinte.tinta),
    decoration: InputDecoration(contentPadding: const EdgeInsets.symmetric(vertical: 13), hintText: widget.vacio, hintStyle: const TextStyle(color: Color(0xFF9AA7A0), fontWeight: FontWeight.w400), fillColor: widget.resaltar ? const Color(0xFFFCEFF4) : null), onChanged: (v) => widget.alCambiar(int.tryParse(v))));
}

/// Curva de tallas en una línea: las agotadas van tachadas.
class CurvaTallas extends StatelessWidget {
  const CurvaTallas(this.prenda, {super.key, this.color, this.alerta = 2, this.t = 15});
  final Prenda prenda;
  final String? color;
  final int alerta;
  final double t;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 9, runSpacing: 2, children: [
    for (final x in prenda.tallas) () {
      final n = prenda.variantes.where((v) => v.talla == x && (color == null || v.color == color)).fold(0, (a, v) => a + v.stock);
      return Tooltip(message: n <= 0 ? 'Talla $x agotada' : 'Talla $x: quedan $n', child: TextoTalla(x, t: t, tachada: n <= 0, color: n <= 0 ? const Color(0xFF87948D) : (n <= alerta ? Tinte.alerta : Tinte.bien)));
    }(),
  ]);
}
