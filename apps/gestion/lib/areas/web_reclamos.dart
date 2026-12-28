/// Cupones y libro de reclamaciones.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/hoja_calculo.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import 'constructor.dart' show FaltaGestion;

class WebCupones extends StatefulWidget {
  const WebCupones({super.key});
  @override
  State<WebCupones> createState() => _WebCuponesState();
}

class _WebCuponesState extends State<WebCupones> {
  int vuelta = 0;

  Future<void> _nuevo() async {
    final s = Alcance.leer(context), codigo = TextEditingController(), porc = TextEditingController(text: '10'), minimo = TextEditingController();
    DateTime? vence;
    final ok = await abrirPanel<bool>(context, titulo: 'Crear cupón', ancho: 460, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CampoTexto('Código', codigo, foco: true, max: 20, pista: 'VERANO15', ayuda: 'De 3 a 20 letras o números'), const SizedBox(height: 14),
      Campos([CampoTexto('Descuento en %', porc, teclado: TextInputType.number, max: 2, formatos: soloDigitos), CampoMonto('Compra mínima', minimo, ayuda: 'Vacío = sin mínimo')], minimo: 160), const SizedBox(height: 14), CampoFecha('Vence', vence, (d) => pintar(() => vence = d), vacio: 'No vence', quitar: true, desde: hoyLima()), const SizedBox(height: 18),
      BotonEspera('Crear cupón', alTocar: () async {
        final k = codigo.text.trim().toUpperCase(), p = int.tryParse(porc.text) ?? 0;
        if (!RegExp(r'^[A-Z0-9]{3,20}$').hasMatch(k)) throw ErrorServidor('El código lleva solo letras sin tilde y números, de 3 a 20.');
        if (p < 1 || p > 90) throw ErrorServidor('El descuento va de 1 a 90 %.');
        try { await s.s.insertar('cupones', {'tienda_id': s.id, 'codigo': k, 'porcentaje': p, 'minimo': leerMonto(minimo.text) ?? 0, 'vence': vence == null ? null : fechaIso(vence!)}); } on ErrorServidor catch (e) { throw e.mensaje.startsWith('Ya existe') ? ErrorServidor('Ya tienes un cupón $k.') : e; }
        if (c.mounted) Navigator.pop(c, true);
      }),
    ])));
    if (ok == true && mounted) { avisar(context, 'Cupón creado'); setState(() => vuelta++); }
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    if (!s.gestionLista) return const SingleChildScrollView(child: FaltaGestion());
    return Pantalla(titulo: 'Cupones', nota: 'El cliente escribe el código en su bolsa y el descuento se aplica solo.', ancho: 900, acciones: [if (s.activa) FilledButton.icon(onPressed: _nuevo, icon: const Icon(Icons.add, size: 20), label: const Text('Crear cupón'))], hijos: [
      Leer<List<Mapa>>(vuelta: vuelta, que: (s) => s.s.leer('cupones', iguales: {'tienda_id': s.id}, orden: 'created_at', desc: true), ver: (_, l, otra) => Hoja(relleno: 0, hijo: l.isEmpty ? const Vacio(silueta: 'falda', texto: 'Crea un cupón para tu próxima campaña y compártelo en tus redes.') : Column(children: [
        for (final c in l) () {
          final vencido = c['vence'] != null && '${c['vence']}'.compareTo(fechaIso(hoyLima())) < 0, usos = entero(c['usos']);
          return Fila(celdas: [Dos('${c['codigo']}', '${numero2(decimal(c['porcentaje'])).replaceAll(RegExp(r'\.?0+$'), '')} % de descuento'), Dos(decimal(c['minimo']) > 0 ? 'Desde ${soles(decimal(c['minimo']))}' : 'Sin mínimo', c['vence'] == null ? 'No vence' : '${vencido ? 'Venció' : 'Vence'} el ${fecha(DateTime.parse('${c['vence']}'))}'), Text(usos == 1 ? '1 uso' : '$usos usos', style: const TextStyle(color: Tinte.tenue))],
            despues: Row(mainAxisSize: MainAxisSize.min, children: [
              Switch(value: c['activo'] == true, onChanged: !s.activa ? null : (v) async { if (await intentar(context, () => s.s.actualizar('cupones', {'activo': v}, {'id': c['id'] as String}))) otra(); }),
              IconButton(tooltip: 'Borrar ${c['codigo']}', onPressed: !s.activa ? null : () async { if (await confirmar(context, titulo: '¿Borrar ${c['codigo']}?', texto: 'Los pedidos que ya lo usaron no cambian.', si: 'Borrar', peligro: true) && context.mounted && await intentar(context, () => s.s.borrar('cupones', {'id': c['id'] as String}))) otra(); }, icon: const Icon(Icons.delete_outline)),
            ]));
        }(),
      ]))),
    ]);
  }
}

class WebReclamos extends StatefulWidget {
  const WebReclamos({super.key});
  @override
  State<WebReclamos> createState() => _WebReclamosState();
}

class _WebReclamosState extends State<WebReclamos> {
  int vuelta = 0;
  String _hoja(Mapa r) => '${'${r['numero']}'.padLeft(6, '0')}-${r['anio']}';

  Future<void> _ver(Mapa r) async {
    final s = Alcance.leer(context), t = TextEditingController();
    final ok = await abrirPanel<bool>(context, titulo: 'Hoja ${_hoja(r)}', ancho: 620, cuerpo: (_) => Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Renglon(r['tipo'] == 'reclamo' ? 'Reclamo' : 'Queja', momento(r['created_at'])), Renglon('Cliente', '${r['nombre']}'), Renglon('Documento', '${nombresDocumento[r['tipo_doc']] ?? ''} ${r['num_doc']}'), if (r['apoderado'] != null) Renglon('Apoderado', '${r['apoderado']}'), Renglon('Contacto', '${r['telefono']}, ${r['correo']}'), Renglon('Domicilio', '${r['direccion']}'),
      const Divider(height: 26), Renglon(r['bien'] == 'servicio' ? 'Servicio' : 'Producto', '${r['bien_detalle']}'), if (r['monto'] != null) Renglon('Monto reclamado', soles(decimal(r['monto']))), const SizedBox(height: 12),
      const Text('Qué pasó', style: TextStyle(fontWeight: FontWeight.w600)), Text('${r['detalle']}'), const SizedBox(height: 10), const Text('Qué pide', style: TextStyle(fontWeight: FontWeight.w600)), Text('${r['pedido']}'), const Divider(height: 30),
      if (r['respondido_at'] != null) ...[Text('Respondido el ${momento(r['respondido_at'])}', style: const TextStyle(fontWeight: FontWeight.w600)), Text('${r['respuesta']}')]
      else ...[
        CampoTexto('Tu respuesta', t, lineas: 4, max: 3000, ayuda: 'No se puede cambiar después de enviarla. El cliente la ve en el enlace de su hoja.'), const SizedBox(height: 14),
        BotonEspera('Responder', alTocar: () async { await s.s.rpc('responder_reclamo', {'p_id': r['id'], 'p_respuesta': t.text}); if (c.mounted) Navigator.pop(c, true); }),
      ],
      const SizedBox(height: 12), OutlinedButton.icon(onPressed: () => s.abrir(Uri(scheme: 'mailto', path: '${r['correo']}', query: 'subject=${Uri.encodeComponent('Respuesta a tu ${r['tipo']} ${_hoja(r)}')}&body=${Uri.encodeComponent('Hola, ${r['nombre']}.\n\n${r['respuesta'] ?? t.text}\n\nPuedes ver tu hoja aquí: ${s.enlaceWeb('reclamo/${r['token']}')}\n\n${s.tienda!['nombre']}')}')), icon: const Icon(Icons.mail_outline, size: 20), label: const Text('Enviar por correo')),
    ])));
    if (ok == true && mounted) { avisar(context, 'Respuesta registrada. Envíasela también por correo'); setState(() => vuelta++); }
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Pantalla(titulo: 'Libro de reclamaciones', nota: 'Es obligatorio y ya está en tu web. Tienes 15 días hábiles para responder cada hoja.', hijos: [
      Leer<List<Mapa>>(vuelta: vuelta, que: (s) => s.s.leer('reclamos', iguales: {'tienda_id': s.id}, orden: 'created_at', desc: true), ver: (_, l, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(alignment: Alignment.centerRight, child: Wrap(spacing: 10, children: [
          if (s.enLinea) OutlinedButton(onPressed: () => copiar(context, s.enlaceWeb('reclamos'), 'Enlace copiado'), child: const Text('Copiar el enlace del libro')),
          if (l.isNotEmpty) OutlinedButton(onPressed: () => exportarExcel('libro de reclamaciones', [HojaXlsx('Hojas', const ['Hoja', 'Fecha', 'Tipo', 'Nombre', 'Documento', 'Teléfono', 'Correo', 'Producto', 'Monto', 'Detalle', 'Pedido', 'Vence', 'Respondido', 'Respuesta'], [for (final r in l) [_hoja(r), momento(r['created_at']), r['tipo'], r['nombre'], r['num_doc'], r['telefono'], r['correo'], r['bien_detalle'], r['monto'], r['detalle'], r['pedido'], r['vence'], momento(r['respondido_at']), r['respuesta']]])]), child: const Text('Descargar en Excel')),
        ])), const SizedBox(height: 14),
        Hoja(relleno: 0, hijo: l.isEmpty ? const Vacio(silueta: 'polo', texto: 'Ningún reclamo. Si llega uno, te avisamos en Hoy.') : Column(children: [
          for (final r in l) () {
            final listo = r['respondido_at'] != null, dias = DateTime.parse('${r['vence']}T00:00:00Z').difference(hoyLima()).inDays;
            return Fila(alTocar: () => _ver(r), celdas: [Dos('Hoja ${_hoja(r)}', '${r['tipo'] == 'reclamo' ? 'Reclamo' : 'Queja'}, ${momento(r['created_at'])}'), Dos('${r['nombre']}', '${r['bien_detalle']}'), Align(alignment: Alignment.centerLeft, child: listo ? const Estado('Respondido', 'bien') : Estado(dias < 0 ? 'Fuera de plazo' : (dias == 0 ? 'Vence hoy' : 'Vence en $dias días'), dias < 3 ? 'mal' : 'alerta'))], despues: const Icon(Icons.chevron_right, color: Tinte.tenue));
          }(),
        ])),
      ])),
    ]);
  }
}
