import 'dart:convert';

import 'package:comun/comun.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/piezas/ubicar.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

/// Las consultas se espacian un segundo: se deja pasar el tiempo hasta que terminen.
Future<void> esperar(WidgetTester t) async { for (var i = 0; i < 4; i++) { await t.pump(const Duration(seconds: 1)); await asentar(t); } }

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final pedidos = <String>[];
  void responde(Map<String, List<Mapa>> por) {
    pedidos.clear();
    Cartografia.cliente = MockClient((r) async { pedidos.add(r.url.queryParameters['q'] ?? ''); return http.Response.bytes(utf8.encode(jsonEncode(por[r.url.queryParameters['q']] ?? [])), 200); });
  }
  Mapa lugar(String n, double lat, double lng) => {'display_name': '$n, Lima, 15018, Perú', 'lat': '$lat', 'lon': '$lng'};
  MapaMovible mapa(WidgetTester t) => t.widget(find.byType(MapaMovible));

  test('de coordenadas a pantalla y de vuelta', () {
    for (final z in [5, 12, 19]) {
      const p = (lat: -12.065123, lng: -77.014987);
      final r = MapaMovible.aPunto(MapaMovible.aPixeles(p, z), z);
      expect(r.lat, closeTo(p.lat, 1e-9));
      expect(r.lng, closeTo(p.lng, 1e-9));
    }
    // Cuadro conocido: la plaza Mayor de Lima en el nivel 16.
    final o = MapaMovible.aPixeles((lat: -12.0464, lng: -77.0300), 16) / 256;
    expect([o.dx.floor(), o.dy.floor()], [18745, 34977]);
  });

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('busca la dirección, se arrastra y guarda el punto ($ancho)', (t) async {
      responde({'Jirón Gamarra 740, La Victoria': [lugar('Jirón Gamarra', -12.0651, -77.0149)]});
      final f = ServidorFalso();
      await abrir(t, '/web/datos', servidor: f, tamano: Size(ancho, 900));
      await t.ensureVisible(find.text('Marcar mi tienda'));
      await t.tap(find.text('Marcar mi tienda'));
      await asentar(t);
      expect(pedidos, ['Jirón Gamarra 740, La Victoria']);
      expect([mapa(t).centro.lat, mapa(t).centro.lng, mapa(t).zoom], [-12.0651, -77.0149, 18]);
      // Cuatro movimientos en el mismo cuadro de pantalla: ninguno se pierde.
      final g = await t.startGesture(t.getCenter(find.byType(MapaMovible)) + const Offset(-60, 40), kind: PointerDeviceKind.touch);
      for (var i = 0; i < 4; i++) { await g.moveBy(const Offset(10, 5)); }
      await g.up();
      await t.pump();
      final corrido = MapaMovible.aPixeles(mapa(t).centro, 18) - MapaMovible.aPixeles((lat: -12.0651, lng: -77.0149), 18);
      expect(corrido.dx, closeTo(-40, .01));
      expect(corrido.dy, closeTo(-20, .01));
      final punto = mapa(t).centro;
      await t.ensureVisible(find.text('Guardar esta ubicación'));
      await t.tap(find.text('Guardar esta ubicación'));
      await asentar(t);
      expect(f.tablas['tienda_web']!.first['mapa'], escribirPunto(punto));
      expect(f.tablas['tienda_web']!.first['mostrar_mapa'], isTrue);
      expect(find.text('Mover el pin'), findsOneWidget);
      expect(t.widget<MapaGoogle>(find.byType(MapaGoogle)).lugar, escribirPunto(punto));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('si no encuentra la dirección va al distrito, y acepta un enlace de Google', (t) async {
    responde({'La Victoria, Lima': [lugar('La Victoria', -12.07, -77.02)]});
    await abrir(t, '/web/datos');
    await t.ensureVisible(find.text('Marcar mi tienda'));
    await t.tap(find.text('Marcar mi tienda'));
    await asentar(t);
    await esperar(t);
    expect(pedidos, ['Jirón Gamarra 740, La Victoria', 'La Victoria, Lima']);
    expect(mapa(t).zoom, 15);
    await t.enterText(find.widgetWithText(TextField, 'Busca tu dirección'), 'https://www.google.com/maps/place/X/@-12.1,-77.1,17z/data=!3d-12.066!4d-77.016');
    await t.tap(find.byTooltip('Buscar'));
    await asentar(t);
    expect([mapa(t).centro.lat, mapa(t).centro.lng], [-12.066, -77.016]);
    expect(pedidos.length, 2);
    for (var i = 0; i < 4; i++) { await t.tap(find.byTooltip('Alejar')); await t.pump(); }
    expect(find.text('Acerca más el mapa para guardar'), findsOneWidget);
  });

  testWidgets('varios resultados se pueden elegir, y si el buscador falla se avisa', (t) async {
    responde({'Gamarra': [lugar('Jirón Gamarra', -12.06, -77.01), lugar('Avenida Gamarra', -8.11, -79.02)]});
    final f = ServidorFalso();
    f.tablas['tienda_web']!.first['mapa'] = '-12.065000,-77.014000';
    await abrir(t, '/web/datos', servidor: f);
    await t.ensureVisible(find.text('Mover el pin'));
    await t.tap(find.text('Mover el pin'));
    await asentar(t);
    expect(pedidos, isEmpty);
    expect(mapa(t).centro.lat, -12.065);
    await t.enterText(find.widgetWithText(TextField, 'Busca tu dirección'), 'Gamarra');
    await t.tap(find.byTooltip('Buscar'));
    await esperar(t);
    await t.tap(find.textContaining('Avenida Gamarra'));
    await t.pump();
    expect(mapa(t).centro.lat, -8.11);
    Cartografia.cliente = MockClient((_) async => http.Response('', 503));
    await t.enterText(find.widgetWithText(TextField, 'Busca tu dirección'), 'Otra calle');
    await t.tap(find.byTooltip('Buscar'));
    await esperar(t);
    expect(find.textContaining('El buscador no responde'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('el mapa se muestra solo si la tienda lo permite', (t) async {
    responde({'Jirón Gamarra 740, La Victoria': [lugar('Jirón Gamarra', -12.0651, -77.0149)]});
    final f = ServidorFalso(), web = f.tablas['tienda_web']!;
    await abrir(t, '/ajustes?ver=mapa', servidor: f);
    expect(find.byType(MapaGoogle), findsNothing);
    // Sin pin, el interruptor lleva a marcarlo.
    await t.tap(find.text('Mostrar el mapa en mi web'));
    await asentar(t);
    expect(find.byType(MapaMovible), findsOneWidget);
    final permiso = find.descendant(of: find.byType(UbicarTienda), matching: find.text('Mostrar el mapa en mi web'));
    await t.ensureVisible(permiso);
    await t.tap(permiso);
    await t.pump();
    expect(find.textContaining('Solo tú lo verás'), findsOneWidget);
    await t.ensureVisible(find.text('Guardar esta ubicación'));
    await t.tap(find.text('Guardar esta ubicación'));
    await asentar(t);
    expect([web.first['mapa'], web.first['mostrar_mapa']], ['-12.065100,-77.014900', false]);
    expect(find.text('Apagado: solo tú ves el punto'), findsOneWidget);
    await t.tap(find.text('Mostrar el mapa en mi web'));
    await asentar(t);
    expect(web.first['mostrar_mapa'], isTrue);
    await t.tap(find.text('Quitar el pin'));
    await asentar(t);
    expect([web.first['mapa'], web.first['mostrar_mapa']], [null, false]);
    expect(t.takeException(), isNull);
  });
}
