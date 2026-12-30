import 'formato.dart';
import 'modelos.dart';

/// El mismo avance para la compra, el comprobante y su copia impresa.
class SeguimientoShalom {
  SeguimientoShalom(this.datos);

  factory SeguimientoShalom.pedido(Mapa pedido) {
    final envio = pedido['envio'] as Map?;
    final pasos = pedido['pasos'] as Map?;
    return SeguimientoShalom({
      'estado': pedido['estado'],
      'rastreo': envio?['rastreo'],
      'preparando': pasos?['preparando'],
      'enviado': pasos?['enviado'],
      'llego_at': envio?['llego_at'],
      'entregado': pasos?['entregado'],
      'estimado': envio?['estimado'],
    });
  }

  final Mapa datos;
  static const etapas = ['En preparación', 'En camino', 'En la agencia', 'Entregado'];
  List<Object?> get fechas => [datos['preparando'], datos['enviado'], datos['llego_at'], datos['entregado']];

  int get paso {
    if (datos['estado'] == 'entregado' || datos['rastreo'] == 'entregado') return 3;
    if (datos['llego_at'] != null || datos['rastreo'] == 'llego') return 2;
    if (datos['estado'] == 'enviado' || datos['enviado'] != null) return 1;
    return 0;
  }

  bool get entregado => paso == 3;
  bool get incidencia => !entregado && datos['rastreo'] == 'problema';
  String get estado => etapas[paso];

  String? get aviso {
    if (incidencia) return 'Estamos revisando tu envío. Escríbenos antes de ir a la agencia.';
    if (paso == 0) return 'Cuando despachemos tu pedido, verás los avances aquí.';
    final rango = datos['estimado'];
    if (paso != 1 || rango is! List || rango.length != 2) return null;
    final dias = entreDias(rango.first, rango.last);
    if (dias.isEmpty) return null;
    return yaPaso(rango.last)
        ? 'Está demorando más de lo normal. Escríbenos si necesitas ayuda.'
        : 'Debería llegar $dias.';
  }

  String get paraImprimir {
    final horas = fechas;
    final lineas = [
      for (var i = 0; i <= paso; i++)
        if (horas[i] != null || i == paso)
          [etapas[i], if (horas[i] != null) momento(horas[i])].join(' · '),
      if (incidencia) 'En revisión',
    ];
    return 'Envío por Shalom al generar este PDF\n${lineas.join('\n')}';
  }
}
