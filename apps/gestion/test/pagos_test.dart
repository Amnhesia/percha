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

    testWidgets('el mostrador muestra las cuentas y reconoce la transferencia ($ancho)', (t) async {
      final f = _ConPago();
      f.tablas['tienda_web']!.first['cuenta_bancaria'] = 'BCP: 191-0000000-0-00 | CCI 00219100000000000000\nBanco de la Nación: 04-000-000000';
      final s = await abrir(t, '/vender', servidor: f, tamano: Size(ancho, 900)), p = s.prendas.first;
      s.venta.agregar(p, p.variantes.first);
      await t.tap(find.text('Todo'));
      await asentar(t);
      if (ancho < 900) { await t.tap(find.textContaining('Ver cuenta')); await asentar(t); }
      await t.tap(find.widgetWithText(FilledButton, 'Cobrar'));
      await asentar(t);
      await t.tap(find.text('Transferencia'));
      await asentar(t);
      await t.tap(find.text('Mostrar mis cuentas'));
      await asentar(t);
      for (final n in ['BCP', '191-0000000-0-00', 'CCI 00219100000000000000', 'Banco de la Nación', 'Esperando el pago. Se confirma solo.']) { expect(find.text(n), findsOneWidget, reason: n); }
      f.llego = {'estado': 'pagado', 'app': 'transferencia', 'nombre': '', 'codigo': '00451234', 'banco': 'BCP'};
      await t.pump(const Duration(seconds: 2));
      await asentar(t);
      final x = (f.llamadas.lastWhere((l) => l.$1 == 'vender').$2['p_pagos'] as List).single as Map;
      expect([x['medio'], x['monto'], x['referencia']], ['transferencia', p.precioFinal, 'cód. 00451234, BCP']);
      expect(t.takeException(), isNull);
    });

    testWidgets('las cuentas se editan por banco y el CCI se revisa ($ancho)', (t) async {
      final f = ServidorFalso();
      f.tablas['tienda_web']!.first['cuenta_bancaria'] = 'BCP soles 191-0000000-0-00';
      await abrir(t, '/web/entregas', servidor: f, tamano: Size(ancho, 2600));
      await t.ensureVisible(find.text('Agregar cuenta'));
      await t.tap(find.text('Agregar cuenta'));
      await asentar(t);
      expect(find.text('Interbank'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, 'Número de cuenta en soles').last, '200-0000000000');
      await t.enterText(find.widgetWithText(TextField, 'CCI').first, '123');
      await t.ensureVisible(find.text('Guardar').first);
      await t.tap(find.text('Guardar').first);
      await asentar(t);
      expect(find.text('El CCI tiene 20 dígitos.'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, 'CCI').first, '00219100000000000000');
      await t.ensureVisible(find.text('Guardar').first);
      await t.tap(find.text('Guardar').first);
      await asentar(t);
      expect(f.tablas['tienda_web']!.first['cuenta_bancaria'], 'BCP: 191-0000000-0-00 | CCI 00219100000000000000\nInterbank: 200-0000000000');
      expect(t.takeException(), isNull);
    });

    testWidgets('asignar un pago que no se pudo reconocer ($ancho)', (t) async {
      final f = ServidorFalso(), pedido = {...f.tablas['pedidos']!.first, 'total': 80, 'comprobante_id': null, 'pago_at': null, 'estado': 'nuevo'};
      f.tablas['pedidos'] = [pedido];
      f.tablas['telefonos_pago']!.add(telefono(120));
      f.tablas['pagos_recibidos']!.addAll([pago({}), pago({'id': 'g3', 'app': 'transferencia', 'banco': 'Banco de la Nación', 'nombre': '', 'estado': 'descartado', 'motivo': 'No era de la tienda'}), pago({'id': 'g2', 'estado': 'asignado', 'motivo': null, 'nombre': 'Rosa Qui*', 'pedidos': {'numero': 7, 'nombre': 'Rosa Quispe'}})]);
      await abrir(t, '/ventas/pagos', servidor: f, tamano: Size(ancho, 900));
      expect(find.text('Sin señal'), findsOneWidget);
      expect(find.text('Pedido 7 de Rosa Quispe'), findsOneWidget);
      expect(find.textContaining('Transferencia en Banco de la Nación'), findsOneWidget);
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

  testWidgets('el pedido pagado sin comprobante dice qué falta y quién pagó, y se emite sin cobrar otra vez', (t) async {
    final f = ServidorFalso();
    f.tablas['pedidos'] = [{...f.tablas['pedidos']!.first, 'estado': 'nuevo', 'comprobante_id': null, 'pagado': 126.91, 'pago_at': '2026-12-29T15:00:00Z', 'pago_de': 'Juan Per*', 'pago_aviso': 'El RUC 20999999991 no figura en SUNAT',
      'pedido_pagos': [{'id': 'k1', 'medio': 'yape', 'monto': 126.91, 'nombre': 'Juan Per*', 'codigo': '551', 'cuando': '2026-12-29T15:00:00Z', 'pago_id': 'g1'}]}];
    await abrir(t, '/ventas/pedidos', servidor: f, tamano: const Size(1366, 1400));
    for (final n in ['no figura en SUNAT', 'S/ 126.91 con Yape, de Juan Per*', 'código 551', 'Pago completo']) { expect(find.textContaining(n), findsOneWidget, reason: n); }
    expect(find.textContaining('Aún no informa'), findsNothing);
    expect(find.text('Anotar una parte'), findsNothing);
    await t.tap(find.text('Emitir comprobante'));
    await asentar(t);
    await t.ensureVisible(find.text('Emitir comprobante').last);
    await t.tap(find.text('Emitir comprobante').last);
    await asentar(t);
    expect((f.llamadas.lastWhere((l) => l.$1 == 'cobrar_pedido').$2 as Map)['p_pagos'], isEmpty, reason: 'el dinero ya llegó');
    expect(t.takeException(), isNull);
  });

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('un pedido pagado en parte: cuánto falta, cada código, anotar otra parte y quitar una ($ancho)', (t) async {
      final f = ServidorFalso()..respuestas['registrar_parte'] = null;
      f.tablas['pedidos'] = [{...f.tablas['pedidos']!.first, 'estado': 'nuevo', 'comprobante_id': null, 'total': 50, 'pagado': 20, 'pago_at': null, 'operacion': null, 'parte': null,
        'pedido_pagos': [{'id': 'k1', 'medio': 'yape', 'monto': 20, 'nombre': 'Rosa Qui*', 'codigo': '123', 'cuando': '2026-12-29T15:00:00Z', 'pago_id': 'g1'}]}];
      await abrir(t, '/ventas/pedidos', servidor: f, tamano: Size(ancho, 1400));
      for (final n in ['Pagó S/ 20.00 de S/ 50.00. Faltan S/ 30.00.', 'S/ 20.00 con Yape, de Rosa Qui*', 'Cobrar S/ 30.00']) { expect(find.text(n), findsOneWidget, reason: n); }
      expect(find.textContaining('código 123'), findsOneWidget);
      await t.ensureVisible(find.text('Anotar una parte'));
      await t.tap(find.text('Anotar una parte'));
      await asentar(t);
      await t.enterText(find.widgetWithText(TextField, 'Cuánto pagó'), '40');
      await t.tap(find.text('Anotar pago'));
      await asentar(t);
      expect(find.text('Solo faltan S/ 30.00.'), findsOneWidget);
      expect(f.llamadas.where((l) => l.$1 == 'registrar_parte'), isEmpty);
      await t.enterText(find.widgetWithText(TextField, 'Cuánto pagó'), '10,5');
      await t.tap(find.text('Efectivo').last);
      await asentar(t);
      await t.tap(find.text('Anotar pago'));
      await asentar(t);
      expect(f.llamadas.lastWhere((l) => l.$1 == 'registrar_parte').$2, {'p_id': 'o1', 'p_medio': 'efectivo', 'p_monto': 10.5, 'p_ref': null});
      await t.ensureVisible(find.byTooltip('Quitar este pago'));
      await t.tap(find.byTooltip('Quitar este pago'));
      await asentar(t);
      await t.tap(find.text('Quitar'));
      await asentar(t);
      expect(f.llamadas.lastWhere((l) => l.$1 == 'quitar_parte').$2, {'p_id': 'k1'});
      expect(t.takeException(), isNull);
    });
  }
}
