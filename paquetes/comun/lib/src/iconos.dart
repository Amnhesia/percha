library;

import 'package:material_ui/material_ui.dart';

/// Íconos que se pueden elegir en los cuadros.
const iconosWeb = <String, (String, IconData)>{
  'envio': ('Envío', Icons.local_shipping_outlined), 'cambio': ('Cambios', Icons.swap_horiz), 'pago': ('Pago', Icons.payments_outlined), 'tienda': ('Tienda', Icons.storefront_outlined),
  'calidad': ('Calidad', Icons.verified_outlined), 'tela': ('Tela', Icons.texture), 'costura': ('Costura', Icons.content_cut), 'hoja': ('Natural', Icons.eco_outlined),
  'regalo': ('Regalo', Icons.card_giftcard), 'reloj': ('Horario', Icons.schedule), 'corazon': ('Corazón', Icons.favorite_border), 'whatsapp': ('Mensaje', Icons.chat_bubble_outline),
};
IconData iconoWeb(String k) => iconosWeb[k]?.$2 ?? Icons.check;

/// Logotipo de WhatsApp dibujado (Material no lo incluye).
class IconoWhatsapp extends StatelessWidget {
  const IconoWhatsapp({super.key, this.t = 22, this.color = Colors.white});
  final double t;
  final Color color;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(t), painter: _Wa(color));
}

class _Wa extends CustomPainter {
  _Wa(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size s) {
    canvas.scale(s.width / 24);
    final p = Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = 1.9..strokeJoin = StrokeJoin.round;
    canvas.drawPath(Path()..moveTo(2.6, 21.4)..lineTo(4, 16.4)..arcToPoint(const Offset(7.6, 20), radius: const Radius.circular(9.2), largeArc: true)..close(), p);
    canvas.drawPath(Path()
      ..moveTo(8.4, 6.9)..cubicTo(7.4, 7.3, 6.9, 8.6, 7.4, 10)..cubicTo(8.4, 12.9, 11, 15.5, 14, 16.6)..cubicTo(15.4, 17, 16.7, 16.5, 17.1, 15.4)
      ..lineTo(17.1, 14.7)..lineTo(14.7, 13.4)..lineTo(13.6, 14.6)..cubicTo(12, 13.9, 10.2, 12.2, 9.4, 10.5)..lineTo(10.4, 9.3)..lineTo(9.3, 6.9)..close(), Paint()..color = c);
  }
  @override
  bool shouldRepaint(_Wa o) => o.c != c;
}
