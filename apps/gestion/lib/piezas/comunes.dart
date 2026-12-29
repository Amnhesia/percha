/// Piezas que se repiten en toda la gestión.
library;

import 'package:comun/comun.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';

// ---------- Avisos ----------
void avisar(BuildContext c, String texto, {bool mal = false, SnackBarAction? accion}) {
  if (!c.mounted) return;
  final angosto = MediaQuery.sizeOf(c).width < 520;
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto), backgroundColor: mal ? Tinte.mal : null, persist: false, action: accion, duration: Duration(seconds: mal ? 7 : 4), width: angosto ? null : 460, margin: angosto ? const EdgeInsets.fromLTRB(12, 0, 12, 12) : null));
}

/// Ejecuta algo que puede fallar en el servidor y muestra el motivo. Devuelve true si salió bien.
Future<bool> intentar(BuildContext c, Future<void> Function() f, {String? listo}) async {
  try {
    await f();
    if (listo != null && c.mounted) avisar(c, listo);
    return true;
  } on ErrorServidor catch (e) {
    if (c.mounted) avisar(c, e.mensaje, mal: true);
    return false;
  }
}

Future<bool> confirmar(BuildContext c, {required String titulo, required String texto, required String si, bool peligro = false}) async =>
    await showDialog<bool>(context: c, builder: (c) => AlertDialog(title: Text(titulo), content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Text(texto)), actions: [
      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
      FilledButton(style: peligro ? FilledButton.styleFrom(backgroundColor: Tinte.mal) : null, onPressed: () => Navigator.pop(c, true), child: Text(si)),
    ])) ?? false;

/// Pide un texto (por ejemplo, el motivo de una anulación).
Future<String?> pedirTexto(BuildContext c, {required String titulo, required String etiqueta, required String si, String? ayuda, String inicial = '', int minimo = 3, bool peligro = false, int lineas = 1}) {
  final t = TextEditingController(text: inicial);
  String? error;
  return showDialog<String>(context: c, builder: (c) => StatefulBuilder(builder: (c, pintar) {
    void listo() => t.text.trim().length < minimo ? pintar(() => error = 'Escribe al menos $minimo letras') : Navigator.pop(c, t.text.trim());
    return AlertDialog(title: Text(titulo), content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (ayuda != null) Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(ayuda)),
      TextField(controller: t, autofocus: true, minLines: lineas, maxLines: lineas == 1 ? 1 : 8, decoration: InputDecoration(labelText: etiqueta, errorText: error), onSubmitted: lineas == 1 ? (_) => listo() : null),
    ])), actions: [
      TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
      FilledButton(style: peligro ? FilledButton.styleFrom(backgroundColor: Tinte.mal) : null, onPressed: listo, child: Text(si)),
    ]);
  }));
}

/// Diálogo ancho en escritorio y a pantalla completa en el celular.
Future<T?> abrirPanel<T>(BuildContext c, {required String titulo, required Widget Function(BuildContext) cuerpo, List<Widget> Function(BuildContext)? acciones, double ancho = 560, bool cerrable = true}) => showDialog<T>(
  context: c, barrierDismissible: cerrable, builder: (c) {
    final m = MediaQuery.sizeOf(c), lleno = m.width < 640;
    final hijo = Column(mainAxisSize: lleno ? MainAxisSize.max : MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(22, 14, 10, 8), child: Row(children: [
        Expanded(child: Semantics(header: true, child: Text(titulo, style: titular(21)))),
        IconButton(tooltip: 'Cerrar', onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
      ])),
      Flexible(fit: lleno ? FlexFit.tight : FlexFit.loose, child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(22, 8, 22, 22), child: cuerpo(c))),
      if (acciones != null) Container(decoration: const BoxDecoration(border: Border(top: BorderSide(color: Tinte.linea))), padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        child: Wrap(alignment: WrapAlignment.end, spacing: 10, runSpacing: 10, children: acciones(c))),
    ]);
    return lleno ? Dialog.fullscreen(child: SafeArea(child: hijo)) : Dialog(insetPadding: const EdgeInsets.all(24), child: ConstrainedBox(constraints: BoxConstraints(maxWidth: ancho, maxHeight: m.height - 48), child: hijo));
  });

// ---------- Botón que espera ----------
class BotonEspera extends StatefulWidget {
  const BotonEspera(this.texto, {super.key, required this.alTocar, this.icono, this.tenue = false, this.peligro = false, this.grande = false});
  final String texto;
  final Future<void> Function()? alTocar;
  final IconData? icono;
  final bool tenue, peligro, grande;
  @override
  State<BotonEspera> createState() => _BotonEsperaState();
}

class _BotonEsperaState extends State<BotonEspera> {
  bool ocupado = false;
  Future<void> _ir() async {
    if (ocupado) return;
    setState(() => ocupado = true);
    try {
      await widget.alTocar!();
    } on ErrorServidor catch (e) {
      if (mounted) avisar(context, e.mensaje, mal: true);
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget, al = w.alTocar == null || ocupado ? null : _ir;
    final color = w.tenue ? Tinte.tinta : Colors.white;
    final hijo = Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (ocupado) SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: w.tenue ? Tinte.chilca : color)) else if (w.icono != null) Icon(w.icono, size: 20),
      if (ocupado || w.icono != null) const SizedBox(width: 9),
      Flexible(child: Text(w.texto, textAlign: TextAlign.center)),
    ]);
    final minimo = w.grande ? const Size(64, 56) : null;
    return w.tenue
        ? OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: minimo, foregroundColor: w.peligro ? Tinte.mal : null), onPressed: al, child: hijo)
        : FilledButton(style: FilledButton.styleFrom(minimumSize: minimo, backgroundColor: w.peligro ? Tinte.mal : null, textStyle: w.grande ? const TextStyle(fontFamily: 'Archivo', fontSize: 18, fontWeight: FontWeight.w700) : null), onPressed: al, child: hijo);
  }
}

// ---------- Estructura ----------
class Pantalla extends StatelessWidget {
  const Pantalla({super.key, required this.titulo, required this.hijos, this.acciones = const [], this.ancho = 1240, this.nota});
  final String titulo;
  final String? nota;
  final List<Widget> hijos, acciones;
  final double ancho;
  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width, m = w < 640 ? 16.0 : 28.0;
    return Align(alignment: Alignment.topCenter, child: SingleChildScrollView(primary: true, padding: EdgeInsets.fromLTRB(m, w < 640 ? 18 : 28, m, 48), child: Center(child: SizedBox(width: 1240, child: Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: ancho), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 20, runSpacing: 12, children: [
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Text(titulo, style: titular(w < 640 ? 26 : 32))),
          if (nota != null) Padding(padding: const EdgeInsets.only(top: 5), child: Text(nota!, style: const TextStyle(color: Tinte.tenue))),
        ])),
        if (acciones.isNotEmpty) Wrap(spacing: 10, runSpacing: 10, children: acciones),
      ]),
      const SizedBox(height: 20),
      ...hijos,
    ])))))));
  }
}

/// Hoja blanca donde va el contenido de trabajo.
class Hoja extends StatelessWidget {
  const Hoja({super.key, this.titulo, this.nota, required this.hijo, this.accion, this.relleno = 20});
  final String? titulo, nota;
  final Widget hijo;
  final Widget? accion;
  final double relleno;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: Tinte.linea)), clipBehavior: Clip.antiAlias,
    child: Material(type: MaterialType.transparency, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (titulo != null) Padding(padding: const EdgeInsets.fromLTRB(20, 16, 14, 0), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Text(titulo!, style: titular(18))),
          if (nota != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(nota!, style: const TextStyle(color: Tinte.tenue, fontSize: 14))),
        ])),
        ?accion,
      ])),
      Padding(padding: EdgeInsets.fromLTRB(relleno, titulo == null || relleno == 0 ? relleno : 14, relleno, relleno), child: hijo),
    ])),
  );
}

class Estado extends StatelessWidget {
  const Estado(this.texto, this.clase, {super.key});
  final String texto, clase;
  @override
  Widget build(BuildContext context) {
    final (c, f) = tono(clase);
    return Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), decoration: BoxDecoration(color: f, borderRadius: BorderRadius.circular(6)),
      child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w600, color: c)));
  }
}

/// Franja con un aviso y, si hace falta, qué hacer.
class Aviso extends StatelessWidget {
  const Aviso(this.texto, {super.key, this.clase = 'alerta', this.accion, this.icono});
  final String texto, clase;
  final Widget? accion;
  final IconData? icono;
  @override
  Widget build(BuildContext context) {
    final (c, f) = tono(clase);
    return Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), decoration: BoxDecoration(color: f, borderRadius: BorderRadius.circular(8)), child: Wrap(
      alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 8, children: [
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icono ?? switch (clase) { 'bien' => Icons.check_circle_outline, 'mal' => Icons.error_outline, 'info' => Icons.info_outline, _ => Icons.priority_high }, size: 20, color: c), const SizedBox(width: 10),
          Flexible(child: Text(texto, style: TextStyle(color: Color.lerp(c, Tinte.tinta, .35), fontWeight: FontWeight.w500, height: 1.4))),
        ])),
        ?accion,
      ]));
  }
}

/// Pantalla sin datos: dice qué hacer.
class Vacio extends StatelessWidget {
  const Vacio({super.key, required this.texto, this.silueta = 'polo', this.accion});
  final String texto, silueta;
  final Widget? accion;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20), child: Column(children: [
    SizedBox(width: 92, height: 124, child: ExcludeSemantics(child: CustomPaint(painter: PintorPrenda(silueta, const Color(0xFFD3DED7), percha: const Color(0xFF8A9891))))),
    const SizedBox(height: 16),
    ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Text(texto, textAlign: TextAlign.center, style: const TextStyle(color: Tinte.tenue, fontSize: 16))),
    if (accion != null) Padding(padding: const EdgeInsets.only(top: 18), child: accion),
  ]));
}

/// Lee algo del servidor y lo muestra. Se vuelve a leer cuando cambia [vuelta].
class Leer<T> extends StatefulWidget {
  const Leer({super.key, required this.que, required this.ver, this.vuelta, this.alto = 220});
  final Future<T> Function(Sesion s) que;
  final Widget Function(BuildContext c, T datos, Future<void> Function() otraVez) ver;
  final Object? vuelta;
  final double alto;
  @override
  State<Leer<T>> createState() => LeerState<T>();
}

class LeerState<T> extends State<Leer<T>> {
  T? datos;
  String? error;
  bool leyendo = false;
  int _n = 0;

  Future<void> otraVez() async {
    final yo = ++_n;
    setState(() => leyendo = true);
    try {
      final r = await widget.que(Alcance.leer(context));
      if (mounted && yo == _n) setState(() { datos = r; error = null; });
    } on ErrorServidor catch (e) {
      if (mounted && yo == _n) setState(() => error = e.mensaje);
    }
    if (mounted && yo == _n) setState(() => leyendo = false);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) otraVez(); });
  }

  @override
  void didUpdateWidget(Leer<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.vuelta != widget.vuelta) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) otraVez(); });
  }

  @override
  Widget build(BuildContext context) {
    if (error != null && datos == null) return Padding(padding: const EdgeInsets.all(16), child: Aviso(error!, clase: 'mal', accion: TextButton(onPressed: otraVez, child: const Text('Intentar de nuevo'))));
    final d = datos;
    if (d == null) return SizedBox(height: widget.alto, child: const Center(child: CircularProgressIndicator()));
    return Stack(children: [
      AnimatedOpacity(opacity: leyendo ? .55 : 1, duration: const Duration(milliseconds: 120), child: widget.ver(context, d, otraVez)),
      if (leyendo) const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2)),
    ]);
  }
}

// ---------- Campos ----------
class Campos extends StatelessWidget {
  /// Acomoda campos en columnas de al menos [minimo] píxeles.
  const Campos(this.hijos, {super.key, this.minimo = 240, this.separa = 14});
  final List<Widget> hijos;
  final double minimo, separa;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, m) {
    final n = ((m.maxWidth + separa) / (minimo + separa)).floor().clamp(1, hijos.length);
    final w = (m.maxWidth - separa * (n - 1)) / n;
    return Wrap(spacing: separa, runSpacing: separa, children: [for (final h in hijos) SizedBox(width: h is Ancho ? m.maxWidth : w, child: h)]);
  });
}

/// Dentro de [Campos], ocupa toda la fila.
class Ancho extends StatelessWidget {
  const Ancho(this.hijo, {super.key});
  final Widget hijo;
  @override
  Widget build(BuildContext context) => hijo;
}

/// Botón dentro del campo: pone el último dígito del RUC cuando solo falta ese.
Widget? completarRuc(TextEditingController c, ValueChanged<String> alCompletar) {
  final v = rucPorCompletar(c.text);
  return v == null ? null : Padding(padding: const EdgeInsets.only(right: 6), child: TextButton(onPressed: () { c.text = v; alCompletar(v); }, child: Text('Completar con ${v[10]}')));
}

class Esperando extends StatelessWidget {
  const Esperando({super.key});
  @override
  Widget build(BuildContext context) => const Padding(padding: EdgeInsets.all(14), child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4)));
}

class CampoTexto extends StatelessWidget {
  const CampoTexto(this.etiqueta, this.control, {super.key, this.ayuda, this.error, this.teclado, this.lineas = 1, this.max, this.alCambiar, this.alEnviar, this.prefijo, this.sufijo, this.foco = false, this.activo = true, this.formatos, this.pista});
  final String etiqueta;
  final TextEditingController control;
  final String? ayuda, error, prefijo, pista;
  final TextInputType? teclado;
  final int lineas;
  final int? max;
  final ValueChanged<String>? alCambiar, alEnviar;
  final Widget? sufijo;
  final bool foco, activo;
  final List<TextInputFormatter>? formatos;
  @override
  Widget build(BuildContext context) => TextField(controller: control, enabled: activo, autofocus: foco, keyboardType: teclado, minLines: lineas, maxLines: lineas == 1 ? 1 : lineas + 6, onChanged: alCambiar, onSubmitted: alEnviar,
    inputFormatters: [if (max != null) LengthLimitingTextInputFormatter(max), ...?formatos],
    decoration: InputDecoration(labelText: etiqueta, helperText: ayuda, errorText: error, prefixText: prefijo, suffixIcon: sufijo, hintText: pista, alignLabelWithHint: lineas > 1));
}

final soloDigitos = [FilteringTextInputFormatter.digitsOnly];
final soloMonto = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];

class CampoMonto extends StatelessWidget {
  const CampoMonto(this.etiqueta, this.control, {super.key, this.ayuda, this.error, this.alCambiar, this.alEnviar, this.foco = false});
  final String etiqueta;
  final TextEditingController control;
  final String? ayuda, error;
  final ValueChanged<String>? alCambiar, alEnviar;
  final bool foco;
  @override
  Widget build(BuildContext context) => CampoTexto(etiqueta, control, ayuda: ayuda, error: error, prefijo: 'S/ ', teclado: const TextInputType.numberWithOptions(decimal: true), formatos: soloMonto, alCambiar: alCambiar, alEnviar: alEnviar, foco: foco);
}

class CampoClave extends StatefulWidget {
  const CampoClave(this.etiqueta, this.control, {super.key, this.ayuda, this.error, this.alEnviar, this.nueva = false});
  final String etiqueta;
  final TextEditingController control;
  final String? ayuda, error;
  final ValueChanged<String>? alEnviar;
  final bool nueva;
  @override
  State<CampoClave> createState() => _CampoClaveState();
}

class _CampoClaveState extends State<CampoClave> {
  bool ver = false;
  @override
  Widget build(BuildContext context) => TextField(controller: widget.control, obscureText: !ver, onSubmitted: widget.alEnviar, autofillHints: [widget.nueva ? AutofillHints.newPassword : AutofillHints.password],
    decoration: InputDecoration(labelText: widget.etiqueta, helperText: widget.ayuda, errorText: widget.error,
      suffixIcon: IconButton(tooltip: ver ? 'Ocultar la contraseña' : 'Ver la contraseña', onPressed: () => setState(() => ver = !ver), icon: Icon(ver ? Icons.visibility_off_outlined : Icons.visibility_outlined))));
}

class Elegir<T> extends StatelessWidget {
  const Elegir(this.etiqueta, this.valor, this.opciones, this.alElegir, {super.key, this.ayuda});
  final String etiqueta;
  final T? valor;
  final Map<T, String> opciones;
  final ValueChanged<T?>? alElegir;
  final String? ayuda;
  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(labelText: etiqueta, helperText: ayuda, contentPadding: const EdgeInsets.fromLTRB(14, 4, 8, 4)), isEmpty: !opciones.containsKey(valor),
    child: DropdownButtonHideUnderline(child: DropdownButton<T>(value: opciones.containsKey(valor) ? valor : null, isExpanded: true, borderRadius: BorderRadius.circular(8), dropdownColor: Colors.white,
      style: const TextStyle(fontFamily: 'Archivo', fontSize: 16, color: Tinte.tinta), items: [for (final e in opciones.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))], onChanged: alElegir)));
}

/// Opciones excluyentes en botones; pasan a otra línea si no entran.
class Opciones<T> extends StatelessWidget {
  const Opciones(this.valor, this.opciones, this.alElegir, {super.key});
  final T valor;
  final Map<T, String> opciones;
  final ValueChanged<T>? alElegir;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
    for (final e in opciones.entries) ChoiceChip(label: Text(e.value), selected: e.key == valor, showCheckmark: false, labelStyle: TextStyle(fontFamily: 'Archivo', fontSize: 14, fontWeight: FontWeight.w600, color: e.key == valor ? Colors.white : Tinte.tinta),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9), onSelected: alElegir == null ? null : (_) => alElegir!(e.key)),
  ]);
}

class Interruptor extends StatelessWidget {
  const Interruptor(this.titulo, this.valor, this.alCambiar, {super.key, this.nota});
  final String titulo;
  final String? nota;
  final bool valor;
  final ValueChanged<bool>? alCambiar;
  @override
  Widget build(BuildContext context) => SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w500)), subtitle: nota == null ? null : Text(nota!, style: const TextStyle(color: Tinte.tenue, fontSize: 14)), value: valor, onChanged: alCambiar);
}

class CampoFecha extends StatelessWidget {
  const CampoFecha(this.etiqueta, this.valor, this.alElegir, {super.key, this.vacio = 'Sin fecha', this.desde, this.quitar = false});
  final String etiqueta, vacio;
  final DateTime? valor, desde;
  final ValueChanged<DateTime?> alElegir;
  final bool quitar;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: () async {
      final h = hoyLima(), d = await showDatePicker(context: context, initialDate: valor ?? h, firstDate: desde ?? DateTime(2020), lastDate: DateTime(h.year + 6));
      if (d != null) alElegir(DateTime.utc(d.year, d.month, d.day));
    },
    child: InputDecorator(decoration: InputDecoration(labelText: etiqueta, suffixIcon: quitar && valor != null ? IconButton(tooltip: 'Quitar la fecha', onPressed: () => alElegir(null), icon: const Icon(Icons.close)) : const Icon(Icons.calendar_today_outlined, size: 20)),
      child: Text(valor == null ? vacio : fecha(valor!), style: TextStyle(fontSize: 16, color: valor == null ? Tinte.tenue : Tinte.tinta))));
}

class Buscador extends StatefulWidget {
  const Buscador(this.pista, this.alCambiar, {super.key, this.ancho = 340});
  final String pista;
  final ValueChanged<String> alCambiar;
  final double ancho;
  @override
  State<Buscador> createState() => _BuscadorState();
}

class _BuscadorState extends State<Buscador> {
  final t = TextEditingController();
  @override
  Widget build(BuildContext context) => ConstrainedBox(constraints: BoxConstraints(maxWidth: widget.ancho), child: TextField(controller: t, onChanged: (v) { setState(() {}); widget.alCambiar(v); },
    decoration: InputDecoration(hintText: widget.pista, prefixIcon: const Icon(Icons.search), isDense: true, suffixIcon: t.text.isEmpty ? null : IconButton(tooltip: 'Borrar', icon: const Icon(Icons.close), onPressed: () { t.clear(); setState(() {}); widget.alCambiar(''); }))));
}

/// Una fila de datos: en pantallas anchas se reparte en columnas; en el celular se apila.
class Fila extends StatelessWidget {
  const Fila({super.key, required this.celdas, this.alTocar, this.antes, this.despues});
  final List<Widget> celdas;
  final Widget? antes, despues;
  final VoidCallback? alTocar;
  @override
  Widget build(BuildContext context) => InkWell(onTap: alTocar, child: Container(decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tinte.linea))), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12), child: LayoutBuilder(builder: (_, m) {
    final angosto = m.maxWidth < 620;
    return Row(children: [
      if (antes != null) ...[antes!, const SizedBox(width: 14)],
      Expanded(child: angosto ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 5, children: celdas) : Row(children: [for (var i = 0; i < celdas.length; i++) Expanded(flex: i == 0 ? 5 : 3, child: Padding(padding: EdgeInsets.only(left: i == 0 ? 0 : 14), child: Align(alignment: Alignment.centerLeft, child: celdas[i])))])),
      if (despues != null) ...[const SizedBox(width: 8), despues!],
    ]);
  })));
}

class Dos extends StatelessWidget {
  /// Texto principal y uno secundario debajo.
  const Dos(this.uno, this.dos, {super.key, this.derecha = false});
  final String uno;
  final String? dos;
  final bool derecha;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: derecha ? CrossAxisAlignment.end : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
    Text(uno, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.3, fontFeatures: cifras)),
    if ((dos ?? '').isNotEmpty) Text(dos!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: Tinte.tenue, height: 1.35, fontFeatures: cifras)),
  ]);
}

/// Etiqueta a la izquierda y valor a la derecha.
class Renglon extends StatelessWidget {
  const Renglon(this.nombre, this.valor, {super.key, this.fuerte = false, this.color});
  final String nombre, valor;
  final bool fuerte;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final e = TextStyle(fontWeight: fuerte ? FontWeight.w700 : FontWeight.w400, fontSize: fuerte ? 17 : 15, color: color ?? (fuerte ? Tinte.tinta : Tinte.tenue), fontFeatures: cifras);
    final monto = Text(valor, textAlign: TextAlign.right, softWrap: valor.length > 14, style: e.copyWith(color: color ?? Tinte.tinta));          // un precio no se parte en dos líneas
    return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Flexible(flex: nombre.length.clamp(8, 48), child: Text(nombre, style: e)), const SizedBox(width: 14), if (valor.length <= 14) monto else Flexible(flex: valor.length.clamp(8, 48), child: monto)]));
  }
}

class Muestra extends StatelessWidget {
  /// Círculo de color de tela.
  const Muestra(this.hex, {super.key, this.t = 20, this.elegida = false});
  final String hex;
  final double t;
  final bool elegida;
  @override
  Widget build(BuildContext context) => Container(width: t, height: t, decoration: BoxDecoration(shape: BoxShape.circle, color: colorDe(hex), border: Border.all(color: elegida ? Tinte.cochinilla : Colors.black26, width: elegida ? 3 : 1)));
}

Future<void> copiar(BuildContext c, String texto, String listo) async {
  await Clipboard.setData(ClipboardData(text: texto));
  if (c.mounted) avisar(c, listo);
}
