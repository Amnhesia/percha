import 'package:comun/comun.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/piezas/cliente.dart';
import 'package:gestion/sesion.dart';
import 'package:gestion/tema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

/// Documentos inventados.
const _dni = '00000001', _otro = '00000002', _ruc = '20131312955';

Future<(ServidorFalso, Mapa Function())> _campos(WidgetTester t, Map<String, Mapa> porNumero, {Mapa inicial = const {'tipo_doc': '0'}, bool soloRuc = false, bool alAbrir = false, bool contacto = true}) async {
  t.view.physicalSize = const Size(360, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final f = _PorNumero(porNumero), s = Sesion(f);
  addTearDown(s.dispose);
  await s.entrar('rosa@tienda.test', 'correcta-1');
  await s.iniciar();
  Mapa ultimo = {};
  await t.pumpWidget(Alcance(sesion: s, child: MaterialApp(theme: temaGestion(), home: Scaffold(body: SingleChildScrollView(child: CamposCliente(inicial: inicial, soloRuc: soloRuc, opcional: false, conContacto: contacto, buscarAlAbrir: alAbrir, alCambiar: (x) => ultimo = x))))));
  await asentar(t);
  return (f as ServidorFalso, () => ultimo);
}

class _PorNumero extends ServidorFalso {
  _PorNumero(this.porNumero);
  final Map<String, Mapa> porNumero;
  @override
  Future<Mapa> funcion(String nombre, Mapa cuerpo) async {
    await super.funcion(nombre, cuerpo);
    return porNumero[cuerpo['numero']] ?? {'fuente': null, 'mensaje': 'No se encontró ese DNI. Escribe el nombre a mano', 'reintentar': true};
  }
}

Future<void> _escribir(WidgetTester t, String v) async { await t.enterText(find.byType(TextField).first, v); await asentar(t); }

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('el DNI completa el nombre y pide confirmarlo', (t) async {
    final (_, dato) = await _campos(t, {_dni: {'fuente': 'dni', 'nombre': 'PRUEBA ÑAHUI UNO'}});
    await _escribir(t, _dni);
    expect(dato()['nombre'], 'PRUEBA ÑAHUI UNO');
    expect(find.textContaining('Confírmalo con el cliente'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('al cambiar de documento no queda el nombre de la persona anterior', (t) async {
    final (_, dato) = await _campos(t, {_dni: {'fuente': 'clientes', 'nombre': 'PRUEBA UNO', 'telefono': '987000111', 'direccion': 'Calle 1'}});
    await _escribir(t, _dni);
    expect(dato()['telefono'], '987000111');
    await _escribir(t, _otro);
    expect([dato()['nombre'], dato()['telefono'], dato()['direccion']], ['', '', '']);
    expect(find.text('Buscar otra vez'), findsOneWidget);
  });

  testWidgets('lo corregido a mano se respeta', (t) async {
    final (_, dato) = await _campos(t, {_dni: {'fuente': 'dni', 'nombre': 'PRUEBA UNO'}});
    await _escribir(t, _dni);
    await t.enterText(find.widgetWithText(TextField, 'Nombre completo'), 'Nombre corregido');
    await _escribir(t, _otro);
    expect(dato()['nombre'], 'Nombre corregido');
  });

  testWidgets('RUC sin dirección, de baja o que no figura se explica', (t) async {
    const b = '20000000001';
    final (_, dato) = await _campos(t, {
      _ruc: {'fuente': 'sunat', 'nombre': 'EMPRESA SIN DIRECCION', 'direccion': null, 'estado': 'ACTIVO', 'condicion': 'HABIDO'},
      b: {'fuente': 'sunat', 'nombre': 'EMPRESA DE BAJA', 'direccion': 'Av. 1', 'estado': 'BAJA DEFINITIVA', 'condicion': 'NO HABIDO'},
      '20100070970': {'fuente': null, 'mensaje': 'El RUC no figura en el padrón de SUNAT', 'reintentar': false},
    }, soloRuc: true);
    await _escribir(t, _ruc);
    expect(find.textContaining('no publica la dirección'), findsOneWidget);
    await _escribir(t, b);
    expect(find.textContaining('BAJA DEFINITIVA y NO HABIDO'), findsOneWidget);
    expect(dato()['direccion'], 'Av. 1');
    await _escribir(t, '20100070970');
    expect(find.text('Ver en SUNAT'), findsOneWidget);
    expect(find.text('Buscar otra vez'), findsNothing);
    expect(dato()['nombre'], '');
    expect(t.takeException(), isNull);
  });

  testWidgets('un pedido con RUC trae la razón social sin tocar nada', (t) async {
    final (f, dato) = await _campos(t, {_ruc: {'fuente': 'sunat', 'nombre': 'EMPRESA PRUEBA', 'direccion': 'Av. 2', 'estado': 'ACTIVO', 'condicion': 'HABIDO'}}, inicial: {'tipo_doc': '6', 'num_doc': _ruc, 'nombre': 'Lucía Prueba'}, soloRuc: true, alAbrir: true);
    expect(dato()['nombre'], 'EMPRESA PRUEBA');
    expect(f.llamadas.where((l) => l.$1 == 'consulta-documento').length, 1);
  });

  testWidgets('si no lo encuentra, conserva el nombre que puso el cliente', (t) async {
    final (_, dato) = await _campos(t, {}, inicial: {'tipo_doc': '1', 'num_doc': _dni, 'nombre': 'Lucía Prueba'}, alAbrir: true);
    expect(dato()['nombre'], 'Lucía Prueba');
  });

  testWidgets('al crear una tienda, el RUC trae la razón social', (t) async {
    final f = ServidorFalso(plataforma: true);
    f.tablas['miembros']!.clear();
    await abrir(t, '/plataforma', servidor: f);
    await t.tap(find.text('Crear tienda').first);
    await asentar(t);
    await t.enterText(find.widgetWithText(TextField, 'RUC (opcional por ahora)'), _ruc);
    await asentar(t);
    expect(find.text('SUPERINTENDENCIA NACIONAL'), findsOneWidget);
    expect(f.llamadas.lastWhere((l) => l.$1 == 'consulta-documento').$2.containsKey('tienda_id'), isFalse);
    await t.enterText(find.widgetWithText(TextField, 'RUC (opcional por ahora)'), '2013131295');
    await asentar(t);
    expect(find.text('SUPERINTENDENCIA NACIONAL'), findsNothing);
  });

  testWidgets('en Ajustes, el RUC completo trae los datos solo', (t) async {
    await abrir(t, '/ajustes');
    await t.enterText(find.widgetWithText(TextField, 'RUC'), '20100070970');
    await asentar(t);
    expect(find.text('SUPERINTENDENCIA NACIONAL'), findsOneWidget);
    expect(find.text('Av. Garcilaso 1472'), findsOneWidget);
  });
}
