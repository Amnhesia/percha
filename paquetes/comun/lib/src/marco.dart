/// Encabezado y pie de la web.
library;

import 'package:material_ui/material_ui.dart';

import 'bloques.dart';
import 'lienzo.dart';
import 'modelos.dart';
import 'tema.dart';

class Encabezado extends StatelessWidget {
  const Encabezado({super.key, this.enBolsa = 0, this.abrirMenu, this.buscar});
  final int enBolsa;
  final VoidCallback? abrirMenu, buscar;

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, d = e.diseno;
    return LayoutBuilder(builder: (context, m) {
      final w = m.maxWidth, angosto = w < 860, margen = LienzoPagina.margen(w), centrado = d.encabezado == 'centrado' && !angosto;
      final marca = Semantics(button: true, label: 'Inicio de ${e.datos.nombre}', excludeSemantics: true, child: InkWell(onTap: () => e.ir('pagina:inicio'), child: e.datos.logo != null
          ? ConstrainedBox(constraints: BoxConstraints(maxHeight: 46, maxWidth: angosto ? 150 : 220), child: Image.network(Archivos.url(e.datos.logo!), fit: BoxFit.contain, errorBuilder: (_, _, _) => _nombre(s, e.datos.nombre)))
          : _nombre(s, e.datos.nombre)));
      final enlaces = [
        TextButton(onPressed: () => e.ir('catalogo'), child: const Text('Catálogo')),
        for (final p in d.paginas) if (p.enMenu && !p.esInicio) TextButton(onPressed: () => e.ir('pagina:${p.id}'), child: Text(p.titulo)),
      ];
      final bolsa = IconButton(tooltip: 'Mi bolsa', onPressed: () => e.ir('bolsa'), icon: Badge(isLabelVisible: enBolsa > 0, label: Text('$enBolsa'), backgroundColor: s.primario, textColor: sobre(s.primario), child: Icon(Icons.shopping_bag_outlined, color: s.texto)));
      final lupa = IconButton(tooltip: 'Buscar', onPressed: buscar ?? () => e.ir('catalogo'), icon: Icon(Icons.search, color: s.texto));
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (d.anuncio.trim().isNotEmpty) Container(color: s.texto, padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 16), child: Text(d.anuncio, textAlign: TextAlign.center, style: s.cuerpo(t: 14, color: s.fondo, peso: 500, altura: 1.3))),
        Container(
          decoration: BoxDecoration(color: s.fondo, border: Border(bottom: BorderSide(color: s.linea))),
          padding: EdgeInsets.symmetric(horizontal: angosto ? 6 : margen, vertical: 8),
          child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: s.tema.ancho), child: angosto
              ? SizedBox(height: 52, child: Row(children: [IconButton(tooltip: 'Menú', onPressed: abrirMenu, icon: Icon(Icons.menu, color: s.texto)), Expanded(child: Align(alignment: Alignment.centerLeft, child: marca)), lupa, bolsa]))
              : centrado
              ? Column(children: [Row(children: [const SizedBox(width: 96), Expanded(child: Center(child: marca)), lupa, bolsa]), Wrap(alignment: WrapAlignment.center, children: enlaces)])
              : SizedBox(height: 56, child: Row(children: [marca, const SizedBox(width: 28), Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: enlaces))), lupa, bolsa])))),
        ),
      ]);
    });
  }

  Widget _nombre(Estilo s, String n) => Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(n, maxLines: 1, overflow: TextOverflow.ellipsis, style: s.titulo('S').copyWith(fontSize: 24)));
}

class PieWeb extends StatelessWidget {
  const PieWeb({super.key});
  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context), s = e.estilo, d = e.datos, t = d.tienda, w = d.web;
    final tinta = s.fondo;
    Widget enlace(String n, String accion) => TextButton(onPressed: () => e.ir(accion), style: TextButton.styleFrom(foregroundColor: tinta, alignment: Alignment.centerLeft, padding: EdgeInsets.zero, minimumSize: const Size(44, 40)), child: Text(n, style: s.cuerpo(t: 15, color: tinta)));
    Widget grupo(String n, List<Widget> h) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(n, style: s.cuerpo(t: 16, peso: 700, color: tinta)), const SizedBox(height: 6), ...h]);
    return ColoredBox(color: s.texto, child: LayoutBuilder(builder: (context, m) {
      final margen = LienzoPagina.margen(m.maxWidth), util = (m.maxWidth - margen * 2).clamp(0.0, s.tema.ancho), n = util < 620 ? 1 : 3, ancho = (util - 40 * (n - 1)) / n;
      final redes = [for (final x in const {'instagram': 'Instagram', 'facebook': 'Facebook', 'tiktok': 'TikTok'}.entries) if ('${w[x.key] ?? ''}'.isNotEmpty) enlace(x.value, 'url:${enlaceRed(x.key, '${w[x.key]}')}')];
      return Padding(padding: EdgeInsets.fromLTRB(margen, 48, margen, 96), child: Center(child: SizedBox(width: util, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 40, runSpacing: 36, children: [
          SizedBox(width: ancho - .01, child: grupo(d.nombre, [
            if (d.direccionCompleta.isNotEmpty) Text(d.direccionCompleta, style: s.cuerpo(t: 15, color: tinta.withValues(alpha: .85))),
            if ('${w['horario'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${w['horario']}', style: s.cuerpo(t: 15, color: tinta.withValues(alpha: .85)))),
            if (d.whatsapp != null) enlace('WhatsApp ${d.whatsapp}', 'whatsapp'),
            if ('${t['correo'] ?? ''}'.isNotEmpty) enlace('${t['correo']}', 'url:mailto:${t['correo']}'),
          ])),
          SizedBox(width: ancho - .01, child: grupo('Ayuda', [if (d.permiteMapa) enlace('Dónde estamos', 'ubicacion'), enlace('Cambios y devoluciones', 'cambios'), if (!d.personal) enlace('Busca tu comprobante', 'comprobante'), enlace('Libro de reclamaciones', 'reclamos')])),
          if (redes.isNotEmpty) SizedBox(width: ancho - .01, child: grupo('Síguenos', redes)),
        ]),
        const SizedBox(height: 36),
        Text(['${t['razon_social'] ?? d.nombre}', if ('${t['ruc'] ?? ''}'.isNotEmpty) 'RUC ${t['ruc']}'].join(', '), style: s.cuerpo(t: 14, color: tinta.withValues(alpha: .7))),
      ]))));
    }));
  }
}
