import 'package:comun/comun.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/piezas/qr.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

/// Un servidor donde el pago llega cuando la prueba lo dice.
class _ConPago extends ServidorFalso {
  Mapa? llego;
  @override
  Future<Object?> rpc(String funcion, [Mapa datos = const {}]) async => switch (funcion) {
    'hay_telefono' => true,
    'esperar_pago' => super.rpc(funcion, datos).then((_) => 'e1'),
    'ver_espera' => llego ?? {'estado': 'esperando'},
    _ => super.rpc(funcion, datos),
  };
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Mapa pago(Map<String, Object?> d) => {'id': 'g1', 'tienda_id': 't1', 'app': 'yape', 'monto': 80, 'nombre': 'Juan Per*', 'codigo': '222', 'recibido_at': '2026-12-29T15:00:00Z', 'estado': 'por_asignar', 'motivo': 'Hay más de un cobro por ese monto: elige de quién es', 'sugerido_id': null, 'pedidos': null, ...d};
  Mapa telefono(int minutos) => {'id': 'f1', 'tienda_id': 't1', 'nombre': 'Celular de caja', 'modelo': 'Moto G', 'activo': true, 'vinculado_at': '2026-12-01T15:00:00Z', 'visto_at': DateTime.now().toUtc().subtract(Duration(minutes: minutos)).toIso8601String()};

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('el mostrador muestra el QR y cobra solo cuando llega el pago ($ancho)', (t) async {
      final f = _ConPago();
      f.tablas['tienda_web']!.first['yape_qr'] = 't1/web/qr.png';
      final s = await abrir(t, '/vender', servidor: f, tamano: Size(ancho, 900)), p = s.prendas.first;
      s.venta.agregar(p, p.variantes.first);
      await t.tap(find.text('Todo'));
      await asentar(t);
      if (ancho < 900) { await t.tap(find.textContaining('Ver cuenta')); await asentar(t); }
      await t.tap(find.widgetWithText(FilledButton, 'Cobrar'));
      await asentar(t);
      await t.tap(find.text('Yape'));
      await asentar(t);
      await t.tap(find.textContaining('Mostrar QR'));
      await asentar(t);
      expect(find.text('Esperando el pago. Se confirma solo.'), findsOneWidget);
      expect(f.llamadas.lastWhere((l) => l.$1 == 'esperar_pago').$2['p_monto'], p.precioFinal);
      f.llego = {'estado': 'pagado', 'app': 'yape', 'nombre': 'Otra Persona', 'codigo': '661'};
      await t.pump(const Duration(seconds: 2));
      await asentar(t);
      final x = (f.llamadas.lastWhere((l) => l.$1 == 'vender').$2['p_pagos'] as List).single as Map;
      expect([x['medio'], x['monto'], x['referencia']], ['yape', p.precioFinal, 'Otra Persona, cód. 661']);
      expect(find.text('Venta registrada'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('asignar un pago que no se pudo reconocer ($ancho)', (t) async {
      final f = ServidorFalso(), pedido = {...f.tablas['pedidos']!.first, 'total': 80, 'comprobante_id': null, 'pago_at': null, 'estado': 'nuevo'};
      f.tablas['pedidos'] = [pedido];
      f.tablas['telefonos_pago']!.add(telefono(120));
      f.tablas['pagos_recibidos']!.addAll([pago({}), pago({'id': 'g2', 'estado': 'asignado', 'motivo': null, 'nombre': 'Rosa Qui*', 'pedidos': {'numero': 7, 'nombre': 'Rosa Quispe'}})]);
      await abrir(t, '/ventas/pagos', servidor: f, tamano: Size(ancho, 900));
      expect(find.text('Sin señal'), findsOneWidget);
      expect(find.text('Pedido 7 de Rosa Quispe'), findsOneWidget);
      await t.ensureVisible(find.text('Asignar'));
      await t.tap(find.text('Asignar'));
      await asentar(t);
      await t.tap(find.textContaining('Pedido ${pedido['numero']}').last);
      await asentar(t);
      expect(f.llamadas.lastWhere((l) => l.$1 == 'asignar_pago').$2, {'p_id': 'g1', 'p_pedido': pedido['id']});
      expect(t.takeException(), isNull);
    });

    testWidgets('vincular un celular: muestra el QR y el código, y espera ($ancho)', (t) async {
      final f = ServidorFalso()..respuestas['vincular_telefono'] = {'id': 'f1', 'codigo': 'ABCD2345'};
      await abrir(t, '/ventas/pagos', servidor: f, tamano: Size(ancho, 900));
      await t.tap(find.text('Vincular celular'));
      await asentar(t);
      await t.tap(find.text('Continuar'));
      await asentar(t);
      expect(find.text('ABCD 2345'), findsOneWidget);
      expect(t.widget<CodigoQr>(find.byType(CodigoQr)).datos, endsWith('/app/#ABCD2345'));
      expect(find.text('Vincular este mismo celular'), findsOneWidget, reason: 'la prueba corre como Android');
      f.tablas['telefonos_pago']!.add(telefono(0));
      await t.pump(const Duration(seconds: 3));
      await asentar(t);
      expect(find.text('Celular vinculado'), findsOneWidget);
      expect(find.text('Escuchando'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('el pedido pagado sin comprobante dice qué falta y quién pagó', (t) async {
    final f = ServidorFalso();
    f.tablas['pedidos'] = [{...f.tablas['pedidos']!.first, 'estado': 'nuevo', 'comprobante_id': null, 'pago_at': '2026-12-29T15:00:00Z', 'pago_de': 'Juan Per*', 'pago_aviso': 'Pidió factura: revisa la razón social y emítela'}];
    await abrir(t, '/ventas/pedidos', servidor: f);
    expect(find.textContaining('de Juan Per*. Pidió factura'), findsOneWidget);
    expect(find.text('Emitir comprobante'), findsOneWidget);
    expect(find.textContaining('Aún no informa'), findsNothing);
  });
}
