/// Elegir fotos del equipo, achicarlas y subirlas.
library;

import 'package:comun/comun.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import 'comunes.dart';

class ImagenLista {
  const ImagenLista(this.bytes, this.tipo, this.extension);
  final Uint8List bytes;
  final String tipo, extension;
}

/// Lado mayor de hasta [lado] px. Las fotos salen en JPEG; los logos con fondo transparente se quedan en PNG.
ImagenLista achicar((Uint8List, int, bool) a) {
  final (bytes, lado, transparente) = a;
  final deco = img.findDecoderForData(bytes);
  final original = deco?.decode(bytes);
  if (deco == null || original == null) throw const FormatException('imagen');
  final ext = switch (deco.format) { img.ImageFormat.png => 'png', img.ImageFormat.webp => 'webp', img.ImageFormat.jpg => 'jpg', _ => '' };
  final grande = original.width > lado || original.height > lado, conAlfa = original.hasAlpha && original.any((p) => p.a < p.maxChannelValue);
  if (!grande && bytes.length < 250 * 1024 && ext.isNotEmpty && !(transparente && ext == 'webp')) return ImagenLista(bytes, ext == 'jpg' ? 'image/jpeg' : 'image/$ext', ext);
  var r = img.bakeOrientation(original);
  if (grande) r = r.width >= r.height ? img.copyResize(r, width: lado, interpolation: img.Interpolation.average) : img.copyResize(r, height: lado, interpolation: img.Interpolation.average);
  if (transparente && conAlfa) return ImagenLista(img.encodePng(r), 'image/png', 'png');
  if (r.hasAlpha) r = img.compositeImage(img.Image(width: r.width, height: r.height)..clear(img.ColorRgb8(255, 255, 255)), r);
  return ImagenLista(img.encodeJpg(r, quality: 82), 'image/jpeg', 'jpg');
}

/// Abre el selector de archivos y sube cada imagen a la carpeta de la tienda. Devuelve sus rutas.
Future<List<String>> subirImagenes(Sesion s, {required String carpeta, int lado = 1400, bool transparente = false, bool varias = true, void Function(int hechas, int total)? avance}) async {
  final List<PlatformFile> elegidas;
  if (varias) {
    elegidas = await FilePicker.pickFiles(type: FileType.image);
  } else {
    final f = await FilePicker.pickFile(type: FileType.image);
    elegidas = [?f];
  }
  final rutas = <String>[];
  for (final (i, f) in elegidas.indexed) {
    avance?.call(i, elegidas.length);
    final bytes = await f.readAsBytes();
    if (bytes.length > 25 * 1024 * 1024) throw ErrorServidor('"${f.name}" pesa más de 25 MB. Usa una foto más liviana.');
    final ImagenLista l;
    try {
      l = await compute(achicar, (bytes, lado, transparente));
    } catch (_) {
      throw ErrorServidor('"${f.name}" no se puede leer. Usa una imagen JPG, PNG o WebP.');
    }
    final ruta = '${s.id}/$carpeta/${nuevoId()}${nuevoId()}.${l.extension}';
    await s.s.subir(ruta, l.bytes, l.tipo);
    rutas.add(ruta);
  }
  return rutas;
}

/// Biblioteca: lo que ya subió la tienda, las fotos de sus prendas y el botón para subir más.
Future<List<String>?> elegirImagenes(BuildContext c, {bool varias = false}) => abrirPanel<List<String>>(c, titulo: varias ? 'Elige las imágenes' : 'Elige una imagen', ancho: 860, cuerpo: (_) => _Biblioteca(varias));

class _Biblioteca extends StatefulWidget {
  const _Biblioteca(this.varias);
  final bool varias;
  @override
  State<_Biblioteca> createState() => _BibliotecaState();
}

class _BibliotecaState extends State<_Biblioteca> {
  final marcadas = <String>[];
  List<String>? propias;
  String avance = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _leer());
  }

  Future<void> _leer() async {
    final s = Alcance.leer(context);
    await intentar(context, () async => propias = await s.s.archivos('${s.id}/web'));
    if (mounted) setState(() => propias ??= []);
  }

  void _tocar(String r) {
    if (!widget.varias) return Navigator.pop(context, [r]);
    setState(() => marcadas.contains(r) ? marcadas.remove(r) : marcadas.add(r));
  }

  Widget _cuadro(String r, {bool borrable = false}) => SizedBox.square(dimension: 132, child: Stack(fit: StackFit.expand, children: [
    Material(color: Tinte.fondo, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: marcadas.contains(r) ? Tinte.cochinilla : Tinte.linea, width: marcadas.contains(r) ? 3 : 1)), clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: () => _tocar(r), child: Image.network(Archivos.url(r), fit: BoxFit.cover, semanticLabel: 'Imagen de tu biblioteca', errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined)))),
    if (marcadas.contains(r)) Positioned(left: 6, top: 6, child: CircleAvatar(radius: 13, backgroundColor: Tinte.cochinilla, child: Text('${marcadas.indexOf(r) + 1}', style: const TextStyle(fontSize: 13, color: Colors.white)))),
    if (borrable) Positioned(right: 2, top: 2, child: IconButton(tooltip: 'Borrar esta imagen', style: IconButton.styleFrom(backgroundColor: Colors.white70, minimumSize: const Size(34, 34)), iconSize: 18, icon: const Icon(Icons.delete_outline), onPressed: () async {
      if (!await confirmar(context, titulo: '¿Borrar la imagen?', texto: 'Si la usas en algún cuadro de tu web, ese cuadro se quedará sin imagen.', si: 'Borrar', peligro: true) || !mounted) return;
      final s = Alcance.leer(context);
      if (await intentar(context, () => s.s.borrarArchivos([r])) && mounted) setState(() { propias!.remove(r); marcadas.remove(r); });
    })),
  ]));

  @override
  Widget build(BuildContext context) {
    final s = Alcance.leer(context), dePrendas = [for (final p in s.prendas) for (final f in p.fotos) f.path];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        BotonEspera(avance.isEmpty ? 'Subir desde este equipo' : avance, icono: Icons.upload_outlined, alTocar: () async {
          final r = await subirImagenes(s, carpeta: 'web', lado: 1800, transparente: true, varias: widget.varias, avance: (h, t) => setState(() => avance = t > 1 ? 'Subiendo ${h + 1} de $t' : 'Subiendo'));
          if (!mounted) return;
          setState(() => avance = '');
          if (r.isEmpty) return;
          if (!widget.varias) return Navigator.of(this.context).pop(r);
          setState(() { propias = [...r, ...?propias]; marcadas.addAll(r); });
        }),
        const Spacer(),
        if (widget.varias) FilledButton(onPressed: marcadas.isEmpty ? null : () => Navigator.pop(context, marcadas), child: Text('Usar ${marcadas.length}')),
      ]),
      const SizedBox(height: 18),
      if (propias == null) const SizedBox(height: 140, child: Center(child: CircularProgressIndicator()))
      else if (propias!.isEmpty && dePrendas.isEmpty) const Text('Todavía no hay imágenes. Sube tu logo, fotos de la tienda o de tus prendas.', style: TextStyle(color: Tinte.tenue))
      else ...[
        if (propias!.isNotEmpty) ...[Text('Tus imágenes', style: titular(16)), const SizedBox(height: 10), Wrap(spacing: 10, runSpacing: 10, children: [for (final r in propias!) _cuadro(r, borrable: true)]), const SizedBox(height: 22)],
        if (dePrendas.isNotEmpty) ...[Text('Fotos de tus prendas', style: titular(16)), const SizedBox(height: 10), Wrap(spacing: 10, runSpacing: 10, children: [for (final r in dePrendas) _cuadro(r)])],
      ],
    ]);
  }
}
