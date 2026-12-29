import 'package:comun/comun.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/areas/cambios.dart';
import 'package:gestion/areas/creditos.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

String _en(int dias) => fechaIso(hoyLima().add(Duration(days: dias)));
Mapa _deuda(Map<String, Object?> d) => {'id': 'k1', 'tienda_id': 't1', 'estado': 'abierto', 'nombre': 'CLIENTE MAYORISTA', 'telefono': '987000222', 'monto': 300, 'pagado': 120, 'descontado': 0, 'comprobante_id': 'c1', 'created_at': '2026-12-01T15:00:00Z',
  'credito_cuotas': [{'numero': 1, 'monto': 100, 'vence': _en(-20)}, {'numero': 2, 'monto': 100, 'vence': _en(-2)}, {'numero': 3, 'monto': 100, 'vence': _en(28)}], 'credito_abonos': [{'medio': 'yape', 'monto': 120, 'created_at': '2026-12-05T15:00:00Z'}], 'comprobantes': {'tipo': '01', 'serie': 'F001', 'numero': 7, 'cliente_num_doc': '20131312955'}, ...d};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('lo pagado cubre primero la cuota más antigua', () {
    expect([for (final x in faltaPorCuota(_deuda({}))) x.$2], [0, 80, 100]);
    expect([debeDe(_deuda({})), vencidoDe(_deuda({})), vencidoDe(_deuda({'pagado': 200}))], [180, 80, 0]);
  });

  test('cada cambio se lee en palabras', () {
    expect(resumenCambio({'antes': {'precio': 118}, 'despues': {'precio': 99}}), 'Precio: de S/ 118.00 a S/ 99.00');
    expect(resumenCambio({'antes': {'stock': 5}, 'despues': {'stock': 7, 'motivo': 'conteo'}}), 'Stock: de 5 a 7. Motivo: conteo');
    expect(resumenCambio({'antes': {'monto': 30, 'fecha': '2026-12-29'}, 'despues': null}), 'Monto: S/ 30.00. Fecha: 29/12/2026');
    expect(resumenCambio({'antes': {'sunat_entorno': 'beta', 'yape': null}, 'despues': {'sunat_entorno': 'produccion', 'yape': '987654321'}}), 'SUNAT: de pruebas a producción. Yape: de vacío a 987654321');
  });

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('por cobrar: vencidas, cobro parcial y tope ($ancho)', (t) async {
      final f = ServidorFalso()..respuestas['abonar_credito'] = _deuda({'pagado': 200});
      f.tablas['creditos']!.add(_deuda({}));
      await abrir(t, '/ventas/cobrar', servidor: f, tamano: Size(ancho, 900));
      expect(find.textContaining('Te deben S/ 180.00, de eso S/ 80.00 ya venció'), findsOneWidget);
      expect(find.text('Vencida'), findsOneWidget);
      await t.ensureVisible(find.text('Cobrar'));
      await t.tap(find.text('Cobrar'));
      await asentar(t);
      final campo = find.widgetWithText(TextField, 'Paga ahora');
      expect(t.widget<TextField>(campo).controller!.text, '80.00');
      await t.enterText(campo, '181');
      await t.tap(find.text('Continuar'));
      await asentar(t);
      expect(find.textContaining('hasta S/ 180.00'), findsOneWidget);
      await t.enterText(campo, '80');
      await t.tap(find.text('Continuar'));
      await asentar(t);
      await t.tap(find.text('Yape').last);
      await asentar(t);
      await t.tap(find.text('Registrar el pago'));
      await asentar(t);
      expect((f.llamadas.lastWhere((l) => l.$1 == 'abonar_credito').$2['p_pagos'] as List).single['monto'], 80);
      expect(t.takeException(), isNull);
    });

    testWidgets('vender al crédito en tres cuotas ($ancho)', (t) async {
      final f = ServidorFalso(), s = await abrir(t, '/vender', servidor: f, tamano: Size(ancho, 900));
      s.venta.agregar(s.prendas.first, s.prendas.first.variantes.first);
      final total = s.venta.total(0);
      s.venta.cliente = {'tipo_doc': '6', 'num_doc': '20131312955', 'nombre': 'CLIENTE MAYORISTA'};
      s.venta.tipo = '01';
      await t.tap(find.text('Todo'));
      await asentar(t);
      if (ancho < 900) { await t.tap(find.textContaining('Ver cuenta')); await asentar(t); }
      await t.tap(find.widgetWithText(FilledButton, 'Cobrar'));
      await asentar(t);
      await t.tap(find.text('Al crédito'));
      await asentar(t);
      await t.tap(find.widgetWithText(ChoiceChip, '3'));
      await asentar(t);
      expect(find.textContaining('Cuota 3,'), findsOneWidget);
      await t.ensureVisible(find.text('Cobrar y emitir'));
      await t.tap(find.text('Cobrar y emitir'));
      await asentar(t);
      final pago = (f.llamadas.lastWhere((l) => l.$1 == 'vender').$2['p_pagos'] as List).single as Map, cuotas = listaDe(pago['cuotas']);
      expect(pago['medio'], 'credito');
      expect(cuotas.length, 3);
      expect(redondear(cuotas.fold(0.0, (a, q) => a + decimal(q['monto']))), total);
      expect('${cuotas[0]['vence']}'.compareTo('${cuotas[1]['vence']}') < 0 && '${cuotas[1]['vence']}'.compareTo('${cuotas[2]['vence']}') < 0, isTrue);
      expect(t.takeException(), isNull);
    });

    testWidgets('registrar un gasto que sale de la caja ($ancho)', (t) async {
      final f = ServidorFalso();
      await abrir(t, '/ventas/gastos', servidor: f, tamano: Size(ancho, 900));
      await t.tap(find.text('Registrar gasto'));
      await asentar(t);
      await t.tap(find.text('Movilidad y envíos'));
      await t.enterText(find.widgetWithText(TextField, 'Monto'), '12.50');
      await asentar(t);
      await t.ensureVisible(find.text('Guardar gasto'));
      await t.tap(find.text('Guardar gasto'));
      await asentar(t);
      final d = f.llamadas.lastWhere((l) => l.$1 == 'registrar_gasto').$2['p_datos'] as Map;
      expect([d['categoria'], d['concepto'], d['monto'], d['medio'], d['de_caja']], ['movilidad', 'Movilidad y envíos', 12.5, 'efectivo', true]);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('sin documento del cliente no se ofrece crédito', (t) async {
    final s = await abrir(t, '/vender');
    s.venta.agregar(s.prendas.first, s.prendas.first.variantes.first);
    await t.tap(find.text('Todo'));
    await asentar(t);
    await t.tap(find.widgetWithText(FilledButton, 'Cobrar'));
    await asentar(t);
    expect(find.text('Al crédito'), findsNothing);
  });

  testWidgets('el reporte resta los gastos', (t) async {
    final f = ServidorFalso();
    f.respuestas['reporte'] = {...Mapa.from((await f.rpc('reporte'))! as Map), 'gastos': 6000, 'por_gasto': [{'nombre': 'alquiler', 'total': 6000}], 'por_cobrar': 180};
    await abrir(t, '/ventas/reportes', servidor: f, tamano: const Size(1366, 2600));
    expect(find.text('Te queda'), findsOneWidget);
    expect(find.text('−S/ 610.60'), findsOneWidget);          // 10589.40 − 5200 − 6000
    expect(find.textContaining('te deben S/ 180.00'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
