/// Los gastos de la tienda: sin ellos, el reporte solo muestra lo que se ganó en cada prenda.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../sesion.dart';
import '../tema.dart';

const _meses = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Setiembre', 'Octubre', 'Noviembre', 'Diciembre'];

class PantallaGastos extends StatefulWidget {
  const PantallaGastos({super.key});
  @override
  State<PantallaGastos> createState() => _PantallaGastosState();
}

class _PantallaGastosState extends State<PantallaGastos> {
  late DateTime mes = DateTime.utc(hoyLima().year, hoyLima().month);
  int vuelta = 0;

  Future<void> _nuevo() async {
    final s = Alcance.leer(context), monto = TextEditingController(), concepto = TextEditingController();
    var categoria = 'alquiler', medio = 'efectivo', deCaja = s.caja != null, dia = hoyLima();
    String? local;
    final ok = await abrirPanel<bool>(context, titulo: 'Registrar gasto', ancho: 500, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Opciones(categoria, nombresGasto, (v) => pintar(() => categoria = v)), const SizedBox(height: 16),
      CampoMonto('Monto', monto, foco: true), const SizedBox(height: 14), CampoTexto('En qué', concepto, max: 200, pista: 'Alquiler de enero'), const SizedBox(height: 14),
      CampoFecha('Fecha', dia, (d) => pintar(() => dia = d ?? dia)), const SizedBox(height: 14),
      const Text('Cómo se pagó', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8),
      Opciones(medio, {for (final m in const ['efectivo', 'yape', 'plin', 'tarjeta', 'transferencia']) m: nombresMedio[m]!}, (v) => pintar(() => medio = v)),
      if (medio == 'efectivo' && s.caja != null) Interruptor('Salió de mi caja abierta', deCaja, (v) => pintar(() => deCaja = v), nota: 'Se descuenta del efectivo que debe haber'),
      if (s.variosLocales) ...[const SizedBox(height: 14), Elegir('Local', local ?? '', {'': 'De toda la tienda', for (final l in s.locales) '${l['id']}': '${l['nombre']}'}, (v) => pintar(() => local = v == '' ? null : v))], const SizedBox(height: 18),
      BotonEspera('Guardar gasto', alTocar: () async {
        await s.s.rpc('registrar_gasto', {'p_tienda': s.id, 'p_datos': {'categoria': categoria, 'concepto': concepto.text.trim().isEmpty ? nombresGasto[categoria] : concepto.text.trim(), 'monto': leerMonto(monto.text) ?? 0, 'medio': medio, 'fecha': fechaIso(dia), 'local_id': local, 'de_caja': medio == 'efectivo' && deCaja && s.caja != null}});
        if (c.mounted) Navigator.pop(c, true);
      }),
    ])));
    if (ok == true && mounted) { setState(() { vuelta++; mes = DateTime.utc(dia.year, dia.month); }); avisar(context, 'Gasto guardado'); }
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), fin = DateTime.utc(mes.year, mes.month + 1, 0);
    return Pantalla(titulo: 'Gastos', nota: 'Se restan de tus ventas para saber cuánto ganas de verdad. Míralo en Reportes.', ancho: 980, acciones: [if (s.activa) FilledButton.icon(onPressed: _nuevo, icon: const Icon(Icons.add, size: 20), label: const Text('Registrar gasto'))], hijos: [
      Row(children: [
        IconButton(tooltip: 'Mes anterior', onPressed: () => setState(() => mes = DateTime.utc(mes.year, mes.month - 1)), icon: const Icon(Icons.chevron_left)),
        Text('${_meses[mes.month - 1]} ${mes.year}', style: titular(18)),
        IconButton(tooltip: 'Mes siguiente', onPressed: fin.isAfter(hoyLima()) ? null : () => setState(() => mes = DateTime.utc(mes.year, mes.month + 1)), icon: const Icon(Icons.chevron_right)),
      ]), const SizedBox(height: 8),
      Leer<List<Mapa>>(vuelta: '$mes$vuelta', que: (s) => s.s.leer('gastos', iguales: {'tienda_id': s.id}, filtros: [('fecha', 'gte', fechaIso(mes)), ('fecha', 'lte', fechaIso(fin))], orden: 'fecha', desc: true), ver: (_, l, _) {
        if (l.isEmpty) return const Hoja(hijo: Vacio(silueta: 'casaca', texto: 'No hay gastos en este mes. Empieza por los fijos: alquiler, sueldos y servicios.'));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('${soles(redondear(l.fold(0.0, (a, g) => a + decimal(g['monto']))))} en ${l.length} ${l.length == 1 ? 'gasto' : 'gastos'}', style: const TextStyle(color: Tinte.tenue))),
          Hoja(relleno: 0, hijo: Column(children: [for (final g in l) Fila(celdas: [
            Dos('${g['concepto']}', '${nombresGasto[g['categoria']]}, ${fecha(DateTime.parse('${g['fecha']}T00:00:00Z'))}'),
            Dos(soles(decimal(g['monto'])), '${nombresMedio[g['medio']]}${g['caja_id'] != null ? ', de la caja' : ''}${s.variosLocales && g['local_id'] != null ? ', ${s.nombreLocal(g['local_id'])}' : ''}'),
          ], despues: !s.activa ? null : IconButton(tooltip: 'Borrar ${g['concepto']}', icon: const Icon(Icons.delete_outline, size: 20), onPressed: () async {
            if (!await confirmar(context, titulo: '¿Borrar este gasto?', texto: '${g['concepto']}, ${soles(decimal(g['monto']))}.${g['caja_id'] != null ? ' El efectivo vuelve a la caja.' : ''}', si: 'Borrar', peligro: true) || !context.mounted) return;
            if (await intentar(context, () => s.s.rpc('borrar_gasto', {'p_id': g['id']}), listo: 'Gasto borrado') && mounted) setState(() => vuelta++);
          }))])),
        ]);
      }),
    ]);
  }
}
