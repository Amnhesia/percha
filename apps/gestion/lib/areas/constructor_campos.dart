/// Controles de los cuadros que necesitan algo más que una caja de texto: videos, dibujos, fechas, puntos sobre una foto y listas.
library;

import 'package:comun/comun.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../obra.dart';
import '../piezas/comunes.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import 'constructor_panel.dart';

// ---------- Videos ----------
const pesoVideo = 8 * 1024 * 1024, videosPorTienda = 3;

/// Reconoce el archivo por sus primeros bytes, no por su nombre. Devuelve (tipo, extensión).
(String, String)? tipoVideo(Uint8List b) {
  if (b.length < 12) return null;
  if (b[0] == 0x1A && b[1] == 0x45 && b[2] == 0xDF && b[3] == 0xA3) return ('video/webm', 'webm');
  if (String.fromCharCodes(b.sublist(4, 8)) != 'ftyp') return null;
  return String.fromCharCodes(b.sublist(8, 10)) == 'qt' ? null : ('video/mp4', 'mp4');
}

class SubirVideo extends StatefulWidget {
  const SubirVideo(this.nombre, this.valor, this.alCambiar, {super.key, this.ayuda});
  final String nombre, valor;
  final String? ayuda;
  final ValueChanged<String> alCambiar;
  @override
  State<SubirVideo> createState() => _SubirVideoState();
}

class _SubirVideoState extends State<SubirVideo> {
  Future<void> _elegir() async {
    final s = Alcance.leer(context);
    final r = await abrirPanel<String>(context, titulo: 'Tus videos', ancho: 560, cuerpo: (_) => _Videos(s));
    if (r != null && mounted) widget.alCambiar(r);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text(widget.nombre, style: const TextStyle(fontWeight: FontWeight.w500)), const SizedBox(height: 8),
    if (widget.valor.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(height: 130, child: VideoPropio(widget.valor, key: ValueKey(widget.valor), contener: true)))),
    Wrap(spacing: 8, runSpacing: 8, children: [OutlinedButton.icon(onPressed: _elegir, icon: const Icon(Icons.video_library_outlined, size: 19), label: Text(widget.valor.isEmpty ? 'Elegir o subir' : 'Cambiar')), if (widget.valor.isNotEmpty) TextButton(onPressed: () => widget.alCambiar(''), child: const Text('Quitar'))]),
    if (widget.ayuda != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(widget.ayuda!, style: const TextStyle(fontSize: 13.5, color: Tinte.tenue))),
  ]);
}

class _Videos extends StatefulWidget {
  const _Videos(this.s);
  final Sesion s;
  @override
  State<_Videos> createState() => _VideosState();
}

class _VideosState extends State<_Videos> {
  List<String>? l;
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addPostFrameCallback((_) => _leer()); }
  Future<void> _leer() async { await intentar(context, () async => l = await widget.s.s.archivos('${widget.s.id}/web', videos: true)); if (mounted) setState(() => l ??= []); }

  Future<void> _subir() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['mp4', 'webm', 'mov', 'm4v']);
    if (f == null) return;
    final peso = await f.length() ?? 0;
    if (peso > pesoVideo) throw ErrorServidor('Pesa ${(peso / 1048576).toStringAsFixed(1)} MB y el máximo es 8 MB. Córtalo, o súbelo a YouTube o TikTok y pega su enlace.');
    final b = await f.readAsBytes(), t = b.length > pesoVideo ? null : tipoVideo(b);
    if (t == null) throw ErrorServidor('Ese video no se ve en todos los celulares. Guárdalo como MP4 y vuelve a subirlo.');
    final ruta = '${widget.s.id}/web/${nuevoId()}${nuevoId()}.${t.$2}';
    await widget.s.s.subir(ruta, b, t.$1);
    if (mounted) Navigator.of(context).pop(ruta);
  }

  @override
  Widget build(BuildContext context) {
    final lleno = (l?.length ?? 0) >= videosPorTienda;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Hasta 8 MB cada uno: unos 20 a 30 segundos. Para videos más largos, pega el enlace de YouTube, TikTok, Instagram o Facebook.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
      if (l == null) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator())) else ...[
        for (final v in l!) Padding(padding: const EdgeInsets.only(bottom: 14), child: Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 170, height: 110, child: VideoPropio(v, contener: true))), const SizedBox(width: 14),
          Expanded(child: Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(onPressed: () => Navigator.pop(context, v), child: const Text('Usar')),
            TextButton(onPressed: () async {
              if (!await confirmar(context, titulo: '¿Borrar el video?', texto: 'Si lo usas en algún cuadro de tu web, ese cuadro se quedará sin video.', si: 'Borrar', peligro: true) || !context.mounted) return;
              if (await intentar(context, () => widget.s.s.borrarArchivos([v], videos: true)) && mounted) setState(() => l!.remove(v));
            }, child: const Text('Borrar')),
          ])),
        ])),
        if (lleno) const Aviso('Ya tienes 3 videos, que es el máximo. Borra uno para subir otro.') else BotonEspera('Subir un video (${l!.length} de $videosPorTienda)', icono: Icons.upload_outlined, alTocar: _subir),
      ],
    ]);
  }
}

// ---------- Dibujos ----------
class ElegirDibujo extends StatelessWidget {
  const ElegirDibujo(this.nombre, this.valor, this.alCambiar, {super.key});
  final String nombre, valor;
  final ValueChanged<String> alCambiar;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text(nombre, style: const TextStyle(fontWeight: FontWeight.w500)), const SizedBox(height: 8),
    Wrap(spacing: 6, runSpacing: 6, children: [for (final e in {'': 'Ninguno', ...siluetas}.entries) Tooltip(message: e.value, child: Semantics(button: true, selected: e.key == valor, label: e.value, excludeSemantics: true, child: InkWell(onTap: () => alCambiar(e.key), borderRadius: BorderRadius.circular(8), child: Container(width: 46, height: 46, padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: e.key == valor ? Tinte.cochinilla : Tinte.linea, width: e.key == valor ? 2.5 : 1)), child: e.key.isEmpty ? const Icon(Icons.block, size: 20, color: Tinte.tenue) : CustomPaint(painter: PintorPrenda(e.key, Tinte.chilca)))))) ]),
  ]);
}

// ---------- Fecha y hora ----------
class ElegirFecha extends StatelessWidget {
  const ElegirFecha(this.nombre, this.valor, this.alCambiar, {super.key});
  final String nombre, valor;
  final ValueChanged<String> alCambiar;

  static String _t(DateTime d) => d.toIso8601String().substring(0, 16);
  @override
  Widget build(BuildContext context) {
    final v = DateTime.tryParse(valor), hoy = DateTime.now();
    DateTime fin(DateTime d) => DateTime(d.year, d.month, d.day, 23, 59);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(nombre, style: const TextStyle(fontWeight: FontWeight.w500)), const SizedBox(height: 8),
      OutlinedButton.icon(icon: const Icon(Icons.event_outlined, size: 20), label: Text(v == null ? 'Elegir fecha y hora' : '${v.day}/${v.month}/${v.year}, ${'${v.hour}'.padLeft(2, '0')}:${'${v.minute}'.padLeft(2, '0')}'), onPressed: () async {
        final d = await showDatePicker(context: context, firstDate: hoy, lastDate: hoy.add(const Duration(days: 400)), initialDate: v != null && v.isAfter(hoy) ? v : hoy.add(const Duration(days: 7)));
        if (d == null || !context.mounted) return;
        final h = await showTimePicker(context: context, initialTime: v == null ? const TimeOfDay(hour: 23, minute: 59) : TimeOfDay.fromDateTime(v));
        if (h != null) alCambiar(_t(DateTime(d.year, d.month, d.day, h.hour, h.minute)));
      }),
      const SizedBox(height: 8),
      Wrap(spacing: 6, children: [for (final (n, d) in [('En 3 días', fin(hoy.add(const Duration(days: 3)))), ('En una semana', fin(hoy.add(const Duration(days: 7)))), ('Fin de mes', fin(DateTime(hoy.year, hoy.month + 1, 0)))]) ActionChip(label: Text(n), onPressed: () => alCambiar(_t(d)))]),
    ]);
  }
}

// ---------- Puntos sobre una foto ----------
class PuntosFoto extends StatefulWidget {
  const PuntosFoto(this.nombre, this.items, this.foto, this.datos, this.alCambiar, {super.key});
  final String nombre, foto;
  final List<Mapa> items;
  final DatosTienda datos;
  final ValueChanged<List<Mapa>> alCambiar;
  @override
  State<PuntosFoto> createState() => _PuntosFotoState();
}

class _PuntosFotoState extends State<PuntosFoto> {
  int? sel;
  @override
  Widget build(BuildContext context) {
    final l = widget.items;
    if (widget.foto.isEmpty) return Text('Elige primero la imagen. Después toca sobre ella para marcar cada prenda.', style: const TextStyle(color: Tinte.tenue));
    void mover(int i, Offset p, Size z) => widget.alCambiar([for (final (j, y) in l.indexed) j == i ? {...y, 'x': (p.dx / z.width * 100).clamp(0, 100).round(), 'y': (p.dy / z.height * 100).clamp(0, 100).round()} : y]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.nombre, style: const TextStyle(fontWeight: FontWeight.w500)), const SizedBox(height: 4), const Text('Toca la foto para agregar un punto. Arrástralo para moverlo.', style: TextStyle(fontSize: 13.5, color: Tinte.tenue)), const SizedBox(height: 8),
      FotoMedida(widget.foto, construir: (_, r) => AspectRatio(aspectRatio: r, child: LayoutBuilder(builder: (_, m) {
        final z = m.biggest;
        return GestureDetector(onTapUp: (d) {
          if (l.length >= 8 || widget.datos.prendas.isEmpty) return;
          setState(() => sel = l.length);
          widget.alCambiar([...l, {'prenda_id': widget.datos.prendas.first.id, 'x': (d.localPosition.dx / z.width * 100).round(), 'y': (d.localPosition.dy / z.height * 100).round()}]);
        }, child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(Archivos.url(widget.foto), fit: BoxFit.cover, semanticLabel: 'Foto para marcar prendas', errorBuilder: (_, _, _) => const ColoredBox(color: Tinte.fondo)))),
          for (final (i, x) in l.indexed) Positioned(left: z.width * decimal(x['x'] ?? 50) / 100 - 16, top: z.height * decimal(x['y'] ?? 50) / 100 - 16, child: GestureDetector(
            onTap: () => setState(() => sel = i), onPanStart: (_) => setState(() => sel = i),
            onPanUpdate: (d) => mover(i, Offset(z.width * decimal(x['x'] ?? 50) / 100 + d.delta.dx, z.height * decimal(x['y'] ?? 50) / 100 + d.delta.dy), z),
            child: CircleAvatar(radius: 16, backgroundColor: sel == i ? Tinte.cochinilla : Tinte.chilca, child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700))))),
        ]));
      }))),
      const SizedBox(height: 12),
      for (final (i, x) in l.indexed) Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Elegir('Punto ${i + 1}', '${x['prenda_id'] ?? ''}', {for (final p in widget.datos.prendas) p.id: p.nombre}, (v) => widget.alCambiar([for (final (j, y) in l.indexed) j == i ? {...y, 'prenda_id': v} : y]))),
        IconButton(tooltip: 'Quitar el punto ${i + 1}', onPressed: () { setState(() => sel = null); widget.alCambiar([...l]..removeAt(i)); }, icon: const Icon(Icons.delete_outline, size: 20)),
      ])),
    ]);
  }
}

// ---------- Listas ----------
/// Elementos que se abren de a uno, para no llenar el panel.
class ListaCampos extends StatefulWidget {
  const ListaCampos(this.c, this.items, this.alCambiar, {super.key, required this.obra, required this.datos});
  final Campo c;
  final List<Mapa> items;
  final ValueChanged<List<Mapa>> alCambiar;
  final Obra obra;
  final DatosTienda datos;
  @override
  State<ListaCampos> createState() => _ListaCamposState();
}

class _ListaCamposState extends State<ListaCampos> {
  late int abierto = widget.items.length == 1 ? 0 : -1;

  String _nombre(Mapa x, int i) {
    for (final s in widget.c.sub) { if (s.tipo == TipoCampo.texto || s.tipo == TipoCampo.parrafo) { final t = '${x[s.clave] ?? ''}'.trim().replaceAll('\n', ' '); if (t.isNotEmpty) return t; } }
    return 'Sin texto (${i + 1})';
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.items, corta = widget.c.sub.length <= 2;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.c.nombre, style: const TextStyle(fontWeight: FontWeight.w500)), const SizedBox(height: 8),
      for (final (i, x) in l.indexed) Container(margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(border: Border.all(color: abierto == i ? Tinte.chilca : Tinte.linea), borderRadius: BorderRadius.circular(8)), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(onTap: corta ? null : () => setState(() => abierto = abierto == i ? -1 : i), child: Padding(padding: const EdgeInsets.only(left: 12), child: Row(children: [
          Expanded(child: Text(corta ? '${i + 1}' : _nombre(x, i), maxLines: 1, overflow: TextOverflow.ellipsis, style: titular(15))),
          IconButton(tooltip: 'Subir', visualDensity: VisualDensity.compact, onPressed: i == 0 ? null : () { widget.alCambiar([...l]..removeAt(i)..insert(i - 1, x)); setState(() => abierto = abierto == i ? i - 1 : (abierto == i - 1 ? i : abierto)); }, icon: const Icon(Icons.arrow_upward, size: 18)),
          IconButton(tooltip: 'Quitar', visualDensity: VisualDensity.compact, onPressed: () { widget.alCambiar([...l]..removeAt(i)); setState(() => abierto = -1); }, icon: const Icon(Icons.delete_outline, size: 18)),
          if (!corta) Padding(padding: const EdgeInsets.only(right: 8), child: Icon(abierto == i ? Icons.expand_less : Icons.expand_more, size: 20)),
        ]))),
        if (corta || abierto == i) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 4), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final s in widget.c.sub) if (s.visible(Bloque(id: '', tipo: '', p: x))) Padding(padding: const EdgeInsets.only(bottom: 12), child: ControlCampo(key: ValueKey('$i/${s.clave}'), s, x[s.clave] ?? s.def, (v) => widget.alCambiar([for (final (j, y) in l.indexed) j == i ? {...y, s.clave: v} : y]), obra: widget.obra, datos: widget.datos)),
        ])),
      ])),
      if (l.length < 12) OutlinedButton.icon(onPressed: () { widget.alCambiar([...l, {for (final s in widget.c.sub) if (s.tipo != TipoCampo.interruptor) s.clave: s.def ?? (s.tipo == TipoCampo.icono ? 'corazon' : '')}]); setState(() => abierto = l.length); }, icon: const Icon(Icons.add, size: 19), label: const Text('Agregar')),
    ]);
  }
}
