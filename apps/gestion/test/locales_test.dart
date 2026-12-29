import 'package:comun/comun.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/sesion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

/// Dos locales: en el principal hay 5 (2 apartadas) y en Gamarra 3, para la primera talla.
ServidorFalso _dos() {
  final f = ServidorFalso();
  f.tablas['locales']!.add({'id': 'l2', 'tienda_id': 't1', 'nombre': 'Gamarra 2', 'principal': false, 'activo': true, 'codigo_sunat': '0001', 'direccion': null});
  for (final p in f.tablas['prendas']!) {
    p['variantes'] = [for (final (i, v) in listaDe(p['variantes']).indexed) {...v, 'stock': i == 0 ? 8 : 0, 'reservado': i == 0 ? 2 : 0, 'existencias': i == 0 ? [{'local_id': 'l1', 'stock': 5, 'reservado': 2}, {'local_id': 'l2', 'stock': 3, 'reservado': 0}] : <Mapa>[]}];
  }
  return f;
}

Mapa _separada(Map<String, Object?> d) => {'id': 's1', 'numero': 4, 'estado': 'abierta', 'nombre': 'Rosa Prueba', 'telefono': '987000111', 'tipo_doc': '0', 'num_doc': '-', 'total': 100, 'pagado': 30, 'vence': fechaIso(hoyLima().add(const Duration(days: 5))), 'created_at': '2026-12-28T15:00:00Z', 'updated_at': '2026-12-28T15:00:00Z', 'local_id': 'l1', 'tienda_id': 't1',
  'separacion_items': [{'cantidad': 2, 'descripcion': 'Polo pima', 'talla': 'M', 'color': 'Azul', 'total': 100}], 'separacion_abonos': [{'medio': 'yape', 'monto': 30, 'created_at': '2026-12-28T15:00:00Z'}], ...d};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('con dos locales se elige dónde trabajar y el stock es el de ese local ($ancho)', (t) async {
      final f = _dos();
      f.tablas['cajas']!.clear();          // con la caja abierta no se cambia de local
      final s = await abrir(t, '/hoy', servidor: f, tamano: Size(ancho, 900));
      final v = s.prendas.first.variantes.first.id;
      Variante var0() => s.prendas.first.variantes.firstWhere((x) => x.id == v);
      expect([var0().stock, var0().reservado, var0().disponible], [5, 2, 3]);
      await t.tap(find.text('Principal'));
      await asentar(t);
      await t.tap(find.text('Gamarra 2').last);
      await asentar(t);
      expect([s.localId, var0().disponible], ['l2', 3]);
      expect(t.takeException(), isNull);
    });

    testWidgets('trasladar no deja mover más de lo libre ($ancho)', (t) async {
      final f = _dos(), s = await abrir(t, '/prendas/traslados', servidor: f, tamano: Size(ancho, 900)), p = s.prendas.first;
      await t.tap(find.byType(TextField).first);
      await t.enterText(find.byType(TextField).first, p.nombre);
      await asentar(t);
      await t.tap(find.widgetWithText(ListTile, p.nombre));
      await asentar(t);
      final celda = find.ancestor(of: find.text('de 3'), matching: find.byType(TextField));
      await t.ensureVisible(celda);
      await t.enterText(celda, '4');
      await asentar(t);
      expect(find.textContaining('No hay tantas'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, '4'), '2');
      await asentar(t);
      await t.ensureVisible(find.text('Trasladar 2 prendas'));
      await t.tap(find.text('Trasladar 2 prendas'));
      await asentar(t);
      final d = f.llamadas.lastWhere((l) => l.$1 == 'trasladar').$2;
      expect([d['p_desde'], d['p_hacia'], d['p_items']], ['l1', 'l2', [{'variante_id': p.variantes.first.id, 'cantidad': 2}]]);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('con un solo local no aparece nada de locales', (t) async {
    final s = await abrir(t, '/prendas');
    expect(s.variosLocales, isFalse);
    expect(find.text('Traslados'), findsNothing);
    expect(find.text('Principal'), findsNothing);
  });

  testWidgets('separar con adelanto desde la cuenta', (t) async {
    final f = ServidorFalso()..respuestas['separar'] = _separada({});
    f.tablas['separaciones']!.add(_separada({}));
    final s = await abrir(t, '/vender', servidor: f);
    s.venta.agregar(s.prendas.first, s.prendas.first.variantes.first);
    await t.tap(find.text('Todo'));
    await asentar(t);
    await t.tap(find.text('Separar con adelanto'));
    await asentar(t);
    await t.enterText(find.widgetWithText(TextField, 'Nombre del cliente'), 'Rosa Prueba');
    await t.enterText(find.widgetWithText(TextField, 'Deja ahora'), '30');
    await asentar(t);
    await t.tap(find.textContaining('Continuar con'));
    await asentar(t);
    expect(find.textContaining('celular de 9 dígitos'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Celular'), '987000111');
    await t.tap(find.textContaining('Continuar con'));
    await asentar(t);
    await t.tap(find.text('Yape'));
    await asentar(t);
    await t.tap(find.text('Recibir y separar'));
    await asentar(t);
    final d = f.llamadas.lastWhere((l) => l.$1 == 'separar').$2;
    expect([(d['p_datos'] as Map)['nombre'], (d['p_datos'] as Map)['local_id'], (d['p_pagos'] as List).single['monto']], ['Rosa Prueba', 'l1', 30]);
    expect(find.text('Prendas separadas'), findsOneWidget);
    expect(s.venta.vacia, isTrue);
    expect(t.takeException(), isNull);
  });

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('separaciones: vencidas, abono y cancelación ($ancho)', (t) async {
      final f = ServidorFalso()..respuestas['abonar_separacion'] = _separada({'pagado': 50})..respuestas['cancelar_separacion'] = {'vale': 'V1234567'};
      f.tablas['separaciones']!.addAll([_separada({}), _separada({'id': 's2', 'numero': 5, 'nombre': 'Luis Prueba', 'vence': '2026-01-01'})]);
      final Sesion s = await abrir(t, '/ventas/separaciones', servidor: f, tamano: Size(ancho, 900));
      expect(s.esAdmin, isTrue);
      expect(find.text('Venció'), findsOneWidget);
      expect(find.textContaining('Por cobrar S/ 140.00'), findsOneWidget);
      await t.ensureVisible(find.text('Recibir abono').first);
      await t.tap(find.text('Recibir abono').first);
      await asentar(t);
      await t.enterText(find.widgetWithText(TextField, 'Deja ahora'), '80');
      await t.tap(find.text('Continuar'));
      await asentar(t);
      expect(find.textContaining('hasta S/ 70.00'), findsOneWidget);
      await t.tap(find.byTooltip('Cerrar'));
      await asentar(t);
      await t.ensureVisible(find.text('Cancelar').first);
      await t.tap(find.text('Cancelar').first);
      await asentar(t);
      await t.tap(find.text('Un vale'));
      await t.enterText(find.widgetWithText(TextField, 'Motivo'), 'ya no lo quiere');
      await t.tap(find.text('Cancelar separación'));
      await asentar(t);
      expect(f.llamadas.lastWhere((l) => l.$1 == 'cancelar_separacion').$2['p_devolver'], 'vale');
      expect(t.takeException(), isNull);
    });
  }
}
