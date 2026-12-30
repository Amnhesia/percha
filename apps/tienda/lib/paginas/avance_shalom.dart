import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

/// En el pedido ya hay una cronología completa debajo del resumen.
class AvanceShalom extends StatelessWidget {
  const AvanceShalom(this.envio, this.s, {super.key, this.detallado = false, this.sinConexion = false});

  final SeguimientoShalom envio;
  final Estilo s;
  final bool detallado, sinConexion;

  @override
  Widget build(BuildContext context) {
    final fechas = envio.fechas;
    const etapas = SeguimientoShalom.etapas;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(header: true, child: Text('Tu envío por Shalom', style: s.titulo('S'))),
      const SizedBox(height: 12),
      Semantics(
        liveRegion: true,
        label: 'Paso ${envio.paso + 1} de ${etapas.length}, ${envio.estado}',
        excludeSemantics: true,
        child: Row(children: [
          for (var i = 0; i < etapas.length; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(child: Container(height: 6, decoration: BoxDecoration(
              color: i <= envio.paso ? s.primario : s.linea, borderRadius: BorderRadius.circular(4),
            ))),
          ],
        ]),
      ),
      if (detallado)
        for (final (i, etapa) in etapas.indexed)
          Padding(padding: const EdgeInsets.only(top: 10), child: Row(children: [
            Icon(i <= envio.paso ? Icons.check_circle : Icons.radio_button_unchecked,
              color: i <= envio.paso ? s.primario : s.tenue, size: 18,
              semanticLabel: i <= envio.paso ? 'Confirmado' : 'Pendiente'),
            const SizedBox(width: 8),
            Expanded(child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 8, children: [
              Text(etapa, style: s.cuerpo(peso: i == envio.paso ? 700 : 400, color: i > envio.paso ? s.tenue : null)),
              if (i <= envio.paso && fechas[i] != null) Text(momento(fechas[i]), style: s.cuerpo(t: 14, color: s.tenue)),
            ])),
          ]))
      else
        Padding(padding: const EdgeInsets.only(top: 10), child: Text('${envio.paso + 1} de 4 · ${envio.estado}', style: s.cuerpo(peso: 700))),
      if (envio.aviso case final String aviso)
        Padding(padding: const EdgeInsets.only(top: 10), child: Text(aviso, style: s.cuerpo(t: 15))),
      if (sinConexion)
        Padding(padding: const EdgeInsets.only(top: 10), child: Semantics(liveRegion: true,
          child: Text('No pudimos actualizar el envío. Mostramos el último estado disponible.', style: s.cuerpo(t: 15, peso: 600)))),
    ]);
  }
}
