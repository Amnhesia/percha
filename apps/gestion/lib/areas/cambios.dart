/// Quién cambió qué y cuándo. Nadie lo puede editar ni borrar.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../tema.dart';

const _sobre = {'todo': 'Todo', 'prenda': 'Precios y prendas', 'stock': 'Stock', 'venta': 'Anulaciones y devoluciones', 'equipo': 'Equipo', 'tienda': 'Tienda', 'web': 'Página web', 'caja': 'Caja', 'gasto': 'Gastos', 'separacion': 'Separaciones'};
const _campo = {
  'nombre': 'Nombre', 'precio': 'Precio', 'precio_oferta': 'Precio de oferta', 'costo': 'Costo', 'activa': 'Activa', 'web_estado': 'En la web', 'stock': 'Stock', 'motivo': 'Motivo', 'estado': 'Estado', 'rol': 'Rol', 'activo': 'Con acceso', 'correo': 'Correo',
  'ruc': 'RUC', 'razon_social': 'Razón social', 'slug': 'Dirección web', 'direccion': 'Dirección', 'sunat_entorno': 'SUNAT', 'afectacion_igv': 'IGV', 'vender_sin_stock': 'Vender sin stock', 'descuento_max_vendedor': 'Descuento máximo', 'credito_vendedor': 'Vendedores al crédito',
  'en_linea': 'En línea', 'yape': 'Yape', 'plin': 'Plin', 'titular_pago': 'Titular', 'cuenta_bancaria': 'Cuenta bancaria', 'whatsapp': 'WhatsApp', 'contraentrega': 'Pago al recibir', 'mostrar_precios': 'Mostrar precios', 'horas_reserva': 'Horas de reserva', 'codigo_sunat': 'Código SUNAT',
  'esperado': 'Debía haber', 'contado': 'Contó', 'nota': 'Nota', 'monto': 'Monto', 'fecha': 'Fecha', 'adelanto': 'Adelanto', 'de': 'Del comprobante',
};
const _valor = {
  'publicada': 'publicada', 'pendiente': 'por autorizar', 'oculta': 'oculta', 'beta': 'pruebas', 'produccion': 'producción', '10': 'con IGV', '20': 'exonerado', 'dueno': 'dueño', 'administrador': 'administrador', 'vendedor': 'vendedor',
};

String _ver(String k, Object? v) => switch (v) {
  null || '' => 'vacío', true => 'sí', false => 'no',
  _ when const {'precio', 'precio_oferta', 'costo', 'monto', 'adelanto', 'esperado', 'contado'}.contains(k) => soles(decimal(v)),
  _ when k == 'fecha' => fecha(DateTime.parse('${v}T00:00:00Z')),
  _ => (k == 'nombre' ? null : _valor['$v']) ?? '$v',
};

/// "Precio: de S/ 118.00 a S/ 99.00. Motivo: conteo"
String resumenCambio(Mapa c) {
  final a = c['antes'] as Map?, d = c['despues'] as Map?;
  return [for (final k in {...?a?.keys, ...?d?.keys}) () {
    final n = _campo[k] ?? '$k';
    if (d == null || !d.containsKey(k)) return '$n: ${_ver('$k', a![k])}';
    return a != null && a.containsKey(k) ? '$n: de ${_ver('$k', a[k])} a ${_ver('$k', d[k])}' : '$n: ${_ver('$k', d[k])}';
  }()].join('. ');
}

class RegistroCambios extends StatefulWidget {
  const RegistroCambios({super.key});
  @override
  State<RegistroCambios> createState() => _RegistroCambiosState();
}

class _RegistroCambiosState extends State<RegistroCambios> {
  String ver = 'todo', busca = '';
  int cuantos = 100;
  @override
  Widget build(BuildContext context) => Hoja(titulo: 'Registro de cambios', nota: 'Quién movió precios, stock, ventas y permisos. Se guarda un año y nadie lo puede borrar.', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Opciones(ver, _sobre, (v) => setState(() { ver = v; cuantos = 100; })), const SizedBox(height: 12), Align(alignment: Alignment.centerLeft, child: Buscador('Persona o prenda', (x) => setState(() => busca = x))), const SizedBox(height: 10),
    Leer<List<Mapa>>(vuelta: '$ver$cuantos', que: (s) => s.s.leer('cambios', iguales: {'tienda_id': s.id, if (ver != 'todo') 'sobre': ver}, orden: 'id', desc: true, limite: cuantos + 1), ver: (_, todos, _) {
      final l = [for (final c in todos.take(cuantos)) if (coincide('${c['quien']} ${c['titulo']}', busca)) c];
      if (l.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Text('Todavía no hay cambios de este tipo.', style: TextStyle(color: Tinte.tenue)));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final c in l) Container(padding: const EdgeInsets.symmetric(vertical: 11), decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tinte.linea))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${c['titulo']}', style: const TextStyle(fontWeight: FontWeight.w600)), if (resumenCambio(c).isNotEmpty) Text(resumenCambio(c)),
          Text('${c['quien']}, ${momento(c['created_at'])}', style: const TextStyle(color: Tinte.tenue, fontSize: 14)),
        ])),
        if (todos.length > cuantos) TextButton(onPressed: () => setState(() => cuantos += 200), child: const Text('Ver más')),
      ]);
    }),
  ]));
}
