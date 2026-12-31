import 'package:material_ui/material_ui.dart';

/// Fuera del navegador (pruebas) solo se marca el lugar.
class MarcoExterno extends StatelessWidget {
  const MarcoExterno({super.key, required this.url, required this.titulo});
  final String url, titulo;
  @override
  Widget build(BuildContext context) => const ColoredBox(color: Color(0xFF222222), child: SizedBox.expand());
}

class VideoHtml extends StatelessWidget {
  const VideoHtml({super.key, required this.url, required this.solo, required this.arrancar, required this.controles, required this.contener, required this.titulo, this.portada});
  final String url, titulo;
  final bool solo, arrancar, controles, contener;
  final String? portada;
  @override
  Widget build(BuildContext context) => const ColoredBox(color: Color(0xFF222222), child: SizedBox.expand());
}
