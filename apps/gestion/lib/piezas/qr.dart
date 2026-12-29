/// Un código QR dibujado en pantalla, siempre negro sobre blanco y con su margen: así lo leen todas las cámaras.
library;

import 'package:barcode/barcode.dart';
import 'package:material_ui/material_ui.dart';

import '../tema.dart';

class CodigoQr extends StatelessWidget {
  const CodigoQr(this.datos, {super.key, required this.nombre, this.lado = 232});
  final String datos, nombre;
  final double lado;
  @override
  Widget build(BuildContext context) => Semantics(label: nombre, image: true, child: Container(
    width: lado, height: lado, padding: EdgeInsets.all(lado * .08), decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Tinte.linea), borderRadius: BorderRadius.circular(12)), child: CustomPaint(painter: _Pintor(datos))));
}

class _Pintor extends CustomPainter {
  const _Pintor(this.datos);
  final String datos;
  @override
  void paint(Canvas c, Size t) {
    final tinta = Paint()..color = Colors.black..isAntiAlias = false;
    for (final b in Barcode.qrCode(errorCorrectLevel: BarcodeQRCorrectionLevel.medium).make(datos, width: t.width, height: t.height)) {
      if (b is BarcodeBar && b.black) c.drawRect(Rect.fromLTWH(b.left, b.top, b.width, b.height), tinta);
    }
  }
  @override
  bool shouldRepaint(_Pintor v) => v.datos != datos;
}
