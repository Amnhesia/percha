/// Mi web: estado de la publicación, diseño y el check que autoriza cada prenda.
library;

import 'package:comun/comun.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/matriz.dart' show CurvaTallas;
import '../sesion.dart';
import '../tema.dart';
import 'constructor.dart' show FaltaGestion, publicarWeb;
import 'hoy.dart' show pasosMarcha;
import 'prendas.dart' show CheckWeb;
import 'vender.dart' show PrecioPrendaTexto;

class PantallaWeb extends StatefulWidget {
  const PantallaWeb({super.key});
  @override
  State<PantallaWeb> createState() => _PantallaWebState();
}

class _PantallaWebState extends State<PantallaWeb> {
  String ver = 'pendiente', busca = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && !Alcance.leer(context).prendas.any((p) => p.webEstado == 'pendiente')) setState(() => ver = 'publicada'); });
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    if (!s.gestionLista) return const SingleChildScrollView(child: FaltaGestion());
    final hay = s.web['borrador'] != null, faltan = [for (final x in listaDe(s.marcha['web'])) if (x['hecho'] != true) x], enlace = s.enlaceWeb();
    final (estado, clase) = s.enLinea ? (s.cambiosSinPublicar ? ('En línea, con cambios sin publicar', 'alerta') : ('En línea', 'bien')) : ('Todavía no está en línea', 'info');
    final diseno = hay ? Diseno.de(Mapa.from(s.web['borrador'] as Map)) : null;
    final portada = Hoja(relleno: 0, hijo: LayoutBuilder(builder: (_, m) {
      final angosto = m.maxWidth < 760;
      final vista = SizedBox(height: angosto ? 210 : 330, child: diseno == null
        ? const ColoredBox(color: Tinte.chilca, child: Padding(padding: EdgeInsets.all(34), child: CustomPaint(size: Size.infinite, painter: PintorPrenda('polera', Tinte.qolle, percha: Color(0xFFC5D3CB)))))
        : Semantics(button: true, label: 'Editar el diseño', child: InkWell(onTap: () => context.go('/web/diseno'), child: _Vista(diseno, s.datosWeb(todas: s.datosWeb().prendas.isEmpty)))));
      final texto = Padding(padding: const EdgeInsets.all(24), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
        Estado(estado, clase), const SizedBox(height: 12), Text('${s.tienda!['nombre']}', style: titular(30)), const SizedBox(height: 4),
        SelectableText(enlace, style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 18),
        Wrap(spacing: 10, runSpacing: 10, children: [
          FilledButton.icon(onPressed: () => context.go('/web/diseno'), icon: const Icon(Icons.dashboard_customize_outlined, size: 20), label: Text(hay ? 'Editar el diseño' : 'Elegir una plantilla')),
          if (hay) OutlinedButton.icon(onPressed: () => publicarWeb(context), icon: const Icon(Icons.public, size: 20), label: Text(s.enLinea ? 'Publicar cambios' : 'Publicar')),
          if (s.enLinea) OutlinedButton(onPressed: () => s.abrir(Uri.parse(enlace)), child: const Text('Ver mi web')), if (s.enLinea) OutlinedButton(onPressed: () => copiar(context, enlace, 'Enlace copiado'), child: const Text('Copiar enlace')),
          if (s.enLinea) TextButton(onPressed: () async { if (await confirmar(context, titulo: '¿Sacar la web de línea?', texto: 'Nadie podrá verla ni pedir hasta que la publiques otra vez. No se borra nada.', si: 'Sacar de línea', peligro: true) && context.mounted) await intentar(context, () => s.publicar(enLinea: false), listo: 'Web fuera de línea'); }, child: const Text('Sacar de línea')),
        ]),
        for (final x in faltan) Padding(padding: const EdgeInsets.only(top: 12), child: InkWell(onTap: () => context.go(pasosMarcha[x['clave']]!.$3), child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.radio_button_unchecked, size: 20, color: Tinte.cochinilla), const SizedBox(width: 9), Flexible(child: Text('Falta: ${pasosMarcha[x['clave']]!.$1.toLowerCase()}', style: const TextStyle(fontWeight: FontWeight.w600)))]))),
      ]));
      return angosto ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [vista, texto]) : IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(flex: 6, child: vista), Expanded(flex: 6, child: texto)]));
    }));
    int n(String e) => s.prendas.where((p) => p.webEstado == e).length;
    final l = [for (final p in s.prendas) if (p.webEstado == ver && coincide('${p.nombre} ${p.codigo}', busca)) p];
    return Pantalla(titulo: 'Mi web', hijos: [
      portada, const SizedBox(height: 26),
      Text('Prendas en la web', style: titular(23)), const SizedBox(height: 4), const Text('Lo que agregas en Prendas espera aquí tu autorización. Marca el check y aparece en la web al instante; quítalo y desaparece.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
      Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Opciones(ver, {'pendiente': 'Por autorizar (${n('pendiente')})', 'publicada': 'En la web (${n('publicada')})', 'oculta': 'Ocultas (${n('oculta')})'}, (v) => setState(() => ver = v)), Buscador('Buscar', (v) => setState(() => busca = v), ancho: 240),
        if (ver != 'publicada' && l.length > 1) BotonEspera('Autorizar las ${l.length}', icono: Icons.done_all, alTocar: () async {
          if (!await confirmar(context, titulo: '¿Autorizar ${l.length} prendas?', texto: 'Se verán en tu web apenas esté publicada.', si: 'Autorizar')) return;
          for (final p in l) { await s.s.actualizar('prendas', {'web_estado': 'publicada'}, {'id': p.id}); }
          await s.refrescarPrendas();
        }),
      ]),
      const SizedBox(height: 14),
      Hoja(relleno: 0, hijo: l.isEmpty ? Vacio(silueta: 'camisa', texto: switch (ver) { 'pendiente' => 'Nada por autorizar.', 'publicada' => 'Todavía no autorizas ninguna prenda.', _ => 'No hay prendas ocultas.' }) : Column(children: [
        for (final p in l) Fila(key: ValueKey(p.id), alTocar: () => context.go('/prendas/${p.id}'), antes: ClipRRect(borderRadius: BorderRadius.circular(6), child: SizedBox(width: 50, height: 62, child: ImagenPrenda(p, fondo: const Color(0xFFEFF3F0)))), celdas: [
          Dos(p.nombre, p.fotos.isEmpty ? 'Sin foto: saldrá su dibujo' : (p.fotos.length == 1 ? '1 foto' : '${p.fotos.length} fotos')), PrecioPrendaTexto(p, t: 16), CurvaTallas(p), CheckWeb(p),
        ], despues: IconButton(tooltip: p.destacada ? 'Dejar de destacar' : 'Destacar', onPressed: () async { if (await intentar(context, () => s.s.actualizar('prendas', {'destacada': !p.destacada}, {'id': p.id}))) await s.refrescarPrendas(); }, icon: Icon(p.destacada ? Icons.star : Icons.star_border, color: p.destacada ? const Color(0xFFC98A00) : Tinte.tenue))),
      ])),
    ]);
  }
}

/// La portada del borrador en pequeño.
class _Vista extends StatefulWidget {
  const _Vista(this.d, this.datos);
  final Diseno d;
  final DatosTienda datos;
  @override
  State<_Vista> createState() => _VistaState();
}

class _VistaState extends State<_Vista> {
  @override
  void initState() { super.initState(); cargarLetras([widget.d.tema.letraTitulos, widget.d.tema.letraTexto]).then((_) { if (mounted) setState(() {}); }); }
  @override
  Widget build(BuildContext context) {
    final e = Estilo(widget.d.tema);
    return IgnorePointer(child: ExcludeSemantics(child: ClipRect(child: OverflowBox(alignment: Alignment.topLeft, maxHeight: double.infinity, child: FittedBox(fit: BoxFit.fitWidth, alignment: Alignment.topLeft, child: SizedBox(width: 1240, child: EntornoWeb(datos: widget.datos, diseno: widget.d, estilo: e, ir: (_) {}, whatsapp: (_) {}, editando: true,
      child: Theme(data: e.material, child: Material(color: e.fondo, child: DefaultTextStyle(style: e.cuerpo(), child: Column(mainAxisSize: MainAxisSize.min, children: [const Encabezado(), LienzoPagina(bloques: widget.d.inicio.bloques.take(4).toList())])))))))))));
  }
}
