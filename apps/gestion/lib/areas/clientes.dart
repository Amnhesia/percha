/// Clientes: se guardan solos al vender con documento; aquí se corrigen y se ve qué compraron.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/cliente.dart';
import '../piezas/comunes.dart';
import '../piezas/emision.dart' show mandarWhatsapp;
import '../piezas/hoja_calculo.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import 'ventas.dart' show verComprobante;

class PantallaClientes extends StatefulWidget {
  const PantallaClientes({super.key});
  @override
  State<PantallaClientes> createState() => _PantallaClientesState();
}

class _PantallaClientesState extends State<PantallaClientes> {
  String busca = '';
  int vuelta = 0, cuantos = 80;

  Future<void> _editar([Mapa? c]) async {
    final s = Alcance.leer(context), tallas = TextEditingController(text: c?['tallas'] as String? ?? ''), nota = TextEditingController(text: c?['nota'] as String? ?? '');
    var d = <String, dynamic>{...?c};
    final ok = await abrirPanel<bool>(context, titulo: c == null ? 'Agregar cliente' : 'Editar cliente', ancho: 520, cuerpo: (_) => Builder(builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CamposCliente(inicial: c ?? const {'tipo_doc': '0'}, opcional: false, conContacto: true, alCambiar: (x) => d = x), const SizedBox(height: 10),
      CampoTexto('Sus tallas', tallas, max: 120, pista: 'Polo M, pantalón 32'), const SizedBox(height: 10), CampoTexto('Nota', nota, max: 300), const SizedBox(height: 18),
      BotonEspera('Guardar cliente', alTocar: () async {
        final tipo = '${d['tipo_doc']}', num = '${d['num_doc'] ?? ''}'.toUpperCase();
        if (tipo == '0' || !documentoValido(tipo, num)) throw ErrorServidor('Revisa el número de documento.');
        if ('${d['nombre'] ?? ''}'.trim().length < 2) throw ErrorServidor('Escribe el nombre.');
        String? n(Object? v) => '${v ?? ''}'.trim().isEmpty ? null : '$v'.trim();
        final f = {'tipo_doc': tipo, 'num_doc': num, 'nombre': '${d['nombre']}'.trim(), 'direccion': n(d['direccion']), 'telefono': n(d['telefono']), 'correo': n(d['correo']), 'tallas': n(tallas.text), 'nota': n(nota.text)};
        c == null ? await s.s.insertar('clientes', {...f, 'tienda_id': s.id}) : await s.s.actualizar('clientes', f, {'id': c['id'] as String});
        if (ctx.mounted) Navigator.pop(ctx, true);
      }),
    ])));
    if (ok == true && mounted) { avisar(context, 'Cliente guardado'); setState(() => vuelta++); }
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Leer<List<Mapa>>(vuelta: vuelta, alto: 400, que: (s) => s.s.leer('clientes', iguales: {'tienda_id': s.id}, orden: 'nombre'), ver: (_, todos, _) {
      final l = [for (final c in todos) if (coincide('${c['nombre']} ${c['num_doc']} ${c['telefono'] ?? ''}', busca)) c];
      return Pantalla(titulo: 'Clientes', nota: 'Se guardan solos cuando vendes con DNI o RUC.', acciones: [
        OutlinedButton.icon(onPressed: () => exportarExcel('clientes', [HojaXlsx('Clientes', const ['Documento', 'Número', 'Nombre', 'Dirección', 'Celular', 'Correo', 'Tallas', 'Nota'], [for (final c in todos) [nombresDocumento[c['tipo_doc']], c['num_doc'], c['nombre'], c['direccion'], c['telefono'], c['correo'], c['tallas'], c['nota']]])]), icon: const Icon(Icons.download_outlined, size: 20), label: const Text('Excel')),
        if (s.activa) FilledButton.icon(onPressed: _editar, icon: const Icon(Icons.add, size: 20), label: const Text('Agregar cliente')),
      ], hijos: [
        Align(alignment: Alignment.centerLeft, child: Buscador('Nombre, documento o celular', (v) => setState(() => busca = v))), const SizedBox(height: 14),
        Hoja(relleno: 0, hijo: l.isEmpty ? Vacio(texto: todos.isEmpty ? 'Todavía no hay clientes.' : 'Nadie coincide con tu búsqueda.', silueta: 'polera') : Column(children: [
          for (final c in l.take(cuantos)) Fila(alTocar: () => _ver(c), celdas: [Dos('${c['nombre']}', '${nombresDocumento[c['tipo_doc']]} ${c['num_doc']}'), Dos('${c['telefono'] ?? 'Sin celular'}', c['correo'] as String?), Text('${c['tallas'] ?? ''}', style: const TextStyle(color: Tinte.tenue))], despues: s.activa ? IconButton(tooltip: 'Editar', onPressed: () => _editar(c), icon: const Icon(Icons.edit_outlined, size: 20)) : null),
          if (l.length > cuantos) TextButton(onPressed: () => setState(() => cuantos += 200), child: Text('Ver más (quedan ${l.length - cuantos})')),
        ])),
      ]);
    });
  }

  Future<void> _ver(Mapa c) => abrirPanel(context, titulo: '${c['nombre']}', cuerpo: (_) => Leer<List<Mapa>>(que: (s) => s.s.leer('comprobantes', iguales: {'cliente_id': c['id'], 'entorno': s.tienda!['sunat_entorno']}, orden: 'created_at', desc: true, limite: 100), ver: (ctx, l, _) {
    final total = l.fold(0.0, (a, x) => a + (const ['anulado', 'rechazado'].contains(x['estado']) ? 0 : (x['tipo'] == '07' ? -1 : 1) * decimal(x['total'])));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text([if (c['tallas'] != null) 'Usa ${c['tallas']}', ?c['nota'], ?c['direccion']].join('. '), style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 10),
      if (c['telefono'] != null) Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () => mandarWhatsapp(ctx, titulo: 'Escribir a ${c['nombre']}', celular: '${c['telefono']}', mensaje: 'Hola, te escribimos de ${Alcance.leer(ctx).tienda!['nombre']}. '), icon: const IconoWhatsapp(t: 20, color: Color(0xFF1B7F4B)), label: const Text('Escribirle'))),
      const SizedBox(height: 12), Renglon('${l.where((x) => x['tipo'] != '07').length} compras', soles(total), fuerte: true), const SizedBox(height: 6),
      for (final x in l) InkWell(onTap: () => verComprobante(ctx, x['id'] as String), child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [Expanded(child: Dos(numeroComprobante(x['serie'], x['numero']), '${nombresTipo[x['tipo']]}, ${momento(x['created_at'])}')), Text(soles(decimal(x['total'])), style: const TextStyle(fontFeatures: cifras)), const Icon(Icons.chevron_right, color: Tinte.tenue)]))),
    ]);
  }));
}
