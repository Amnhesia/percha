import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../control.dart';
import '../marco_web.dart';

/// Una página armada con cuadros (el inicio u otra creada por la tienda).
class PaginaPropia extends StatelessWidget {
  const PaginaPropia(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), p = c.diseno?.pagina(id);
    return MarcoWeb(titulo: p == null || p.esInicio ? '' : p.titulo, ancho: false, hijo: p == null
        ? Padding(padding: const EdgeInsets.all(40), child: Text('Esta página ya no existe.', style: c.estilo.cuerpo(t: 18)))
        : LienzoPagina(bloques: p.bloques));
  }
}

class PaginaSinTienda extends StatelessWidget {
  const PaginaSinTienda({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Estilo(const Tema());
    return Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(28), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('¿Qué tienda buscas?', style: s.titulo('M')), const SizedBox(height: 12), Text('Abre el enlace que te compartió la tienda. Termina con su nombre, por ejemplo …/retama.', style: s.cuerpo()),
    ])))));
  }
}
