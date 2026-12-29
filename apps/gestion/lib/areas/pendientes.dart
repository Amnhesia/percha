/// Las ventas hechas sin internet: cuántas faltan enviar y qué pasó con las que el servidor no aceptó.
library;

import 'package:comun/comun.dart';
import 'package:comun/comprobante_pdf.dart' show LetrasPdf;
import 'package:comun/descarga.dart';
import 'package:comun/provisional_pdf.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/emision.dart' show letrasPdf;
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';

String _ventas(int n) => n == 1 ? '1 venta' : '$n ventas';

class AvisoSinConexion extends StatelessWidget {
  const AvisoSinConexion(this.s, {super.key});
  final Sesion s;
  @override
  Widget build(BuildContext context) {
    final n = s.porEnviar.length, mal = s.conProblema, caja = mal > 0 && s.caja == null && s.porEnviar.every((v) => v['error'] == null || v['pista'] == 'caja');
    final texto = s.sinConexion
        ? 'Sin internet. Puedes seguir vendiendo: ${n == 0 ? 'las ventas se guardan aquí y se envían solas' : '${_ventas(n)} por enviar en este equipo'}.'
        : caja ? 'Ya hay internet. Abre tu caja para enviar ${_ventas(n)}.' : mal > 0 ? '${_ventas(mal)} sin internet no se ${mal == 1 ? 'pudo' : 'pudieron'} registrar. Revísala${mal == 1 ? '' : 's'}.' : 'Enviando ${_ventas(n)} de cuando no había internet.';
    return Aviso(texto, clase: mal > 0 && !caja && !s.sinConexion ? 'mal' : 'alerta', icono: Icons.cloud_off_outlined, accion: n == 0 ? null : TextButton(onPressed: () => verPendientes(context), child: const Text('Ver')));
  }
}

Future<void> verPendientes(BuildContext c) => abrirPanel(c, titulo: 'Ventas por enviar', ancho: 560, cuerpo: (c) {
  final s = Alcance.de(c);
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    if (s.porEnviar.isEmpty) const Text('Todo está enviado.') else const Text('Están guardadas solo en este equipo. No borres los datos del navegador hasta que se envíen.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 10),
    for (final v in s.porEnviar) Container(margin: const EdgeInsets.only(top: 10), padding: const EdgeInsets.all(14), decoration: BoxDecoration(border: Border.all(color: Tinte.linea), borderRadius: BorderRadius.circular(8)), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: Text(soles(decimal(v['total'])), style: titular(19))), Text(momento((v['datos'] as Map)['fecha']), style: const TextStyle(color: Tinte.tenue))]), Text((v['detalle'] as List).join('. ')),
      if (v['error'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Aviso('${v['error']}', clase: 'mal')), const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton(onPressed: () => imprimirProvisional(c, v), child: const Text('Imprimir constancia')),
        if (v['error'] != null && s.esAdmin) TextButton(style: TextButton.styleFrom(foregroundColor: Tinte.mal), onPressed: () async { if (await confirmar(c, titulo: '¿Borrar esta venta?', texto: 'No quedará registrada en ningún lado. Hazlo solo si ya la registraste de otra forma.', si: 'Borrar', peligro: true)) await s.quitarPendiente(v); }, child: const Text('Borrar')),
      ]),
    ])),
    if (s.porEnviar.isNotEmpty) ...[const SizedBox(height: 18), BotonEspera('Enviar ahora', alTocar: () async { await s.volver(); if (s.sinConexion) throw ErrorServidor('Todavía no hay internet.'); })],
  ]);
});

/// Se vendió, pero el comprobante se emite cuando vuelva el internet.
Future<void> mostrarProvisional(BuildContext c, Mapa v, {double vuelto = 0}) => abrirPanel(c, titulo: 'Venta guardada', ancho: 440, cuerpo: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
  Text(soles(decimal(v['total'])), style: titular(30)), const SizedBox(height: 12),
  if (vuelto > 0) Padding(padding: const EdgeInsets.only(bottom: 14), child: Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Tinte.qolle, borderRadius: BorderRadius.circular(8)), child: Row(children: [const Expanded(child: Text('Da de vuelto', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600))), Text(soles(vuelto), style: titular(26))]))),
  const Aviso('No hay internet. La venta quedó guardada en este equipo y su comprobante se emite solo cuando vuelva la conexión.'), const SizedBox(height: 18),
  Row(children: [Expanded(child: OutlinedButton(onPressed: () => imprimirProvisional(c, v), child: const Text('Imprimir constancia'))), const SizedBox(width: 10), Expanded(child: FilledButton(autofocus: true, onPressed: () => Navigator.pop(c), child: const Text('Listo')))]),
]));

Future<void> imprimirProvisional(BuildContext c, Mapa v) => intentar(c, () async {
  final s = Alcance.leer(c);
  final LetrasPdf l = await letrasPdf();
  try { imprimirPdf(await provisionalPdf(v, tienda: '${s.tienda!['nombre']}', direccion: '${s.local?['direccion'] ?? s.tienda!['direccion'] ?? ''}', letras: l)); } catch (_) { throw ErrorServidor('No se pudo armar la constancia.'); }
});
