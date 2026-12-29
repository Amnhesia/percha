import 'package:comun/descarga.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/main.dart';
import 'package:gestion/servidor.dart';
import 'package:gestion/sesion.dart';
import 'package:gestion/venta.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

int _stock(Sesion s) => s.prendas.firstWhere((p) => p.id == 'p1').variantes.firstWhere((v) => v.id == 'v1-0-0').stock;

Future<void> _vender(WidgetTester t, Sesion s) async {
  final p = s.prendas.firstWhere((p) => p.id == 'p1');
  s.venta.agregar(p, p.variantes.firstWhere((v) => v.id == 'v1-0-0'));
  s.notifyListeners();
  await asentar(t);
  await t.tap(find.textContaining('Cobrar').last);
  await asentar(t);
  await t.tap(find.text('Cobrar y emitir'));
  await asentar(t);
}

void main() {
  setUp(() async { SharedPreferences.setMockInitialValues({}); await borrarLocal('copia'); await borrarLocal('ventas_t1'); });

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('se corta el internet, se sigue vendiendo y al volver se envía sola ($ancho)', (t) async {
      final f = ServidorFalso(), s = await abrir(t, '/vender', servidor: f, tamano: Size(ancho, 900));
      final antes = _stock(s);
      if (ancho < 600) { s.venta = Venta(); }
      f.sinRed = true;
      final p = s.prendas.firstWhere((p) => p.id == 'p1');
      s.venta.agregar(p, p.variantes.firstWhere((v) => v.id == 'v1-0-0'));
      final v = await s.vender({'tipo': '03', 'clave': '11111111-2222-4333-8444-555555555555', 'local_id': s.localId}, s.venta.items, [{'medio': 'efectivo', 'monto': 129.9}], total: 129.9);
      s.venta = Venta();
      await asentar(t);
      expect(v['provisional'], isTrue);
      expect((v['datos'] as Map)['sin_conexion'], isTrue);
      expect(_stock(s), antes - 1, reason: 'el equipo descuenta lo que ya vendió');
      expect(find.textContaining('1 venta por enviar'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.text('Ver').first);
      await asentar(t);
      expect(find.textContaining('1 × Jean recto'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.text('Enviar ahora'));
      await asentar(t);
      expect(find.text('Todavía no hay internet.'), findsOneWidget);

      f.sinRed = false;
      await t.tap(find.text('Enviar ahora'));
      await asentar(t);
      final mandada = f.llamadas.where((l) => l.$1 == 'vender').single.$2;
      expect((mandada['p_datos'] as Map)['clave'], '11111111-2222-4333-8444-555555555555');
      expect(s.porEnviar, isEmpty);
      expect(s.sinConexion, isFalse);
      expect(await leerLocal('ventas_t1'), '[]');
      expect(find.text('Todo está enviado.'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('el cajero cobra sin internet y ve la constancia', (t) async {
    final f = ServidorFalso(), s = await abrir(t, '/vender', servidor: f);
    f.sinRed = true;
    await _vender(t, s);
    expect(find.text('Venta guardada'), findsOneWidget);
    expect(find.textContaining('su comprobante se emite solo'), findsOneWidget);
    await t.tap(find.text('Listo'));
    await asentar(t);
    expect(s.venta.lineas, isEmpty);
    f.sinRed = false;
    await s.volver();
    await asentar(t);
    expect(s.porEnviar, isEmpty);
  });

  testWidgets('se abre sin internet con lo guardado, y lo pendiente no se pierde al cerrar', (t) async {
    final f = ServidorFalso(), s = await abrir(t, '/vender', servidor: f);
    f.sinRed = true;
    await _vender(t, s);
    await t.pumpWidget(const SizedBox());
    final otra = Sesion(f);
    addTearDown(otra.dispose);
    await otra.iniciar();
    await t.pumpWidget(GestionApp(otra));
    await asentar(t);
    expect(find.textContaining('1 venta por enviar'), findsOneWidget);
    expect(otra.prendas, hasLength(3));
    await expectLater(otra.salir(), throwsA(isA<ErrorServidor>()));
    expect(f.usuario, 'u1', reason: 'no se cierra la sesión por falta de internet');
    f.sinRed = false;
    await otra.volver();
    await s.volver();
    await asentar(t);
    expect(otra.porEnviar, isEmpty);
    await otra.salir();
    expect(await leerLocal('copia'), isNull, reason: 'al salir no queda nada guardado');
  });

  testWidgets('sin sesión no se entra con la copia, y sin copia se puede reintentar', (t) async {
    final f = ServidorFalso()..sinRed = true;
    await guardarLocal('copia', '{"usuario":"u1"}');
    await abrir(t, '/hoy', servidor: f, entrar: false);
    expect(find.text('Entra a tu tienda'), findsOneWidget);
    await borrarLocal('copia');
    await f.entrar('a@b.c', 'correcta-1');
    final s = Sesion(f);
    addTearDown(s.dispose);
    await s.iniciar();
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(GestionApp(s));
    await asentar(t);
    expect(find.textContaining('No hay conexión'), findsOneWidget);
    f.sinRed = false;
    await t.tap(find.text('Intentar de nuevo'));
    await asentar(t);
    expect(find.text('Vendido hoy'), findsOneWidget);
  });

  testWidgets('con la caja cerrada se cobra en efectivo igual, y se envía al abrirla', (t) async {
    final f = ServidorFalso();
    f.tablas['cajas']!.removeWhere((c) => c['cerrada_at'] == null);
    final s = await abrir(t, '/vender', servidor: f);
    f.sinRed = true;
    s.seCorto();
    await _vender(t, s);
    expect(find.text('Venta guardada'), findsOneWidget);
    await t.tap(find.text('Listo'));
    await asentar(t);
    f..sinRed = false..respuestas['vender'] = ErrorServidor('Abre tu caja para cobrar en efectivo', 'caja');
    await s.volver();
    expect(s.conProblema, 1);
    await t.pump();
    expect(find.textContaining('Abre tu caja para enviar 1 venta'), findsOneWidget);
    f.respuestas.remove('vender');
    await t.pump();
    await t.tap(find.text('Abrir caja').first);
    await asentar(t);
    await t.enterText(find.widgetWithText(TextField, 'Efectivo para dar vuelto'), '50');
    await t.tap(find.text('Abrir caja').last);
    await asentar(t);
    expect(s.porEnviar, isEmpty);
  });

  testWidgets('una venta que el servidor no acepta queda con su motivo; vale y crédito esperan al internet', (t) async {
    final f = ServidorFalso(), s = await abrir(t, '/vender', servidor: f);
    f.sinRed = true;
    await _vender(t, s);
    await t.tap(find.text('Listo'));
    await asentar(t);
    await expectLater(s.vender({'tipo': '03', 'clave': 'x'}, const [], const [{'medio': 'vale', 'monto': 1}], total: 1), throwsA(isA<ErrorServidor>()));
    f..sinRed = false..respuestas['vender'] = ErrorServidor('Abre tu caja antes de vender', 'caja');
    await s.volver();
    await asentar(t);
    expect(s.sinConexion, isFalse);
    expect(find.textContaining('no se pudo registrar'), findsOneWidget);
    await t.tap(find.text('Ver').first);
    await asentar(t);
    expect(find.text('Abre tu caja antes de vender'), findsOneWidget);
    f.respuestas.remove('vender');
    await t.tap(find.text('Enviar ahora'));
    await asentar(t);
    expect(s.porEnviar, isEmpty);
  });
}
