/// Los controles del constructor: cuadros, páginas, estilo y propiedades del cuadro elegido.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../obra.dart';
import '../piezas/comunes.dart';
import '../piezas/imagenes.dart';
import '../piezas/ubicar.dart';
import '../sesion.dart';
import '../tema.dart';
import 'constructor.dart' show guia;
import 'constructor_campos.dart';
import 'constructor_estilo.dart';
import 'prenda_editor.dart' show TonoColor;

// ---------- Izquierda ----------
class PanelIzquierdo extends StatelessWidget {
  const PanelIzquierdo({super.key, required this.obra, required this.datos, required this.abierto, required this.alAbrir, required this.alArrastrar, required this.alEmpezar, required this.alTerminar, required this.cambiarLogo, this.soloEste = false, this.alAgregar});
  final Obra obra;
  final DatosTienda datos;
  final String abierto;
  final ValueChanged<String> alAbrir;
  final ValueChanged<double> alArrastrar;
  final VoidCallback alEmpezar, alTerminar, cambiarLogo;
  final VoidCallback? alAgregar;
  final bool soloEste;
  @override
  Widget build(BuildContext context) => Material(color: Colors.white, child: ListenableBuilder(listenable: obra, builder: (_, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    if (!soloEste) Row(children: [for (final (k, t) in const [('cuadros', 'Cuadros'), ('paginas', 'Páginas'), ('menu', 'Menú'), ('estilo', 'Estilo')]) Expanded(child: Semantics(selected: k == abierto, child: InkWell(onTap: () => alAbrir(k), child: Container(padding: const EdgeInsets.symmetric(vertical: 14), decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 3, color: k == abierto ? Tinte.cochinilla : Tinte.linea))), child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontWeight: k == abierto ? FontWeight.w700 : FontWeight.w500))))))]),
    Expanded(child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: switch (abierto) { 'paginas' => _paginas(context), 'menu' => PanelMenu(obra: obra, datos: datos), 'estilo' => _estilo(context), _ => _cuadros(context) })),
  ])));

  Widget _cuadros(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text(soloEste ? 'Toca un cuadro para agregarlo. Después mantén presionado para moverlo.' : 'Arrastra un cuadro a tu página, o tócalo para ponerlo debajo del elegido.', style: const TextStyle(fontSize: 14, color: Tinte.tenue)), const SizedBox(height: 12),
    for (final g in gruposBloque.entries) ...[Padding(padding: const EdgeInsets.only(top: 8, bottom: 8), child: Text(g.value, style: titular(15))), Campos([for (final t in tiposBloque) if (t.grupo == g.key) () {
      final carta = Tooltip(message: t.descripcion, child: Material(color: Tinte.fondo, borderRadius: BorderRadius.circular(8), child: InkWell(borderRadius: BorderRadius.circular(8), onTap: () { obra.agregar(t.clave); alAgregar?.call(); }, child: Container(height: 82, padding: const EdgeInsets.all(8), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(t.icono, color: Tinte.chilca), const SizedBox(height: 6), Text(t.nombre, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, height: 1.2, fontWeight: FontWeight.w600))])))));
      return soloEste ? carta : Draggable<String>(data: 'nuevo:${t.clave}', dragAnchorStrategy: pointerDragAnchorStrategy, onDragStarted: alEmpezar, onDragUpdate: (d) => alArrastrar(d.globalPosition.dy), onDragEnd: (_) => alTerminar(), feedback: Material(elevation: 8, borderRadius: BorderRadius.circular(8), color: guia, child: Padding(padding: const EdgeInsets.all(12), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(t.icono, color: Colors.white, size: 20), const SizedBox(width: 8), Text(t.nombre, style: const TextStyle(fontFamily: 'Archivo', color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600))]))), child: MouseRegion(cursor: SystemMouseCursors.grab, child: carta));
    }()], minimo: 108, separa: 9), const SizedBox(height: 8)],
  ]);

  Widget _paginas(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    for (final p in obra.diseno.paginas) Container(margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(border: Border.all(color: p.id == obra.pagina.id ? Tinte.chilca : Tinte.linea, width: p.id == obra.pagina.id ? 2 : 1), borderRadius: BorderRadius.circular(8)), child: Column(children: [
      ListTile(dense: true, title: Text(p.titulo, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)), subtitle: Text(p.esInicio ? 'La primera que se ve' : '${p.bloques.length} cuadros'), onTap: () => obra.abrirPagina(p.id), trailing: p.esInicio ? null : PopupMenuButton<String>(tooltip: 'Opciones de ${p.titulo}', itemBuilder: (_) => const [PopupMenuItem(value: 'nombre', child: Text('Cambiar el nombre')), PopupMenuItem(value: 'quitar', child: Text('Borrar página'))], onSelected: (v) async {
        if (v == 'nombre') { final n = await pedirTexto(context, titulo: 'Nombre de la página', etiqueta: 'Nombre', si: 'Guardar', inicial: p.titulo, minimo: 2); if (n != null) obra.cambiar(obra.diseno.conPagina(p.con(titulo: n)));
          return;
        }
        if (v == 'quitar' && context.mounted && await confirmar(context, titulo: '¿Borrar ${p.titulo}?', texto: 'Se borran sus cuadros. Puedes deshacerlo mientras sigas en el editor.', si: 'Borrar', peligro: true)) { obra.quitarPagina(p.id); }
      })),
      if (!p.esInicio) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 8, 4), child: Interruptor('Mostrar en el menú', p.enMenu, (v) => obra.cambiar(obra.diseno.conPagina(p.con(enMenu: v))))),
    ])),
    const SizedBox(height: 6),
    OutlinedButton.icon(onPressed: () async { final n = await pedirTexto(context, titulo: 'Agregar página', etiqueta: 'Nombre', si: 'Agregar', minimo: 2, ayuda: 'Por ejemplo: Nosotros, Guía de tallas o Mayoristas.'); if (n != null) { obra.agregarPagina(n); alAgregar?.call(); } }, icon: const Icon(Icons.add, size: 19), label: const Text('Agregar página')),
    const SizedBox(height: 14), const Text('Tu web ya incluye catálogo, ficha de cada prenda, bolsa, cambios, libro de reclamaciones y consulta de comprobantes.', style: TextStyle(fontSize: 14, color: Tinte.tenue)),
  ]);

  Widget _estilo(BuildContext context) {
    final t = obra.diseno.tema, s = Alcance.de(context), logo = s.web['logo_path'] as String?;
    Widget titulo(String x) => Padding(padding: const EdgeInsets.only(top: 22, bottom: 9), child: Text(x, style: titular(16)));
    Widget rotulo(String x) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 8), child: Text(x, style: const TextStyle(fontWeight: FontWeight.w500)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Logo', style: titular(16)), const SizedBox(height: 9),
      if (logo != null) Container(height: 84, padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: colorDe(t.fondo), border: Border.all(color: Tinte.linea), borderRadius: BorderRadius.circular(8)), child: Image.network(Archivos.url(logo), fit: BoxFit.contain, semanticLabel: 'Tu logo')),
      if (logo != null) const SizedBox(height: 9),
      Wrap(spacing: 8, runSpacing: 8, children: [OutlinedButton(onPressed: cambiarLogo, child: Text(logo == null ? 'Subir mi logo' : 'Cambiar logo')), if (logo != null) TextButton(onPressed: () => intentar(context, () => s.guardarWeb({'logo_path': null}), listo: 'Se usará el nombre de la tienda'), child: const Text('Quitar'))]),
      if (logo != null) Padding(padding: const EdgeInsets.only(top: 9), child: BotonEspera('Usar los colores de mi logo', icono: Icons.palette_outlined, tenue: true, alTocar: () => proponerColores(context, logo, obra: obra))),
      titulo('Plantilla'),
      OutlinedButton(onPressed: () => abrirPanel<void>(context, titulo: 'Cambiar de plantilla', ancho: 1080, cuerpo: (c) => EscogerPlantilla(datos: datos, enPanel: true, alElegir: (d) async {
        final todo = await showDialog<bool>(context: c, builder: (c) => AlertDialog(title: const Text('¿Qué quieres cambiar?'), content: const Text('Puedes tomar solo su estilo (colores, letras, botones y menú) o reemplazar también tus cuadros. Siempre lo puedes deshacer.'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Solo el estilo')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Reemplazar todo'))]));
        if (todo == null) return;
        await cargarLetras(d.letras);
        obra.plantilla(d, conservar: !todo);
        if (c.mounted) Navigator.pop(c);
      })), child: const Text('Ver plantillas')),
      titulo('Colores'),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final (n, m) in paletas) Tooltip(message: n, child: Semantics(button: true, label: 'Paleta $n', child: InkWell(onTap: () => obra.tema(m, grupo: ''), borderRadius: BorderRadius.circular(8), child: Container(width: 56, height: 36, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: Tinte.linea)), child: Row(children: [for (final k in const ['fondo', 'primario', 'acento', 'texto']) Expanded(child: ColoredBox(color: colorDe(m[k]!), child: const SizedBox.expand()))])))))]),
      const SizedBox(height: 10),
      for (final (k, n, v) in [('primario', 'Principal', t.primario), ('acento', 'Acento', t.acento), ('fondo', 'Fondo', t.fondo), ('suave', 'Fondo suave', t.suave), ('texto', 'Texto', t.texto)]) ColorDesplegable(n, v, (h) => obra.tema({k: h})),
      if (_contraste(colorDe(t.texto), colorDe(t.fondo)) < 4.5) const Padding(padding: EdgeInsets.only(top: 8), child: Aviso('El texto casi no se lee sobre el fondo. Usa colores más distintos.')),
      titulo('Letras'),
      Elegir('Títulos', t.letraTitulos, {for (final l in letras) l.familia: l.nombre}, (v) async { await cargarLetras([v!]); obra.tema({'letra_titulos': v}); }), const SizedBox(height: 12),
      Elegir('Textos', t.letraTexto, {for (final l in letras) if (letrasTexto.contains(l.familia)) l.familia: l.nombre.split(',').first}, (v) async { await cargarLetras([v!]); obra.tema({'letra_texto': v}); }),
      titulo('Forma'),
      Barrita('Esquinas redondeadas', t.esquinas, 0, 40, (v) => obra.tema({'esquinas': v})), Barrita('Ancho del contenido', t.ancho, 900, 1600, (v) => obra.tema({'ancho': v})),
      titulo('Botones'),
      Opciones(t.formaBoton, const {'tema': 'Como las esquinas', 'recto': 'Rectos', 'redondo': 'Redondeados', 'pildora': 'Píldora'}, (v) => obra.tema({'forma_boton': v})), const SizedBox(height: 10),
      Opciones(t.estiloBoton, const {'solido': 'Llenos', 'borde': 'Con borde', 'suave': 'Suaves'}, (v) => obra.tema({'estilo_boton': v})),
      titulo('Tarjeta de las prendas'),
      Opciones(t.tarjeta, const {'limpia': 'Limpia', 'marco': 'Con marco', 'sombra': 'Con sombra', 'etiqueta': 'Con etiqueta', 'encima': 'Texto sobre la foto'}, (v) => obra.tema({'tarjeta': v})),
      rotulo('La foto'), Opciones(t.foto, const {'alta': 'Alta', 'cuadrada': 'Cuadrada', 'larga': 'Muy alta'}, (v) => obra.tema({'foto': v})),
      rotulo('El texto'), Opciones(t.textoTarjeta, const {'izquierda': 'A la izquierda', 'centro': 'Al centro'}, (v) => obra.tema({'texto_tarjeta': v})),
      rotulo('Al pasar el mouse'), Opciones(t.pasar, const {'nada': 'Nada', 'acercar': 'La foto se acerca', 'levantar': 'Se levanta', 'foto': 'Muestra otra foto'}, (v) => obra.tema({'pasar': v})), const SizedBox(height: 14),
      CampoVivo(clave: 'boton_tarjeta', etiqueta: 'Botón en cada prenda', valor: t.botonTarjeta, ayuda: 'Por ejemplo: Elegir talla. Vacío = sin botón', alCambiar: (v) => obra.tema({'boton_tarjeta': v})),
      titulo('Movimiento'),
      const Text('Cómo aparecen los cuadros al bajar. Se ve en «Ver como cliente».', style: TextStyle(fontSize: 14, color: Tinte.tenue)), const SizedBox(height: 8),
      Opciones(t.entrada, const {'nada': 'Quietos', 'aparecer': 'Se aclaran', 'subir': 'Suben', 'lado': 'Entran de lado', 'crecer': 'Crecen'}, (v) => obra.tema({'entrada': v})), const SizedBox(height: 30),
    ]);
  }
}

double _contraste(Color a, Color b) { final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05; return x > y ? x / y : y / x; }

class Barrita extends StatelessWidget {
  const Barrita(this.nombre, this.v, this.min, this.max, this.alCambiar, {super.key});
  final String nombre;
  final double v, min, max;
  final ValueChanged<double> alCambiar;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Row(children: [Expanded(child: Text(nombre, style: const TextStyle(fontWeight: FontWeight.w500))), Text('${v.round()}', style: const TextStyle(color: Tinte.tenue))]), Slider(value: v.clamp(min, max), min: min, max: max, divisions: (max - min > 100 ? (max - min) / 20 : max - min).round(), label: '${v.round()}', semanticFormatterCallback: (x) => '$nombre: ${x.round()}', onChanged: alCambiar)]);
}

class ColorDesplegable extends StatefulWidget {
  const ColorDesplegable(this.nombre, this.hex, this.alCambiar, {super.key});
  final String nombre, hex;
  final ValueChanged<String> alCambiar;
  @override
  State<ColorDesplegable> createState() => _ColorDesplegableState();
}

class _ColorDesplegableState extends State<ColorDesplegable> {
  bool abierto = false;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    InkWell(onTap: () => setState(() => abierto = !abierto), child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [Muestra(widget.hex, t: 26), const SizedBox(width: 10), Expanded(child: Text(widget.nombre)), Text(widget.hex, style: const TextStyle(fontSize: 13, color: Tinte.tenue)), Icon(abierto ? Icons.expand_less : Icons.expand_more, size: 20)]))),
    if (abierto) FittedBox(child: SizedBox(width: 380, child: TonoColor(widget.hex, widget.alCambiar))),
  ]);
}

/// Texto que sigue al diseño aunque cambie por fuera (deshacer, otro cuadro).
class CampoVivo extends StatefulWidget {
  const CampoVivo({super.key, required this.clave, required this.etiqueta, required this.valor, required this.alCambiar, this.lineas = 1, this.ayuda});
  final String clave, etiqueta, valor;
  final ValueChanged<String> alCambiar;
  final int lineas;
  final String? ayuda;
  @override
  State<CampoVivo> createState() => _CampoVivoState();
}

class _CampoVivoState extends State<CampoVivo> {
  late final t = TextEditingController(text: widget.valor);
  @override
  void didUpdateWidget(CampoVivo v) { super.didUpdateWidget(v); if (widget.valor != t.text) t.value = TextEditingValue(text: widget.valor, selection: TextSelection.collapsed(offset: widget.valor.length)); }
  @override
  void dispose() { t.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => CampoTexto(widget.etiqueta, t, lineas: widget.lineas, ayuda: widget.ayuda, max: widget.lineas > 1 ? 3000 : 300, alCambiar: widget.alCambiar);
}

// ---------- Derecha ----------
class PanelDerecho extends StatelessWidget {
  const PanelDerecho({super.key, required this.obra, required this.datos, this.movil = false});
  final Obra obra;
  final DatosTienda datos;
  final bool movil;
  @override
  Widget build(BuildContext context) => Material(color: Colors.white, child: ListenableBuilder(listenable: obra, builder: (_, _) {
    final b = obra.elegido;
    if (b == null) {
      return const Padding(padding: EdgeInsets.all(22), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(Icons.touch_app_outlined, size: 30, color: Tinte.tenue), SizedBox(height: 12), Text('Toca un cuadro para cambiar su texto, imagen, colores y tamaño.', style: TextStyle(fontSize: 16)), SizedBox(height: 16),
      Text('Arrástralo para moverlo. Jala su borde derecho para hacerlo más ancho o más angosto: así pones dos, tres o cuatro por fila.', style: TextStyle(color: Tinte.tenue)), SizedBox(height: 16), Text('Ctrl+Z deshace el último cambio.', style: TextStyle(color: Tinte.tenue)),
    ]));
    }
    final t = tipoBloque(b.tipo), i = obra.bloques.indexWhere((x) => x.id == b.id);
    void poner(String k, Object? v) => obra.opcion(b.id, k, v);
    return ListView(key: ValueKey(b.id), padding: const EdgeInsets.fromLTRB(18, 16, 18, 40), children: [
      Row(children: [Icon(t.icono, color: Tinte.chilca), const SizedBox(width: 10), Expanded(child: Text(t.nombre, style: titular(19)))]), const SizedBox(height: 4), Text(t.descripcion, style: const TextStyle(fontSize: 14, color: Tinte.tenue)),
      if (movil) Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton(onPressed: i > 0 ? () => obra.correr(b.id, -1) : null, child: const Text('Subir')), OutlinedButton(onPressed: i < obra.bloques.length - 1 ? () => obra.correr(b.id, 1) : null, child: const Text('Bajar')), OutlinedButton(onPressed: () => obra.duplicar(b.id), child: const Text('Duplicar')), OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: Tinte.mal), onPressed: () { obra.quitar(b.id); Navigator.pop(context); }, child: const Text('Quitar'))])),
      const SizedBox(height: 18),
      for (final c in t.campos) if (c.visible(b)) Padding(padding: const EdgeInsets.only(bottom: 16), child: ControlCampo(key: ValueKey('${b.id}/${c.clave}'), c, b.p[c.clave] ?? c.def, (v) => poner(c.clave, v), obra: obra, datos: datos, bloque: b)),
      const Divider(height: 30), Text('Tamaño y fondo', style: titular(16)), const SizedBox(height: 10),
      const Text('Ancho en computadora', style: TextStyle(fontWeight: FontWeight.w500)), const SizedBox(height: 8),
      Opciones(b.ancho, {3: 'Un cuarto', 4: 'Un tercio', 6: 'La mitad', 8: 'Dos tercios', 12: 'Toda la fila', if (!const [3, 4, 6, 8, 12].contains(b.ancho)) b.ancho: '${b.ancho} de 12'}, (v) => obra.ancho(b.id, v)), const SizedBox(height: 16),
      for (final c in camposComunes) if (campoComun(b, c)) Padding(padding: const EdgeInsets.only(bottom: 16), child: ControlCampo(key: ValueKey('${b.id}/${c.clave}'), c, b.p[c.clave] ?? c.def, (v) => poner(c.clave, v), obra: obra, datos: datos, bloque: b)),
    ]);
  }));
}

/// Un control según el tipo de campo. Las listas usan este mismo control para cada elemento.
class ControlCampo extends StatelessWidget {
  const ControlCampo(this.c, this.valor, this.alCambiar, {super.key, required this.obra, required this.datos, this.bloque});
  final Campo c;
  final Bloque? bloque;
  final Object? valor;
  final ValueChanged<Object?> alCambiar;
  final Obra obra;
  final DatosTienda datos;

  Widget _con(String titulo, Widget w) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(titulo, style: const TextStyle(fontWeight: FontWeight.w500)), const SizedBox(height: 8), w]);

  @override
  Widget build(BuildContext context) {
    final t = valor is String ? valor as String : '';
    switch (c.tipo) {
      case TipoCampo.texto: return CampoVivo(clave: c.clave, etiqueta: c.nombre, valor: t, ayuda: c.ayuda, alCambiar: alCambiar);
      case TipoCampo.parrafo: return CampoVivo(clave: c.clave, etiqueta: c.nombre, valor: t, ayuda: c.ayuda, lineas: 3, alCambiar: alCambiar);
      case TipoCampo.talla: return _con(c.nombre, Row(children: [for (final x in tallasTitulo) Padding(padding: const EdgeInsets.only(right: 8), child: BotonTalla(x, elegida: x == t, disponible: true, primario: Tinte.chilca, texto: Tinte.tinta, alTocar: () => alCambiar(x)))]));
      case TipoCampo.alineacion: return _con(c.nombre, Row(children: [for (final (k, i, n) in const [('izquierda', Icons.format_align_left, 'Izquierda'), ('centro', Icons.format_align_center, 'Centro'), ('derecha', Icons.format_align_right, 'Derecha')]) Padding(padding: const EdgeInsets.only(right: 8), child: IconButton.outlined(tooltip: n, isSelected: t == k, style: IconButton.styleFrom(backgroundColor: t == k ? Tinte.chilca : null, foregroundColor: t == k ? Colors.white : Tinte.tinta, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), onPressed: () => alCambiar(k), icon: Icon(i, size: 20)))]));
      case TipoCampo.fondo: return ElegirFondo(c.nombre, t, obra.diseno.tema, alCambiar);
      case TipoCampo.imagen: return _con(c.nombre, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (t.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(height: 130, child: Image.network(Archivos.url(t), fit: BoxFit.cover, semanticLabel: 'Imagen elegida', errorBuilder: (_, _, _) => const ColoredBox(color: Tinte.fondo, child: Icon(Icons.broken_image_outlined)))))),
        Wrap(spacing: 8, runSpacing: 8, children: [OutlinedButton.icon(onPressed: () async { final r = await elegirImagenes(context); if (r != null) alCambiar(r.first); }, icon: const Icon(Icons.image_outlined, size: 19), label: Text(t.isEmpty ? 'Elegir o subir' : 'Cambiar')), if (t.isNotEmpty) TextButton(onPressed: () => alCambiar(''), child: const Text('Quitar'))]),
        if (c.ayuda != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(c.ayuda!, style: const TextStyle(fontSize: 13.5, color: Tinte.tenue))),
      ]));
      case TipoCampo.imagenes:
        final l = [for (final x in (valor as List? ?? const [])) '$x'];
        return _con(c.nombre, Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, x) in l.indexed) SizedBox.square(dimension: 82, child: Stack(fit: StackFit.expand, children: [ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(Archivos.url(x), fit: BoxFit.cover, semanticLabel: 'Imagen ${i + 1}')), Positioned(right: 0, top: 0, child: IconButton(tooltip: 'Quitar', style: IconButton.styleFrom(backgroundColor: Colors.white, minimumSize: const Size(28, 28), padding: EdgeInsets.zero), iconSize: 16, onPressed: () => alCambiar([...l]..removeAt(i)), icon: const Icon(Icons.close)))])),
          SizedBox.square(dimension: 82, child: OutlinedButton(style: OutlinedButton.styleFrom(padding: EdgeInsets.zero), onPressed: () async { final r = await elegirImagenes(context, varias: true); if (r != null) alCambiar([...l, ...r]); }, child: const Icon(Icons.add_photo_alternate_outlined, semanticLabel: 'Agregar imágenes'))),
        ]));
      case TipoCampo.accion:
        final op = accionesPosibles(datos, obra.diseno), url = t.startsWith('url:'), prenda = t.startsWith('prenda:');
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Elegir(c.nombre, url ? 'url:' : (prenda ? 'prenda:' : t), {...op, 'prenda:': 'Una prenda', 'url:': 'Otra página de internet'}, (v) => alCambiar(v == 'prenda:' ? 'prenda:${datos.prendas.firstOrNull?.id ?? ''}' : v)),
          if (url) Padding(padding: const EdgeInsets.only(top: 10), child: CampoVivo(clave: '${c.clave}url', etiqueta: 'Dirección', valor: t.substring(4), ayuda: 'https://…', alCambiar: (v) => alCambiar('url:${v.trim()}'))),
          if (prenda) Padding(padding: const EdgeInsets.only(top: 10), child: Elegir('Prenda', t.substring(7), {for (final p in datos.prendas) p.id: p.nombre}, (v) => alCambiar('prenda:$v'))),
        ]);
      case TipoCampo.seleccion: return Elegir(c.nombre, t, seleccionesPosibles(datos), alCambiar);
      case TipoCampo.prenda: return Elegir(c.nombre, t, {for (final p in datos.prendas) p.id: p.nombre}, alCambiar);
      case TipoCampo.prendas:
        final ids = [for (final x in (valor as List? ?? const [])) '$x'];
        return _con('${c.nombre} (${ids.length})', Container(constraints: const BoxConstraints(maxHeight: 260), decoration: BoxDecoration(border: Border.all(color: Tinte.linea), borderRadius: BorderRadius.circular(8)), child: ListView(shrinkWrap: true, children: [for (final p in datos.prendas) CheckboxListTile(dense: true, controlAffinity: ListTileControlAffinity.leading, value: ids.contains(p.id), title: Text(p.nombre, style: const TextStyle(fontSize: 14.5)), onChanged: (v) => alCambiar(v! ? [...ids, p.id] : ([...ids]..remove(p.id))))])));
      case TipoCampo.numero: return Barrita(c.nombre, (valor is num ? valor as num : c.min).toDouble(), c.min.toDouble(), c.max.toDouble(), (v) => alCambiar(v.round()));
      case TipoCampo.opcion: return _con(c.nombre, Opciones<String>(t, c.opciones, alCambiar));
      case TipoCampo.interruptor: return Interruptor(c.nombre, valor == true, alCambiar, nota: c.ayuda);
      case TipoCampo.icono: return _con(c.nombre, Wrap(spacing: 6, runSpacing: 6, children: [if (c.def == '') IconButton.outlined(tooltip: 'Sin ícono', style: IconButton.styleFrom(minimumSize: const Size(40, 40), backgroundColor: t.isEmpty ? Tinte.chilca : null, foregroundColor: t.isEmpty ? Colors.white : Tinte.tinta, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), onPressed: () => alCambiar(''), icon: const Icon(Icons.block, size: 20)), for (final e in iconosWeb.entries) IconButton.outlined(tooltip: e.value.$1, style: IconButton.styleFrom(minimumSize: const Size(40, 40), backgroundColor: e.key == t ? Tinte.chilca : null, foregroundColor: e.key == t ? Colors.white : Tinte.tinta, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), onPressed: () => alCambiar(e.key), icon: Icon(e.value.$2, size: 20))]));
      case TipoCampo.mapa:
        final marcada = coordenadas(Alcance.de(context).web['mapa'] as String?) != null;
        return _con(c.nombre, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          OutlinedButton.icon(onPressed: () => ubicarTienda(context), icon: const Icon(Icons.add_location_alt_outlined, size: 20), label: Text(marcada ? 'Mover el pin' : 'Marcar mi tienda')), const SizedBox(height: 8), const PermisoMapa(),
        ]));
      case TipoCampo.lista: return ListaCampos(c, listaDe(valor), alCambiar, obra: obra, datos: datos);
      case TipoCampo.letra: return Elegir(c.nombre, t, {'': 'La de toda la web', for (final l in letras) l.familia: l.nombre}, (v) async { if (v!.isNotEmpty) await cargarLetras([v]); alCambiar(v); });
      case TipoCampo.fecha: return ElegirFecha(c.nombre, t, alCambiar);
      case TipoCampo.video: return SubirVideo(c.nombre, t, alCambiar, ayuda: c.ayuda);
      case TipoCampo.dibujo: return ElegirDibujo(c.nombre, t, alCambiar);
      case TipoCampo.puntos: return PuntosFoto(c.nombre, listaDe(valor), bloque?.t('imagen') ?? '', datos, alCambiar);
    }
  }
}

class ElegirFondo extends StatefulWidget {
  const ElegirFondo(this.nombre, this.v, this.tema, this.alCambiar, {super.key});
  final String nombre, v;
  final Tema tema;
  final ValueChanged<String> alCambiar;
  @override
  State<ElegirFondo> createState() => _ElegirFondoState();
}

class _ElegirFondoState extends State<ElegirFondo> {
  late bool propio = widget.v.startsWith('#');
  @override
  Widget build(BuildContext context) {
    final t = widget.tema;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.nombre, style: const TextStyle(fontWeight: FontWeight.w500)), const SizedBox(height: 8),
      Wrap(spacing: 10, runSpacing: 8, children: [
        for (final (k, n, h) in [('', 'Sin fondo', t.fondo), ('suave', 'Suave', t.suave), ('primario', 'Principal', t.primario), ('acento', 'Acento', t.acento), ('texto', 'Oscuro', t.texto)]) Tooltip(message: n, child: Semantics(button: true, selected: widget.v == k, label: n, child: InkWell(customBorder: const CircleBorder(), onTap: () { setState(() => propio = false); widget.alCambiar(k); }, child: Stack(alignment: Alignment.center, children: [Muestra(h, t: 36, elegida: widget.v == k), if (k.isEmpty) const Icon(Icons.block, size: 18, color: Tinte.tenue)])))),
        Tooltip(message: 'Otro color', child: InkWell(customBorder: const CircleBorder(), onTap: () { setState(() => propio = true); if (!widget.v.startsWith('#')) widget.alCambiar(t.primario); }, child: Container(width: 36, height: 36, decoration: BoxDecoration(shape: BoxShape.circle, color: propio ? colorDe(widget.v) : null, border: Border.all(color: propio ? Tinte.cochinilla : const Color(0xFFA9B6AF), width: propio ? 3 : 1)), child: propio ? null : const Icon(Icons.colorize, size: 18)))),
      ]),
      if (propio && widget.v.startsWith('#')) Padding(padding: const EdgeInsets.only(top: 8), child: FittedBox(child: SizedBox(width: 380, child: TonoColor(widget.v, widget.alCambiar)))),
    ]);
  }
}
