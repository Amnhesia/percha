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
final _ruc10 = rucPorCompletar('1000000001')!;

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
  _PorNumero(this.porNumero, {super.plataforma});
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

  testWidgets('mientras faltan dígitos lo dice, y completa el último del RUC', (t) async {
    final (f, dato) = await _campos(t, {_ruc: {'fuente': 'sunat', 'nombre': 'EMPRESA PRUEBA', 'direccion': 'Av. 2', 'estado': 'ACTIVO', 'condicion': 'HABIDO'}}, soloRuc: true);
    await _escribir(t, '2013131');
    expect(find.text('Faltan 4 dígitos'), findsOneWidget);
    await _escribir(t, '2013131295');
    expect(find.text('Falta el último dígito del RUC'), findsOneWidget);
    expect(f.llamadas.where((l) => l.$1 == 'consulta-documento'), isEmpty);
    await t.tap(find.text('Completar con 5'));
    await asentar(t);
    expect(dato()['num_doc'], _ruc);
    expect(dato()['nombre'], 'EMPRESA PRUEBA');
    expect(t.takeException(), isNull);
  });

  testWidgets('escribir un RUC en el campo del DNI no busca los primeros ocho dígitos', (t) async {
    final (f, _) = await _campos(t, {_ruc: {'fuente': 'sunat', 'nombre': 'EMPRESA PRUEBA', 'direccion': 'Av. 2', 'estado': 'ACTIVO', 'condicion': 'HABIDO'}});
    for (var n = 7; n <= 11; n++) { await t.enterText(find.byType(TextField).first, _ruc.substring(0, n)); await t.pump(const Duration(milliseconds: 200)); }
    await asentar(t);
    expect([for (final l in f.llamadas.where((l) => l.$1 == 'consulta-documento')) '${l.$2['tipo']} ${l.$2['numero']}'], ['ruc $_ruc']);
  });

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('al crear una tienda, el DNI trae al dueño y el RUC avisa lo que falta ($ancho)', (t) async {
      final f = _PorNumero({_dni: {'fuente': 'dni', 'nombre': 'PRUEBA ÑAHUI UNO'}, _ruc10: {'fuente': 'sunat', 'nombre': 'PRUEBA QUISPE DOS', 'estado': 'ACTIVO', 'condicion': 'HABIDO'}}, plataforma: true);
      f.tablas['miembros']!.clear();
      await abrir(t, '/plataforma', servidor: f, tamano: Size(ancho, 900));
      await t.tap(find.text('Crear tienda').first);
      await asentar(t);
      final ruc = find.widgetWithText(TextField, 'RUC (opcional por ahora)'), dni = find.widgetWithText(TextField, 'DNI del dueño (opcional)');
      String dueno() => t.widget<TextField>(find.widgetWithText(TextField, 'Nombre del dueño')).controller!.text;
      await t.enterText(ruc, _ruc10.substring(0, 10));
      await asentar(t);
      expect(find.text('Falta el último dígito'), findsOneWidget);
      await t.tap(find.text('Completar con ${_ruc10[10]}'));
      await asentar(t);
      expect(find.text('PRUEBA QUISPE DOS'), findsOneWidget);
      expect(dueno(), 'Prueba Quispe Dos');
      await t.enterText(ruc, '');
      await asentar(t);
      expect(dueno(), '');
      await t.ensureVisible(dni);
      await t.enterText(dni, _dni.substring(0, 5));
      await asentar(t);
      expect(find.text('Faltan 3 dígitos'), findsOneWidget);
      await t.enterText(dni, _dni);
      await asentar(t);
      expect(dueno(), 'Prueba Ñahui Uno');
      expect(find.textContaining('Confírmalo con tu cliente'), findsOneWidget);
      expect(f.llamadas.lastWhere((l) => l.$1 == 'consulta-documento').$2, {'tipo': 'dni', 'numero': _dni});
      await t.enterText(dni, _otro);
      await asentar(t);
      expect(dueno(), '');
      expect(find.textContaining('No se encontró ese DNI'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('tienda personal: se crea con el DNI y sin RUC ($ancho)', (t) async {
      final f = _PorNumero({_dni: {'fuente': 'dni', 'nombre': 'PRUEBA ÑAHUI UNO'}}, plataforma: true);
      f.tablas['miembros']!.clear();
      await abrir(t, '/plataforma', servidor: f, tamano: Size(ancho, 900));
      await t.tap(find.text('Crear tienda').first);
      await asentar(t);
      await t.tap(find.text('Personal, con DNI'));
      await asentar(t);
      Finder campo(String e) => find.widgetWithText(TextField, e);
      expect(find.textContaining('RUC (opcional'), findsNothing);
      expect(find.textContaining('Solo dará notas de venta'), findsOneWidget);
      await t.enterText(campo('Nombre de la tienda'), 'Ropa Uno');
      await t.enterText(campo('DNI del dueño'), _dni.substring(0, 6));
      await t.ensureVisible(campo('Correo'));
      await t.enterText(campo('Correo'), 'uno@tienda.test');
      await asentar(t);
      final crear = find.text('Crear tienda y acceso');
      await t.ensureVisible(crear);
      await t.tap(crear);
      await asentar(t);
      expect(f.llamadas.where((l) => l.$1 == 'equipo'), isEmpty);
      await t.ensureVisible(campo('DNI del dueño'));
      await t.enterText(campo('DNI del dueño'), _dni);
      await asentar(t);
      String texto(String e) => t.widget<TextField>(campo(e)).controller!.text;
      expect([texto('Nombre completo'), texto('Nombre del dueño')], ['Prueba Ñahui Uno', 'Prueba Ñahui Uno']);
      await t.ensureVisible(crear);
      await t.tap(crear);
      await asentar(t);
      final x = f.llamadas.lastWhere((l) => l.$1 == 'equipo').$2;
      expect([x['dni'], x['ruc'], x['razon_social'], x['nombre_dueno']], [_dni, '', 'Prueba Ñahui Uno', 'Prueba Ñahui Uno']);
      expect(t.takeException(), isNull);
    });

    testWidgets('tienda personal: solo notas de venta y sin trámites de SUNAT ($ancho)', (t) async {
      final f = ServidorFalso();
      f.tablas['tiendas'] = [{...f.tablas['tiendas']!.first, 'ruc': null, 'dni': _dni, 'razon_social': 'Prueba Ñahui Uno', 'sunat_entorno': 'produccion'}];
      final s = await abrir(t, '/ajustes', servidor: f, tamano: Size(ancho, 900));
      expect(s.personal, isTrue);
      expect(find.textContaining('Vendes con tu DNI $_dni'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, 'RUC (cuando lo tengas)'), _ruc);
      await asentar(t);
      await t.ensureVisible(find.text('Guardar datos'));
      await t.tap(find.text('Guardar datos'));
      await asentar(t);
      expect(find.text('¿Registrar el RUC?'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('tienda personal: ajustes de SUNAT y venta ($ancho)', (t) async {
      final f = ServidorFalso();
      f.tablas['tiendas'] = [{...f.tablas['tiendas']!.first, 'ruc': null, 'dni': _dni, 'sunat_entorno': 'produccion'}];
      await abrir(t, '/ajustes?ver=sunat', servidor: f, tamano: Size(ancho, 900));
      expect(find.text('Tienda personal, sin RUC'), findsOneWidget);
      expect(find.text('Cargar certificado'), findsNothing);
      expect(find.text('Volver a pruebas'), findsNothing);
      expect(find.text('Boleta'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('tienda personal: el mostrador cobra con nota de venta', (t) async {
    final f = ServidorFalso();
    f.tablas['tiendas'] = [{...f.tablas['tiendas']!.first, 'ruc': null, 'dni': _dni, 'sunat_entorno': 'produccion'}];
    final s = await abrir(t, '/vender', servidor: f);
    s.venta.agregar(s.prendas.first, s.prendas.first.variantes.first);
    await t.tap(find.text('Todo'));
    await asentar(t);
    expect(find.text('Nota de venta'), findsOneWidget);
    for (final x in ['Boleta', 'Factura', 'Bolsa plástica']) { expect(find.text(x), findsNothing); }
    expect(t.takeException(), isNull);
  });
}
