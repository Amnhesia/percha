import 'package:comun/comun.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/main.dart';
import 'package:gestion/sesion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'servidor_falso.dart';

Future<Sesion> abrir(WidgetTester t, String ruta, {ServidorFalso? servidor, Size tamano = const Size(1366, 900), bool entrar = true}) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final s = Sesion(servidor ?? ServidorFalso());
  addTearDown(s.dispose);
  if (entrar) await s.entrar('rosa@tienda.test', 'correcta-1');
  await s.iniciar();
  await t.pumpWidget(GestionApp(s, inicial: ruta));
  await asentar(t);
  return s;
}

/// Avanza lo necesario sin esperar animaciones que no terminan.
Future<void> asentar(WidgetTester t) async { for (var i = 0; i < 8; i++) { await t.pump(const Duration(milliseconds: 150)); } await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40))); await t.pump(); }

const tamanos = {'computadora': Size(1366, 900), 'tableta': Size(960, 1000), 'celular': Size(360, 740)};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  const rutas = ['/hoy', '/vender', '/prendas', '/prendas/nueva', '/prendas/p1', '/prendas/ingreso', '/ventas', '/ventas/pedidos', '/ventas/separaciones', '/ventas/cobrar', '/ventas/guias', '/ventas/gastos', '/ventas/pagos', '/ventas/caja', '/ventas/clientes', '/ventas/reportes', '/web', '/web/whatsapp', '/web/entregas', '/web/datos', '/web/cupones', '/web/reclamos', '/web/diseno', '/ajustes', '/ajustes?ver=sunat', '/ajustes?ver=venta', '/ajustes?ver=equipo', '/ajustes?ver=mapa', '/ajustes?ver=locales', '/ajustes?ver=cambios', '/ajustes/comprobantes', '/mas', '/prendas/traslados', '/prendas/promociones', '/prendas/medidas', '/prendas/avisos', '/web/visitas', '/elegir'];
  for (final e in tamanos.entries) {
    for (final r in rutas) {
      testWidgets('$r en ${e.key} se dibuja completa', (t) async {
        await abrir(t, r, tamano: e.value);
        expect(t.takeException(), isNull);
        expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'nada se queda cargando');
      });
    }
    testWidgets('constructor con diseño en ${e.key}', (t) async {
      final f = ServidorFalso(), s = Sesion(f);
      await s.entrar('a@b.c', 'correcta-1');
      f.tablas['tienda_web']!.first['borrador'] = plantillas.first.crear(s.datosWeb(todas: true)).aMapa();
      await abrir(t, '/web/diseno', servidor: f, tamano: e.value);
      expect(t.takeException(), isNull);
      expect(find.text('Lo nuevo ya está colgado'), findsWidgets);
    });
    testWidgets('la plataforma en ${e.key}', (t) async {
      final f = ServidorFalso(plataforma: true);
      f.tablas['miembros']!.clear();
      await abrir(t, '/plataforma', servidor: f, tamano: e.value);
      expect(t.takeException(), isNull);
      expect(find.text('Retama'), findsOneWidget);
    });
  }

  testWidgets('no se entra sin sesión y un dato malo se explica', (t) async {
    await abrir(t, '/ventas', entrar: false);
    expect(find.text('Entra a tu tienda'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Correo'), 'rosa@tienda.test');
    await t.enterText(find.widgetWithText(TextField, 'Contraseña'), 'mala');
    await t.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await asentar(t);
    expect(find.text('El correo o la contraseña no coinciden.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Contraseña'), 'correcta-1');
    await t.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await asentar(t);
    expect(find.text('Vendido hoy'), findsOneWidget);
  });

  testWidgets('la web está cerrada hasta completar la gestión', (t) async {
    final f = ServidorFalso(gestionLista: false, publicada: false);
    await abrir(t, '/web', servidor: f);
    expect(find.textContaining('Complétala primero'), findsOneWidget);
    expect(find.text('Editar el diseño'), findsNothing);
  });

  testWidgets('la guía aparece hasta publicar, con los pasos en orden', (t) async {
    await abrir(t, '/hoy', servidor: ServidorFalso(publicada: false));
    expect(find.text('Deja tu tienda lista'), findsOneWidget);
    final x = [for (final p in ['1. La gestión', '2. La web', '3. Publicar']) t.getTopLeft(find.text(p)).dx];
    expect(x[0] < x[1] && x[1] < x[2], isTrue);
  });

  testWidgets('un vendedor no ve la web, los reportes ni los ajustes', (t) async {
    await abrir(t, '/web', servidor: ServidorFalso(rol: 'vendedor'));
    expect(find.text('Tus ventas de hoy'), findsOneWidget);
    expect(find.text('Mi web'), findsNothing);
  });

  testWidgets('el check autoriza y retira la prenda', (t) async {
    final f = ServidorFalso();
    await abrir(t, '/web', servidor: f);
    await t.tap(find.text('Por autorizar').last);
    await asentar(t);
    expect(f.llamadas.any((l) => l.$1 == 'actualizar prendas' && l.$2['web_estado'] == 'publicada'), isTrue);
    expect(f.tablas['prendas']!.firstWhere((p) => p['id'] == 'p2')['web_estado'], 'publicada');
  });

  testWidgets('venta completa: lector, cobro con vuelto y envío a SUNAT', (t) async {
    final f = ServidorFalso();
    final s = await abrir(t, '/vender', servidor: f);
    await t.enterText(find.byType(TextField).first, 'P1-0-1');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await asentar(t);
    expect(s.venta.unidades, 1);
    await t.tap(find.widgetWithText(FilledButton, 'Cobrar'));
    await asentar(t);
    await t.enterText(find.widgetWithText(TextField, 'Con cuánto paga'), '150');
    await asentar(t);
    expect(find.text('S/ 20.10'), findsOneWidget);
    await t.tap(find.text('Cobrar y emitir'));
    await asentar(t);
    expect(t.takeException(), isNull);
    final v = f.llamadas.firstWhere((l) => l.$1 == 'vender').$2;
    expect(v['p_items'], [{'variante_id': 'v1-0-1', 'cantidad': 1}]);
    expect((v['p_pagos'] as List).single['monto'], 129.9);
    expect(find.text('Da de vuelto'), findsOneWidget);
    expect(find.textContaining('Aceptado por SUNAT'), findsOneWidget);
    expect(s.venta.vacia, isTrue);
  });

  testWidgets('no deja vender lo que no hay', (t) async {
    final s = await abrir(t, '/vender');
    await t.enterText(find.byType(TextField).first, 'P1-0-2'); // stock 0
    await t.testTextInput.receiveAction(TextInputAction.search);
    await asentar(t);
    expect(s.venta.vacia, isTrue);
    expect(find.textContaining('No queda Jean'), findsOneWidget);
  });

  testWidgets('la factura pide RUC antes de cobrar', (t) async {
    final f = ServidorFalso(), s = await abrir(t, '/vender', servidor: f);
    s.venta.agregar(s.prendas.first, s.prendas.first.variantes.first);
    await t.tap(find.text('Todo'));
    await asentar(t);
    await t.tap(find.text('Factura'));
    await asentar(t);
    await t.tap(find.widgetWithText(FilledButton, 'Cobrar'));
    await asentar(t);
    expect(find.text('La factura necesita el RUC del cliente.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'RUC del cliente'), '20131312955');
    await asentar(t);
    expect(find.text('Encontrado en SUNAT'), findsOneWidget);
    expect(s.venta.cliente['nombre'], 'SUPERINTENDENCIA NACIONAL');
  });

  testWidgets('arrastrar un cuadro lo mueve y se guarda en el borrador', (t) async {
    final f = ServidorFalso();
    Bloque titulo(String x) => Bloque(id: x, tipo: 'titulo', p: {'texto': 'Título $x'});
    f.tablas['tienda_web']!.first['borrador'] = Diseno(paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [titulo('uno'), titulo('dos'), titulo('tres')])]).aMapa();
    await abrir(t, '/web/diseno', servidor: f, tamano: const Size(1500, 900));
    final g = await t.startGesture(t.getCenter(find.text('Título tres')), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(0, -30));
    await t.pump();
    await g.moveTo(t.getTopLeft(find.text('Título uno')) + const Offset(20, 2));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    await g.up();
    await asentar(t);
    await t.pump(const Duration(seconds: 2));
    final b = Diseno.de(f.tablas['tienda_web']!.first['borrador'] as Mapa).inicio.bloques;
    expect([for (final x in b) x.id], ['tres', 'uno', 'dos']);
    // y uno nuevo desde el panel
    await t.tap(find.text('Cuadro de venta'));
    await t.pump(const Duration(seconds: 2));
    await asentar(t);
    expect(Diseno.de(f.tablas['tienda_web']!.first['borrador'] as Mapa).inicio.bloques.length, 4);
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('soltar en el espacio vacío deja el cuadro al lado del más cercano', (t) async {
    final f = ServidorFalso();
    Bloque titulo(String x, int ancho) => Bloque(id: x, tipo: 'titulo', ancho: ancho, p: {'texto': 'Título $x'});
    f.tablas['tienda_web']!.first['borrador'] = Diseno(paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [titulo('angosto', 4), titulo('medio', 12), titulo('ultimo', 4)])]).aMapa();
    await abrir(t, '/web/diseno', servidor: f, tamano: const Size(1500, 900));
    final g = await t.startGesture(t.getCenter(find.text('Título ultimo')), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(0, -30));
    await t.pump();
    await g.moveTo(Offset(t.getTopRight(find.text('Título angosto')).dx + 300, t.getCenter(find.text('Título angosto')).dy));
    await t.pump();
    await g.moveBy(const Offset(4, 0));
    await t.pump();
    await g.up();
    await asentar(t);
    await t.pump(const Duration(seconds: 2));
    expect([for (final x in Diseno.de(f.tablas['tienda_web']!.first['borrador'] as Mapa).inicio.bloques) x.id], ['angosto', 'ultimo', 'medio']);
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('un pedido nuevo suma en la barra al instante', (t) async {
    final f = ServidorFalso(), s = await abrir(t, '/hoy', servidor: f);
    expect(s.pedidosNuevos, 1);
    f.tablas['pedidos']!.add({...f.tablas['pedidos']!.first, 'id': 'o9', 'numero': 25});
    f.avisoPedido!(true);
    await asentar(t);
    expect(s.pedidosNuevos, 2);
  });
}
