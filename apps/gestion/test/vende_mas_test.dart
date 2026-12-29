import 'package:comun/comun.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final dos = {'id': 'k1', 'tienda_id': 't1', 'nombre': '2x1 en todo', 'tipo': 'nxm', 'lleva': 2, 'paga': 1, 'alcance': 'todo', 'prenda_ids': <String>[], 'con_ofertas': true, 'canal': 'todo', 'desde': '2026-01-01', 'hasta': null, 'activa': true};

  testWidgets('la promoción se aplica sola en la cuenta y se manda para comprobar', (t) async {
    final f = ServidorFalso();
    f.tablas['promociones']!.add({...dos});
    final s = await abrir(t, '/vender', servidor: f), p = s.prendas.first, v = p.variantes.first;
    s.venta..agregar(p, v)..agregar(p, v);
    await t.tap(find.text('Todo'));
    await asentar(t);
    expect(s.venta.total(0), p.precioFinal);
    expect(find.text('2x1 en todo'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Cobrar'));
    await asentar(t);
    await t.tap(find.text('Yape'));
    await asentar(t);
    await t.tap(find.text('Cobrar y emitir'));
    await asentar(t);
    final d = f.llamadas.lastWhere((l) => l.$1 == 'vender').$2;
    expect([(d['p_datos'] as Map)['promo'], (d['p_pagos'] as List).single['monto']], [p.precioFinal, p.precioFinal]);
    // Cambiar el precio a mano la saca de la promoción.
    s.venta..agregar(p, v)..agregar(p, v);
    s.venta.lineas.first.precio = p.precioFinal - 1;
    expect(s.venta.descuentoPromo, 0);
    expect(t.takeException(), isNull);
  });

  test('una promoción vence, espera y respeta su canal', () {
    final h = hoyLima();
    String d(int n) => fechaIso(h.add(Duration(days: n)));
    expect([Promo.vigente({...dos}, 'web'), Promo.vigente({...dos, 'canal': 'tienda'}, 'web'), Promo.vigente({...dos, 'hasta': d(-1)}, 'web'), Promo.vigente({...dos, 'hasta': d(0)}, 'web'), Promo.vigente({...dos, 'desde': d(1)}, 'web'), Promo.vigente({...dos, 'activa': false}, 'web')], [true, false, false, true, false, false]);
  });

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('crear un 3x2 con ejemplo antes de guardar ($ancho)', (t) async {
      final f = ServidorFalso();
      await abrir(t, '/prendas/promociones', servidor: f, tamano: Size(ancho, 900));
      await t.tap(find.text('Crear promoción'));
      await asentar(t);
      await t.tap(find.text('3x2'));
      await asentar(t);
      expect(find.textContaining('Ejemplo:'), findsOneWidget);
      await t.ensureVisible(find.text('Guardar promoción'));
      await t.tap(find.text('Guardar promoción'));
      await asentar(t);
      expect(find.textContaining('Escribe el nombre'), findsOneWidget);
      await t.ensureVisible(find.widgetWithText(TextField, 'Nombre que verá el cliente'));
      await t.enterText(find.widgetWithText(TextField, 'Nombre que verá el cliente'), '3x2 de fin de año');
      await t.ensureVisible(find.text('Guardar promoción'));
      await t.tap(find.text('Guardar promoción'));
      await asentar(t);
      final d = f.llamadas.lastWhere((l) => l.$1 == 'insertar promociones').$2;
      expect([d['tipo'], d['lleva'], d['paga'], d['porcentaje'], d['alcance']], ['nxm', 3, 2, null, 'todo']);
      expect(t.takeException(), isNull);
    });

    testWidgets('crear una guía de medidas y asignarla ($ancho)', (t) async {
      final f = ServidorFalso(), s = await abrir(t, '/prendas/medidas', servidor: f, tamano: Size(ancho, 900));
      await t.tap(find.text('Crear guía'));
      await asentar(t);
      await t.enterText(find.widgetWithText(TextField, 'Nombre'), 'Polos');
      await t.ensureVisible(find.text('Guardar guía'));
      await t.tap(find.text('Guardar guía'));
      await asentar(t);
      expect(find.textContaining('Anota las medidas'), findsOneWidget);
      final celda = find.bySemanticsLabel('Pecho (cm) de la talla S');
      await t.ensureVisible(celda.first);
      await t.enterText(find.descendant(of: celda.first, matching: find.byType(TextField)).evaluate().isEmpty ? celda.first : find.descendant(of: celda.first, matching: find.byType(TextField)), '48');
      final chip = find.widgetWithText(FilterChip, s.categorias.first.nombre);
      await t.ensureVisible(chip);
      await t.tap(chip);
      await t.ensureVisible(find.text('Guardar guía'));
      await t.tap(find.text('Guardar guía'));
      await asentar(t);
      final d = f.llamadas.lastWhere((l) => l.$1 == 'insertar guias_medidas').$2;
      expect(d['filas'], [{'talla': 'S', 'valores': ['48', '', '']}]);
      expect(f.llamadas.any((l) => l.$1 == 'actualizar categorias' && l.$2['guia_id'] != null), isTrue);
      expect(t.takeException(), isNull);
    });

    testWidgets('los que esperan una talla: primero la que ya llegó ($ancho)', (t) async {
      final f = ServidorFalso();
      Mapa a(String id, String v, int stock) => {'id': id, 'tienda_id': 't1', 'variante_id': v, 'nombre': 'Rosa $id', 'telefono': '987000333', 'created_at': '2026-12-20T15:00:00Z', 'avisado_at': null, 'variantes': {'id': v, 'talla': 'M', 'color': 'Azul', 'stock': stock, 'reservado': 0, 'prendas': {'id': 'p1', 'nombre': 'Polo $v'}}};
      f.tablas['avisos']!.addAll([a('1', 'x', 0), a('2', 'x', 0), a('3', 'y', 4)]);
      await abrir(t, '/prendas/avisos', servidor: f, tamano: Size(ancho, 900));
      expect(find.text('Ya llegó: 4'), findsOneWidget);
      expect(find.text('Avisar'), findsOneWidget);
      expect(t.getTopLeft(find.textContaining('Polo y')).dy, lessThan(t.getTopLeft(find.textContaining('Polo x')).dy));
      expect(t.takeException(), isNull);
    });
  }
}
