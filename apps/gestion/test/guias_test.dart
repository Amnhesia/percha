import 'package:comun/comun.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/piezas/comunes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

Mapa _guia([Map<String, Object?> d = const {}]) => {'id': 'g1', 'entorno': 'beta', 'serie': 'T001', 'numero': 5, 'motivo': '01', 'estado': 'prueba', 'comprobante_id': 'otro', 'traslado_id': null, 'comprobantes': null, 'created_at': '2026-12-29T15:00:00Z', 'fecha_emision': '2026-12-29', 'hora_emision': '10:00:00', 'fecha_traslado': '2026-12-30',
  'destinatario': {'tipo_doc': '1', 'num_doc': '12345678', 'nombre': 'LUCIA QUISPE'}, 'partida': {'direccion': 'Jr. Gamarra 740', 'ubigeo': '150115', 'local': 'Principal'}, 'llegada': {'direccion': 'Calle Mercaderes 100', 'ubigeo': '040101', 'local': 'Gamarra 2'},
  'transporte': 'auto', 'placa': null, 'conductor': null, 'transportista': null, 'peso': 2.5, 'bultos': 1, 'unidades': 3, 'items': [{'codigo': 'P1', 'descripcion': 'Polo pima talla M azul', 'cantidad': 3}], 'nota': null, 'token': 'tk', 'xml_path': 'a.xml', 'cdr_path': null, 'sunat_error': null, 'sunat_codigo': null, 'sunat_descripcion': null, 'enlace_sunat': null, ...d};

Future<void> _tocar(WidgetTester t, Finder f) async { await t.ensureVisible(f.first); await t.pump(); await t.tap(f.first); await asentar(t); }
Finder _campo(String e) => find.widgetWithText(TextField, e);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('de una boleta con cliente sale su guía ($ancho)', (t) async {
      final f = ServidorFalso(), c = f.tablas['comprobantes']!.first..addAll({'tipo': '03', 'estado': 'aceptado', 'cliente_tipo_doc': '1', 'cliente_num_doc': '12345678', 'cliente_nombre': 'LUCIA QUISPE', 'cliente_direccion': 'Calle Mercaderes 100'});
      f.tablas['guias']!.add(_guia()); f.respuestas['emitir_guia'] = {'id': 'g1'};
      await abrir(t, '/ventas', servidor: f, tamano: Size(ancho, 1000));
      await _tocar(t, find.text(numeroComprobante(c['serie'], c['numero'])));
      await _tocar(t, find.text('Guía de remisión'));
      expect(find.textContaining('LUCIA QUISPE'), findsWidgets);
      await _tocar(t, find.text('Hacer guía de práctica'));
      expect(find.text('Elige el distrito donde llegan.'), findsOneWidget, reason: 'avisa antes de ir al servidor');
      await _tocar(t, find.text('Distrito')); await t.enterText(find.byType(TextField).last, 'victoria'); await asentar(t); await _tocar(t, find.text('La Victoria'));
      await _tocar(t, find.text('Empresa de transporte'));
      expect(_campo('Licencia de conducir'), findsNothing);
      expect(_campo('RUC de la empresa'), findsOneWidget);
      expect(_campo('Dirección'), findsNothing);
      await _tocar(t, find.text('Camioneta de carga o camión'));
      for (final (k, v) in const [('Placa', 'abc-123'), ('Licencia de conducir', 'Q12345678'), ('Número', '12345678'), ('Nombres', 'Juan'), ('Apellidos', 'Pérez'), ('Peso en kilos', '2,5')]) { await t.ensureVisible(_campo(k)); await t.enterText(_campo(k), v); }
      await _tocar(t, find.text('Hacer guía de práctica'));
      final d = f.llamadas.lastWhere((l) => l.$1 == 'emitir_guia').$2['p_datos'] as Map;
      expect([d['comprobante_id'], d['ubigeo'], d['transporte'], d['peso'], (d['conductor'] as Map)['licencia'], d.containsKey('transportista')], [c['id'], '150115', 'camion', 2.5, 'Q12345678', false]);
      expect(f.llamadas.any((l) => l.$1 == 'sunat' && l.$2['accion'] == 'guia' && l.$2['guia_id'] == 'g1'), isTrue, reason: 'se envía sola al emitirla');
      expect(find.textContaining('No la uses para trasladar'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('cada estado dice qué hacer ($ancho)', (t) async {
      for (final (d, dice) in [
        ({'estado': 'aceptado', 'cdr_path': 'c.zip'}, 'CDR de SUNAT'), ({'estado': 'enviado'}, 'No traslades hasta que figure aceptada'), ({'estado': 'emitido', 'sunat_error': 'Falta la credencial de guías de SUNAT. Cárgala en Ajustes, SUNAT.'}, 'Falta la credencial'),
        ({'estado': 'rechazado', 'sunat_codigo': '3348', 'sunat_descripcion': 'El RUC del transportista no existe'}, 'El RUC del transportista no existe'),
      ]) {
        final f = ServidorFalso(); f.tablas['guias']!.add(_guia(d));
        await abrir(t, '/ventas/guias', servidor: f, tamano: Size(ancho, 1000));
        await _tocar(t, find.text('T001-00000005'));
        expect(find.textContaining(dice), findsWidgets, reason: dice);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('sin el documento del cliente se explica por qué no se puede', (t) async {
    final f = ServidorFalso(), c = f.tablas['comprobantes']!.first..addAll({'tipo': '03', 'estado': 'aceptado', 'cliente_tipo_doc': '0', 'cliente_num_doc': '-', 'cliente_nombre': 'CLIENTE VARIOS'});
    await abrir(t, '/ventas', servidor: f);
    await _tocar(t, find.text(numeroComprobante(c['serie'], c['numero'])));
    await _tocar(t, find.text('Guía de remisión'));
    expect(find.textContaining('necesita el documento del cliente'), findsOneWidget);
    expect(find.text('Hacer guía de práctica'), findsNothing);
  });

  testWidgets('desde un traslado entre locales, y si ya hay guía se abre esa', (t) async {
    final f = ServidorFalso();
    f.tablas['locales']!.add({'id': 'l2', 'tienda_id': 't1', 'nombre': 'Gamarra 2', 'principal': false, 'activo': true, 'codigo_sunat': '0001', 'direccion': null});
    f.tablas['movimientos_stock'] = [{'id': 1, 'referencia_id': 'tr1', 'local_id': 'l2', 'cantidad': 3, 'variantes': {'talla': 'M', 'color': 'Azul', 'prendas': {'nombre': 'Polo pima'}}}];
    f.tablas['traslados']!.add({'id': 'tr1', 'tienda_id': 't1', 'desde_id': 'l1', 'hacia_id': 'l2', 'unidades': 3, 'nota': null, 'created_at': '2026-12-29T15:00:00Z', 'user_id': 'u1'});
    f.tablas['guias']!.add(_guia({'motivo': '04', 'comprobante_id': null, 'traslado_id': 'otro'})); f.respuestas['emitir_guia'] = {'id': 'g1'};
    await abrir(t, '/prendas/traslados', servidor: f, tamano: const Size(1366, 1000));
    await _tocar(t, find.textContaining('3 prendas'));
    await _tocar(t, find.text('Guía de remisión'));
    expect(find.text('De Principal a Gamarra 2, 3 prendas'), findsOneWidget);
    expect(find.text('Distrito'), findsNothing, reason: 'la dirección es la del local');
    await t.enterText(_campo('Peso en kilos'), '4'); await _tocar(t, find.text('Hacer guía de práctica'));
    expect((f.llamadas.lastWhere((l) => l.$1 == 'emitir_guia').$2['p_datos'] as Map)['traslado_id'], 'tr1');
    await _tocar(t, find.byTooltip('Cerrar').last);
    f.tablas['guias']!.first['traslado_id'] = 'tr1';
    await _tocar(t, find.textContaining('3 prendas')); await _tocar(t, find.text('Guía de remisión'));
    expect(find.text('T001-00000005'), findsOneWidget);
  });

  testWidgets('la credencial de guías se comprueba antes de guardarla', (t) async {
    final f = ServidorFalso();
    await abrir(t, '/ajustes?ver=sunat', servidor: f, tamano: const Size(1366, 1600));
    await _tocar(t, find.text('Cargar credencial'));
    await t.enterText(_campo('Id'), 'a1b2'); await t.enterText(find.descendant(of: find.byType(CampoClave), matching: find.byType(TextField)), 'secreta-larga'); await _tocar(t, find.text('Comprobar y guardar'));
    expect(f.llamadas.last.$2, {'accion': 'gre', 'tienda_id': 't1', 'id': 'a1b2', 'clave': 'secreta-larga'});
    expect(find.text('Ya puedes emitir guías'), findsOneWidget);
  });
}
