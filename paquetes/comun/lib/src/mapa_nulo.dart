import 'package:material_ui/material_ui.dart';

/// Fuera del navegador (pruebas) no hay página donde insertar el mapa.
class MarcoMapa extends StatelessWidget {
  const MarcoMapa({super.key, required this.url, required this.titulo, required this.interactivo});
  final String url, titulo;
  final bool interactivo;
  @override
  Widget build(BuildContext context) => const ColoredBox(color: Color(0xFFE5EAE7), child: SizedBox.expand());
}
