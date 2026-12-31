import 'dart:convert';
import 'dart:io';

import 'package:comun/comun.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tienda/control.dart';
import 'package:tienda/main.dart';
import 'package:tienda/paginas/shalom.dart';

/// Respuestas reales del servidor, guardadas de una tienda de prueba.
Mapa dato(String n) => Mapa.from(jsonDecode(File('test/datos/$n.json').readAsStringSync()) as Map);

class Tienda {
  final llamadas = <(String, Mapa)>[];
  final respuestas = <String, Object?>{'tienda_publica': dato('tienda'), 'pedido_publico': dato('pedido'), 'comprobante_publico': dato('comprobante'), 'reclamo_publico': dato('reclamo'), 'crear_pedido': {'token': 'abc'}, 'registrar_reclamo': 'rec1'};
  Future<Object?> rpc(String f, Mapa d) async {
    llamadas.add((f, d));
    final r = respuestas[f];
    if (r is ErrorServidor) throw r;
    return r;
  }
  Mapa? de(String f) => llamadas.where((l) => l.$1 == f).lastOrNull?.$2;
}

Future<void> asentar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) { await t.pump(const Duration(milliseconds: 150)); }
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
  await t.pump();
}

Future<(Control, Tienda)> abrir(WidgetTester t, String ruta, {Size tamano = const Size(390, 844), Tienda? tienda, Map<String, int> bolsa = const {}}) async {
  SharedPreferences.setMockInitialValues({if (bolsa.isNotEmpty) 'bolsa_retama': jsonEncode(bolsa)});
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final x = tienda ?? Tienda(), c = Control(rpc: x.rpc, funcion: x.rpc);
  await t.pumpWidget(TiendaApp(c, inicial: ruta));
  await asentar(t);
  return (c, x);
}

final jean = listaDe(dato('tienda')['prendas']).firstWhere((p) => p['nombre'] == 'Jean recto índigo');
final varianteConStock = listaDe(jean['variantes']).firstWhere((v) => entero(v['stock']) > 1);

Future<void> tocar(WidgetTester t, Finder f) async { await Scrollable.ensureVisible(t.element(f), alignment: .5); await asentar(t); await t.tap(f); await asentar(t); }

void main() {
  final id = jean['id'];
  for (final (n, tam) in const [('computadora', Size(1366, 900)), ('tableta', Size(820, 1100)), ('celular', Size(360, 740))]) {
    for (final r in ['/', '/retama', '/retama/catalogo', '/retama/catalogo?q=zzz', '/retama/prenda/$id', '/retama/prenda/no-existe', '/retama/bolsa', '/retama/pedido/x', '/retama/comprobante', '/retama/reclamos', '/retama/reclamo/x', '/retama/cambios', '/retama/privacidad', '/cpe/x', '/retama/nada']) {
      testWidgets('${r.replaceFirst('$id', 'jean')} en $n', (t) async {
        await abrir(t, r, tamano: tam);
        expect(t.takeException(), isNull);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      });
    }
    testWidgets('bolsa con prendas en $n', (t) async {
      await abrir(t, '/retama/bolsa', tamano: tam, bolsa: {varianteConStock['id'] as String: 2});
      expect(t.takeException(), isNull);
      expect(find.text('Jean recto índigo'), findsOneWidget);
    });
  }

  testWidgets('sin talla no se agrega; con talla sí y la bolsa la cuenta', (t) async {
    final (c, _) = await abrir(t, '/retama/prenda/$id');
    await tocar(t, find.text('Agregar a la bolsa'));
    expect(c.enBolsa, 0);
    expect(find.text('Toca una talla para agregar la prenda.'), findsOneWidget);
    await tocar(t, find.byWidgetPredicate((w) => w is BotonTalla && w.talla == varianteConStock['talla']));
    await tocar(t, find.text('Agregar a la bolsa'));
    expect(t.takeException(), isNull);
    expect(c.enBolsa, 1);
    await t.tap(find.text('Ver bolsa'));
    await asentar(t);
    expect(find.text('Mi bolsa'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('«Dónde estamos» sale en el menú y muestra el pin solo si la tienda lo permite', (t) async {
    final d = Mapa.from(dato('tienda'));
    for (final permite in [true, false]) {
      final x = Tienda();
      x.respuestas['tienda_publica'] = {...d, 'web': {...Mapa.from(d['web'] as Map), 'mostrar_mapa': permite, 'mapa': permite ? '-12.065123,-77.014987' : null}};
      await abrir(t, '/retama/ubicacion', tienda: x);
      expect(t.widgetList<MapaGoogle>(find.byType(MapaGoogle)).map((m) => m.lugar), permite ? ['-12.065123,-77.014987'] : isEmpty);
      t.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
      await asentar(t);
      expect(find.widgetWithText(ListTile, 'Dónde estamos'), permite ? findsOneWidget : findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('talla agotada: guía de medidas y «avísame»', (t) async {
    final x = Tienda(), d = Mapa.from(dato('tienda')), v = listaDe(jean['variantes']).firstWhere((v) => v['color'] == listaDe(jean['variantes']).first['color']);
    x.respuestas['tienda_publica'] = {...d, 'web': {...Mapa.from(d['web'] as Map), 'guias': [{'id': 'g1', 'nombre': 'Jeans', 'columnas': ['Cintura'], 'filas': [{'talla': '${v['talla']}', 'valores': ['71 cm']}], 'nota': 'Mide sin apretar'}]},
      'prendas': [for (final p in listaDe(d['prendas'])) p['id'] == jean['id'] ? {...p, 'guia_id': 'g1', 'variantes': [for (final y in listaDe(p['variantes'])) y['id'] == v['id'] ? {...y, 'stock': 0} : y]} : p]};
    await abrir(t, '/retama/prenda/${jean['id']}', tienda: x);
    await tocar(t, find.text('Guía de medidas'));
    expect(find.text('71 cm'), findsOneWidget);
    await t.tap(find.byTooltip('Cerrar'));
    await asentar(t);
    await tocar(t, find.widgetWithText(BotonTalla, '${v['talla']}'));
    expect(find.text('Agregar a la bolsa'), findsNothing);
    await tocar(t, find.text('Avísame cuando llegue la talla ${v['talla']}'));
    await t.enterText(find.widgetWithText(TextField, 'Tu nombre'), 'Rosa');
    await t.enterText(find.widgetWithText(TextField, 'Celular con WhatsApp'), '987000333');
    x.respuestas['avisame'] = ErrorServidor('Acepta que te escribamos por WhatsApp');
    await t.tap(find.text('Avísame'));
    await asentar(t);
    expect(find.text('Acepta que te escribamos por WhatsApp'), findsOneWidget);
    x.respuestas['avisame'] = null;
    await t.tap(find.byType(CheckboxListTile));
    await t.pump();
    await t.tap(find.text('Avísame'));
    await asentar(t);
    expect([x.de('avisame')!['p_variante'], x.de('avisame')!['p_acepta']], [v['id'], true]);
    expect(t.takeException(), isNull);
  });

  testWidgets('la bolsa aplica la promoción, y el cupón no se suma', (t) async {
    final x = Tienda(), d = Mapa.from(dato('tienda')), precio = decimal(jean['precio_oferta'] ?? jean['precio']);
    x.respuestas['tienda_publica'] = {...d, 'web': {...Mapa.from(d['web'] as Map), 'promociones': [{'id': 'k', 'nombre': '2x1 en jeans', 'tipo': 'nxm', 'lleva': 2, 'paga': 1, 'alcance': 'prendas', 'prenda_ids': [jean['id']], 'con_ofertas': true}]}};
    final (c, _) = await abrir(t, '/retama/bolsa', tienda: x, bolsa: {varianteConStock['id'] as String: 2});
    expect([c.subtotal, c.descuentoPromo], [redondear(precio * 2), precio]);
    c.cupon = {'codigo': 'DIEZ', 'porcentaje': 10};
    expect(c.descuento, 0);
    expect(find.text('2x1 en jeans', skipOffstage: false), findsWidgets);
    await t.pumpWidget(const SizedBox());
    await abrir(t, '/retama/prenda/${jean['id']}', tienda: x);
    expect(find.textContaining('lleva 2 y paga 1', skipOffstage: false), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('cuenta cada visita una sola vez al día y sin datos de la persona', (t) async {
    final (c, x) = await abrir(t, '/retama/prenda/${jean['id']}');
    await c.contar('visita');
    await c.contar('prenda', jean['id'] as String);
    final l = [for (final y in x.llamadas) if (y.$1 == 'contar_web') '${y.$2['p_tipo']}:${y.$2['p_detalle']}'];
    expect(l.toSet(), {'visita:', 'origen:directo', 'vio:', 'prenda:${jean['id']}'});
    expect(l.length, 4);
    expect(x.de('contar_web')!.keys.toSet(), {'p_clave', 'p_tipo', 'p_detalle'});
    final u = Uri.parse('https://t.pe/');
    expect([Control.origenDe('https://l.instagram.com/?u=x', u), Control.origenDe('', Uri.parse('https://t.pe/#/retama?utm_source=facebook')), Control.origenDe('https://t.pe/otra', u), Control.origenDe('https://www.google.com.pe/', u), Control.origenDe('https://blog.pe/', u)], ['instagram', 'facebook', 'directo', 'google', 'otro']);
  });

  testWidgets('pagar con QR: se confirma solo, y se puede decir que pagó otra persona', (t) async {
    final x = Tienda(), d = Mapa.from(dato('pedido'));
    x.respuestas['pedido_publico'] = {...d, 'estado': 'nuevo', 'pagado': false, 'automatico': true, 'metodo_pago': 'yape', 'operacion': null, 'comprobante_token': null, 'reservado': true, 'pago': {'destino': '987654321', 'titular': 'Rosa', 'qr': 't1/web/qr.png'}};
    await abrir(t, '/retama/pedido/abc', tienda: x);
    expect(find.byWidgetPredicate((w) => w is Image && w.semanticLabel == 'QR para pagar con Yape'), findsOneWidget);
    expect(find.textContaining('se confirma solo en unos segundos'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Código u operación'), '446');
    await t.enterText(find.widgetWithText(TextField, 'Quién pagó, si fue otra persona'), 'Juan Perez');
    await tocar(t, find.text('Ya pagué'));
    expect(x.de('informar_pago_pedido'), {'p_token': 'abc', 'p_operacion': '446', 'p_paga': 'Juan Perez'});
    x.respuestas['pedido_publico'] = {...d, 'estado': 'preparando', 'pagado': true, 'pago': null};
    await t.pump(const Duration(seconds: 5));
    await asentar(t);
    expect(find.text('Pago confirmado'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final ancho in const [340.0, 1366.0]) {
    testWidgets('pagar por transferencia: cada cuenta con su CCI para copiar ($ancho)', (t) async {
      final x = Tienda(), d = Mapa.from(dato('pedido'));
      x.respuestas['pedido_publico'] = {...d, 'estado': 'nuevo', 'pagado': false, 'automatico': true, 'metodo_pago': 'transferencia', 'operacion': null, 'comprobante_token': null, 'reservado': true,
        'pago': {'destino': 'BCP: 191-0000000-0-00 | CCI 00219100000000000000\nBanco de la Nación: 04-000-000000', 'numero': '900000001', 'titular': 'Rosa', 'qr': null}};
      String? copiado;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async { if (c.method == 'Clipboard.setData') copiado = '${(c.arguments as Map)['text']}'; return null; });
      await abrir(t, '/retama/pedido/abc', tienda: x, tamano: Size(ancho, 900));
      for (final n in ['BCP', '191-0000000-0-00', 'CCI 00219100000000000000', 'Banco de la Nación', '04-000-000000']) { expect(find.text(n), findsOneWidget, reason: n); }
      expect(find.textContaining('enviarlo al celular 900000001'), findsOneWidget);
      expect(find.textContaining('número de operación que te salió'), findsOneWidget);
      expect(find.byTooltip('Copiar'), findsNWidgets(3));
      await tocar(t, find.byTooltip('Copiar').at(1));
      expect(copiado, '00219100000000000000');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('pago en línea: rechazo con su motivo, y luego aprobado', (t) async {
    final x = Tienda(), d = Mapa.from(dato('pedido')), usadas = <Mapa>[];
    Object? responde = ErrorServidor('Tu tarjeta no tiene fondos');
    x.respuestas['pedido_publico'] = {...d, 'estado': 'nuevo', 'pagado': false, 'metodo_pago': 'en_linea', 'operacion': null, 'comprobante_token': null, 'reservado': true, 'pago': {'destino': null, 'titular': null, 'qr': null, 'culqi': {'llave': 'pk_test_a', 'correo': 'rosa@example.com', 'pruebas': true}}};
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = Control(rpc: x.rpc, funcion: (f, m) async { usadas.add(m); final r = responde; if (r is ErrorServidor) throw r; return r; });
    await t.pumpWidget(TiendaApp(c, inicial: '/retama/pedido/abc'));
    await asentar(t);
    expect(find.textContaining('Modo de pruebas'), findsOneWidget);
    final pagar = find.textContaining('Pagar S/');
    await tocar(t, pagar);
    expect(find.text('Tu tarjeta no tiene fondos'), findsOneWidget);
    expect(usadas.single, {'accion': 'pagar', 'token': 'abc', 'centimos': 13990, 'tipo': 'tarjeta', 'fuente': 'tkn_test_prueba'});
    await tocar(t, find.text('Yape').last);
    await t.enterText(find.widgetWithText(TextField, 'Celular de tu Yape'), '987000111');
    await t.enterText(find.widgetWithText(TextField, 'Código de aprobación (6 dígitos)'), '123456');
    responde = {'pagado': true};
    x.respuestas['pedido_publico'] = {...d, 'estado': 'preparando', 'pagado': true, 'pago': null};
    await tocar(t, pagar);
    expect([usadas.last['tipo'], usadas.last['codigo']], ['yape', '123456']);
    expect(find.text('Pago confirmado'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('una tienda personal no ofrece boleta, factura ni buscar comprobantes', (t) async {
    final x = Tienda(), d = Mapa.from(dato('tienda'));
    x.respuestas['tienda_publica'] = {...d, 'tienda': {...Mapa.from(d['tienda'] as Map), 'ruc': null, 'personal': true}};
    await abrir(t, '/retama/bolsa', tienda: x, bolsa: {varianteConStock['id'] as String: 2});
    for (final n in ['Boleta', 'Factura', 'Busca tu comprobante', 'S/ 700']) { expect(find.textContaining(n, skipOffstage: false), findsNothing, reason: n); }
    expect(find.text('DNI (opcional)', skipOffstage: false), findsWidgets);
    expect(t.takeException(), isNull);
  });

  for (final (cual, tam) in const [('computadora', Size(1366, 1000)), ('celular', Size(360, 740))]) {
    testWidgets('pagar por partes: se ve cuánto falta y cada código, y la factura sale al completar ($cual)', (t) async {
      const consulta = 'percha-consulta-documento';
      final x = Tienda(), base = {...dato('pedido'), 'estado': 'nuevo', 'entrega': 'recojo', 'costo_envio': 0, 'subtotal': 50, 'total': 50, 'pagado': false, 'metodo_pago': 'yape', 'operacion': null, 'comprobante_token': null, 'automatico': true, 'por_partes': true, 'reservado': true,
        'tipo_doc': '6', 'documento': '20131312955', 'nombre': 'EMPRESA DE PRUEBA S.A.C.', 'ruc_existe': null, 'abonado': 0, 'falta': 50, 'parte': null, 'abonos': <Object>[], 'pasos': <String, Object>{}, 'pago': {'destino': '987654321', 'titular': 'Rosa', 'qr': null}};
      x.respuestas['pedido_publico'] = base;
      await abrir(t, '/retama/pedido/abc', tamano: tam, tienda: x);
      expect(x.de(consulta), {'pedido': 'abc'}, reason: 'la razón social se revisa antes de que llegue el pago');
      expect(find.text('Gracias. Pedido N.° 1'), findsOneWidget, reason: 'a una empresa no se le dice «EMPRESA»');
      expect(find.textContaining('Podrás consultar tu comprobante aquí'), findsOneWidget);
      expect(find.text('Ticket de pago'), findsNothing);
      expect(find.text('Paga S/ 50.00 con Yape'), findsOneWidget);

      await tocar(t, find.text('Pagar por partes'));
      await t.enterText(find.widgetWithText(TextField, 'Pago ahora'), '60');
      await tocar(t, find.text('Usar este monto'));
      expect(find.text('Solo faltan S/ 50.00'), findsOneWidget);
      expect(x.de('pagar_parte'), isNull);
      await t.enterText(find.widgetWithText(TextField, 'Pago ahora'), '20');
      await tocar(t, find.text('Usar este monto'));
      x.respuestas['pedido_publico'] = {...base, 'parte': 20, 'ruc_existe': true};
      await t.pump(const Duration(seconds: 5));
      await asentar(t);
      expect(x.de('pagar_parte'), {'p_token': 'abc', 'p_monto': 20.0});
      expect(find.text('Paga S/ 20.00 con Yape'), findsOneWidget);
      expect(find.textContaining('después te faltarán S/ 30.00'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, 'Código u operación'), '123');
      await tocar(t, find.text('Ya pagué'));
      expect(x.de('informar_pago_pedido'), {'p_token': 'abc', 'p_operacion': '123', 'p_paga': '', 'p_monto': 20.0});

      final uno = {'medio': 'yape', 'monto': 20, 'nombre': 'Rosa Qui*', 'codigo': '123', 'cuando': '2026-12-29T22:05:02Z'}, dos = {'medio': 'yape', 'monto': 30, 'nombre': 'Juan Per*', 'codigo': '456', 'cuando': '2026-12-29T23:10:00Z'};
      x.respuestas['pedido_publico'] = {...base, 'ruc_existe': true, 'abonado': 20, 'falta': 30, 'abonos': [uno]};
      await t.pump(const Duration(seconds: 5));
      await asentar(t);
      expect(find.text('Recibimos S/ 20.00. Te faltan S/ 30.00.'), findsOneWidget);
      expect(find.text('Pago por partes'), findsOneWidget);
      expect(find.textContaining('Código de seguridad 123'), findsOneWidget);
      expect(find.text('Paga S/ 30.00 con Yape'), findsOneWidget);
      expect(find.text('Ver comprobante'), findsNothing);
      expect(t.takeException(), isNull);

      x.respuestas['pedido_publico'] = {...base, 'ruc_existe': true, 'estado': 'preparando', 'pagado': true, 'pago': null, 'abonado': 50, 'falta': 0, 'abonos': [uno, dos], 'pago_at': '2026-12-29T23:10:00Z', 'pasos': {'preparando': '2026-12-29T23:10:01Z'},
        'comprobante': {'tipo': '01', 'serie': 'F001', 'numero': 7, 'estado': 'aceptado', 'prueba': true, 'cuando': '2026-12-29T23:10:01Z'}, 'comprobante_token': 'tok'};
      await t.pump(const Duration(seconds: 5));
      await asentar(t);
      for (final n in ['Pago confirmado', 'Ticket de pago', 'Factura F001-00000007', 'Ver comprobante', 'Enlace de tu compra', 'Copiar enlace', 'Listo para recoger']) { expect(find.text(n), findsOneWidget, reason: n); }
      for (final n in ['Código de seguridad 123', 'Código de seguridad 456', 'Aceptada por SUNAT (de prueba, sin valor tributario)', 'RUC 20131312955']) { expect(find.textContaining(n), findsOneWidget, reason: n); }
      expect(find.textContaining('Paga S/'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('si el RUC no existe se avisa, y un pedido cancelado dice qué hacer con lo pagado', (t) async {
    final x = Tienda(), d = {...dato('pedido'), 'pagado': true, 'pago': null, 'comprobante_token': null, 'comprobante_espera': true, 'tipo_doc': '6', 'documento': '20999999991', 'nombre': 'X', 'ruc_existe': false, 'abonado': 139.9, 'falta': 0, 'abonos': <Object>[]};
    x.respuestas['pedido_publico'] = d;
    await abrir(t, '/retama/pedido/abc', tienda: x);
    expect(find.textContaining('no figura en SUNAT. Escríbenos'), findsOneWidget);
    expect(find.text('Comprobante pendiente de emisión'), findsOneWidget);
    expect(find.text('Ticket de pago'), findsOneWidget);
    expect(find.text('Ver comprobante'), findsNothing);
    x.respuestas['pedido_publico'] = {...d, 'ruc_existe': true, 'comprobante_espera': false, 'comprobante_token': 'tok',
      'comprobante': {'tipo': '01', 'serie': 'F001', 'numero': 7, 'estado': 'aceptado'}};
    for (var i = 0; i < 4; i++) { await t.pump(const Duration(seconds: 5)); }
    await asentar(t);
    expect(find.text('Ticket de pago'), findsOneWidget);
    expect(find.text('Ver comprobante'), findsOneWidget);
    expect(find.text('Comprobante pendiente de emisión'), findsNothing);
    x.respuestas['pedido_publico'] = {...d, 'estado': 'cancelado', 'pagado': false, 'motivo_cancelacion': 'Sin stock', 'abonado': 20, 'falta': 119.9};
    for (var i = 0; i < 4; i++) { await t.pump(const Duration(seconds: 5)); }
    await asentar(t);
    expect(find.textContaining('Habías pagado S/ 20.00'), findsOneWidget);
    expect(find.text('Ticket de pago'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('hacer un pedido manda solo lo necesario y vacía la bolsa', (t) async {
    final (c, x) = await abrir(t, '/retama/bolsa', bolsa: {varianteConStock['id'] as String: 2});
    await tocar(t, find.text('Hacer pedido'));
    expect(x.de('crear_pedido'), isNull, reason: 'faltan datos');
    await t.enterText(find.widgetWithText(TextField, 'Nombre y apellidos'), 'Lucía Prueba');
    await t.enterText(find.widgetWithText(TextField, 'Celular con WhatsApp'), '987123456');
    await tocar(t, find.text('Yape'));
    await tocar(t, find.textContaining('Acepto que'));
    await tocar(t, find.text('Hacer pedido'));
    final d = x.de('crear_pedido')!;
    expect(d['p_items'], [{'variante_id': varianteConStock['id'], 'cantidad': 2}], reason: 'el precio lo pone el servidor');
    expect((d['p_datos'] as Map)['metodo_pago'], 'yape');
    expect((d['p_datos'] as Map)['entrega'], 'recojo');
    expect(c.enBolsa, 0);
    expect(find.textContaining('Gracias'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  const consulta = 'percha-consulta-documento';
  TextField campo(WidgetTester t, String n) => t.widget<TextField>(find.widgetWithText(TextField, n, skipOffstage: false));
  Future<void> escribe(WidgetTester t, String n, String v) async { await t.enterText(find.widgetWithText(TextField, n), v); await t.pump(const Duration(milliseconds: 600)); await asentar(t); }

  for (final (cual, tam) in const [('computadora', Size(1366, 900)), ('celular', Size(360, 740))]) {
    testWidgets('con el DNI se llena el nombre; si se corrige el DNI, se retira ($cual)', (t) async {
      final x = Tienda()..respuestas[consulta] = {'fuente': 'dni', 'nombre': 'ROSA QUISPE DE LA PRUEBA'};
      await abrir(t, '/retama/bolsa', tamano: tam, tienda: x, bolsa: {varianteConStock['id'] as String: 1});
      await escribe(t, 'DNI (opcional)', '00000001');
      expect(x.de(consulta), {'web': 'retama', 'tipo': 'dni', 'numero': '00000001'});
      expect(campo(t, 'Nombre y apellidos').controller!.text, 'Rosa Quispe de La Prueba');
      expect(find.textContaining('Encontramos tu nombre'), findsOneWidget);
      expect(t.takeException(), isNull);
      await escribe(t, 'DNI (opcional)', '0000000');
      expect(campo(t, 'Nombre y apellidos').controller!.text, '', reason: 'era de otra persona');
      expect(find.text('Falta 1 dígito'), findsOneWidget);
    });

    testWidgets('con el RUC se llenan la razón social y la dirección del envío, y se pide factura ($cual)', (t) async {
      final x = Tienda()..respuestas[consulta] = {'fuente': 'sunat', 'nombre': 'EMPRESA DE PRUEBA S.A.C.', 'calle': 'AV. PRUEBA 123', 'distrito': 'La Victoria', 'estado': 'ACTIVO', 'condicion': 'HABIDO'};
      await abrir(t, '/retama/bolsa', tamano: tam, tienda: x, bolsa: {varianteConStock['id'] as String: 1});
      await escribe(t, 'DNI (opcional)', '20131312955');
      expect(x.de(consulta), {'web': 'retama', 'tipo': 'ruc', 'numero': '20131312955'}, reason: 'un RUC en el campo de DNI pasa solo a factura');
      expect(campo(t, 'Razón social').controller!.text, 'EMPRESA DE PRUEBA S.A.C.');
      await tocar(t, find.text('Envío').first);
      expect(campo(t, 'Dirección y número').controller!.text, 'AV. PRUEBA 123');
      expect(campo(t, 'Distrito').controller!.text, 'La Victoria');
      await tocar(t, find.text('Recojo en tienda'));
      await t.enterText(find.widgetWithText(TextField, 'Celular con WhatsApp'), '987123456');
      await tocar(t, find.text('Yape'));
      await tocar(t, find.textContaining('Acepto que'));
      await tocar(t, find.text('Hacer pedido'));
      final d = x.de('crear_pedido')!['p_datos'] as Map;
      expect((d['tipo_doc'], d['num_doc'], d['nombre']), ('6', '20131312955', 'EMPRESA DE PRUEBA S.A.C.'));
      expect(t.takeException(), isNull);
    });
  }

  // ---------- Shalom ----------
  final agencias = [
    [7, 'Av Tahuantinsuyo', 'Av. Tahuantinsuyo N° 739', 'La Esperanza', 'Trujillo', 'La Libertad', -8.08, -79.04, 'Lunes a sábados de 8:00 a 20:00'],
    [9, 'Morropon', 'Jr. Adrianzén N° 099', 'Morropon', 'Morropon', 'Piura', -5.18, -79.97, 'Lunes a sábados de 8:00 a 18:00'],
    [11, 'Fiori', 'Av. Miguel Angel N° 235, cerca de Av. Trujillo', 'San Martin de Porres', 'Lima', 'Lima', null, null, null],
  ];
  Tienda conShalom({Object? costo, List<List<Object?>>? lista}) {
    final d = dato('tienda');
    return Tienda()..respuestas['tienda_publica'] = {...d, 'web': {...d['web'] as Map, 'shalom': {'costo': costo, 'plazo': '2 a 4 días'}, 'pagos': ['yape', 'contraentrega']}}..respuestas['agencias_envio'] = lista ?? agencias..respuestas[consulta] = {'fuente': 'dni', 'nombre': 'JUAN PEREZ PRUEBA'};
  }

  test('las agencias se buscan por ciudad, distrito o calle, sin tildes', () {
    final l = [for (final x in agencias) Agencia.de(x)];
    List<int> ids(String q) => [for (final a in buscarAgencias(l, q)) a.id];
    expect(ids(''), [7, 9, 11]);
    expect(ids('trujillo'), [7, 11], reason: 'primero las que están en Trujillo, luego las de una calle con ese nombre');
    expect(ids('adrianzen 099'), [9]);
    expect(ids('Tahuantinsuyo LA LIBERTAD'), [7]);
    expect(ids('zzz'), isEmpty);
    expect(l[1].lugar, 'Morropon, Piura', reason: 'no repite el distrito que se llama como la provincia');
    expect(l[0].km((lat: -8.11, lng: -79.03)), closeTo(3.5, .3));
  });

  for (final (cual, tam) in const [('computadora', Size(1366, 900)), ('celular', Size(360, 740))]) {
    testWidgets('envío por Shalom: se elige la agencia y el DNI es de quien recoge ($cual)', (t) async {
      final x = conShalom();
      await abrir(t, '/retama/bolsa', tamano: tam, tienda: x, bolsa: {varianteConStock['id'] as String: 1});
      expect(x.de('agencias_envio'), isNull, reason: 'la lista se pide solo si elige Shalom');
      expect(find.text('Pago al recibir').evaluate().isNotEmpty || find.textContaining('al recibir').evaluate().isNotEmpty || find.textContaining('Al recibir').evaluate().isNotEmpty, isTrue);
      await tocar(t, find.text('Agencia Shalom, a todo el Perú'));
      expect(find.textContaining('El envío se lo pagas a Shalom al recoger'), findsOneWidget);
      expect(find.text('Al recoger'), findsOneWidget, reason: 'en el resumen no se suma');
      expect(find.widgetWithText(TextField, 'DNI (opcional)'), findsNothing);
      await tocar(t, find.text('Hacer pedido'));
      expect(find.text('Elige la agencia de Shalom donde recogerás'), findsWidgets);
      expect(x.de('crear_pedido'), isNull);

      await tocar(t, find.text('Elegir agencia'));
      expect(find.text('3 agencias'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, 'Ciudad, distrito o calle'), 'esperanza');
      await asentar(t);
      expect(find.text('1 agencia'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.text('Av Tahuantinsuyo'));
      await asentar(t);
      expect(find.text('Agencia Av Tahuantinsuyo'), findsOneWidget);
      expect(find.text('Lunes a sábados de 8:00 a 20:00'), findsOneWidget);

      await escribe(t, 'DNI', '00000001');
      expect(campo(t, 'Nombre y apellidos').controller!.text, 'Juan Perez Prueba');
      await t.enterText(find.widgetWithText(TextField, 'Celular con WhatsApp'), '987123456');
      await tocar(t, find.text('Yape'));
      await tocar(t, find.textContaining('Acepto que'));
      await tocar(t, find.text('Hacer pedido'));
      final d = x.de('crear_pedido')!['p_datos'] as Map;
      expect({for (final k in ['entrega', 'courier', 'agencia_id', 'recibe_doc', 'recibe_nombre', 'num_doc', 'metodo_pago']) k: d[k]},
        {'entrega': 'envio', 'courier': 'shalom', 'agencia_id': 7, 'recibe_doc': '00000001', 'recibe_nombre': 'Juan Perez Prueba', 'num_doc': '00000001', 'metodo_pago': 'yape'});
      expect(d.containsKey('zona'), isFalse);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('puede recoger otra persona, y si la tienda cobra el envío se suma', (t) async {
    final x = conShalom(costo: 15);
    await abrir(t, '/retama/bolsa', tienda: x, bolsa: {varianteConStock['id'] as String: 1});
    await tocar(t, find.text('Agencia Shalom, a todo el Perú'));
    expect(find.text('S/ 15.00'), findsNWidgets(2), reason: 'en la opción y en el resumen');
    await tocar(t, find.text('Elegir agencia'));
    await t.tap(find.text('Morropon'));
    await asentar(t);
    await t.enterText(find.widgetWithText(TextField, 'Nombre y apellidos'), 'Lucía Prueba');
    await t.enterText(find.widgetWithText(TextField, 'Celular con WhatsApp'), '987123456');
    await tocar(t, find.text('Recoge otra persona'));
    expect(find.widgetWithText(TextField, 'DNI (opcional)'), findsOneWidget, reason: 'quien compra ya no lo necesita');
    await tocar(t, find.text('Yape'));
    await tocar(t, find.textContaining('Acepto que'));
    await tocar(t, find.text('Hacer pedido'));
    expect(find.text('Escribe el DNI de quien recoge'), findsWidgets);
    await escribe(t, 'DNI o carné de quien recoge', '00000002');
    expect(campo(t, 'Nombre y apellidos de quien recoge').controller!.text, 'Juan Perez Prueba');
    expect(campo(t, 'Nombre y apellidos').controller!.text, 'Lucía Prueba');
    await tocar(t, find.text('Hacer pedido'));
    final d = x.de('crear_pedido')!['p_datos'] as Map;
    expect((d['nombre'], d['recibe_nombre'], d['recibe_doc'], d['agencia_id']), ('Lucía Prueba', 'Juan Perez Prueba', '00000002', 9));
    expect(t.takeException(), isNull);
  });

  testWidgets('sin la lista de Shalom, la agencia se escribe; sin pago adelantado, Shalom no se ofrece', (t) async {
    final x = conShalom(lista: []);
    await abrir(t, '/retama/bolsa', tienda: x, bolsa: {varianteConStock['id'] as String: 1});
    await tocar(t, find.text('Agencia Shalom, a todo el Perú'));
    await t.enterText(find.widgetWithText(TextField, 'Agencia de Shalom y ciudad'), 'Cutervo, Cajamarca');
    await escribe(t, 'DNI', '00000001');
    await t.enterText(find.widgetWithText(TextField, 'Celular con WhatsApp'), '987123456');
    await tocar(t, find.text('Yape'));
    await tocar(t, find.textContaining('Acepto que'));
    await tocar(t, find.text('Hacer pedido'));
    expect((x.de('crear_pedido')!['p_datos'] as Map)['agencia'], 'Cutervo, Cajamarca');

    final y = conShalom();
    ((y.respuestas['tienda_publica'] as Map)['web'] as Map)['pagos'] = ['contraentrega'];
    await t.pumpWidget(const SizedBox());
    await abrir(t, '/retama/bolsa', tienda: y, bolsa: {varianteConStock['id'] as String: 1});
    expect(find.text('Agencia Shalom, a todo el Perú'), findsNothing);
    expect(t.takeException(), isNull);
  });

  for (final (cual, tam) in const [('computadora', Size(1366, 1000)), ('celular', Size(360, 740))]) {
    testWidgets('ticket Shalom pagado con actualización y recuperación de conexión ($cual)', (t) async {
      final x = Tienda();
      void estado(Mapa resumen) {
        x.respuestas['comprobante_publico'] = {...dato('comprobante'), 'shalom': resumen};
      }
      estado({'estado': 'preparando', 'preparando': '2026-12-29T17:00:00Z'});
      await abrir(t, '/cpe/ticket', tienda: x, tamano: tam);
      expect(find.text('Tu envío por Shalom'), findsOneWidget);
      expect(find.text('29 dic, 12:00'), findsOneWidget);
      expect(find.textContaining('Cuando despachemos'), findsOneWidget);
      expect(x.de('pedido_publico'), isNull);
      estado({'estado': 'enviado', 'enviado': '2026-12-30T16:00:00Z'});
      await tocar(t, find.text('Actualizar envío'));
      expect(x.de('comprobante_publico'), {'p_token': 'ticket'});
      expect(find.text('30 dic, 11:00'), findsOneWidget);
      x.respuestas['comprobante_publico'] = ErrorServidor('Sin conexión');
      Future<void> actualizar() async {
        await t.pump(const Duration(seconds: 21));
        await asentar(t);
      }
      await actualizar();
      expect(find.textContaining('último estado disponible'), findsOneWidget);
      expect(find.text('30 dic, 11:00'), findsOneWidget);
      estado({'estado': 'enviado', 'llego_at': '2026-12-31T14:00:00Z'});
      await actualizar();
      expect(find.textContaining('último estado disponible'), findsNothing);
      expect(find.text('31 dic, 09:00'), findsOneWidget);
      estado({'estado': 'entregado', 'entregado': '2026-12-31T15:00:00Z'});
      await actualizar();
      expect(find.text('31 dic, 10:00'), findsOneWidget);
      expect(find.text('Actualizar envío'), findsNothing);
      final total = x.llamadas.length;
      await actualizar();
      expect(x.llamadas.length, total);
      expect(t.takeException(), isNull);
    });

    testWidgets('el estado de un envío por Shalom: orden, llegada y clave solo con el pago completo ($cual)', (t) async {
      final x = Tienda(), base = {...dato('pedido'), 'estado': 'enviado', 'courier': 'shalom', 'flete_destino': true, 'costo_envio': 0, 'total': 100, 'pagado': false, 'metodo_pago': 'yape', 'abonado': 60, 'falta': 40, 'comprobante_token': null, 'abonos': <Object>[], 'pasos': {'enviado': '2026-12-29T15:00:00Z'},
        'recibe': {'nombre': 'Juan', 'documento': '•••••912'}, 'agencia': {'nombre': 'Av Tahuantinsuyo', 'direccion': 'Av. Tahuantinsuyo N° 739', 'distrito': 'La Esperanza', 'provincia': 'Trujillo', 'departamento': 'La Libertad', 'horario': 'Lunes a sábados de 8:00 a 20:00', 'lat': -8.08, 'lng': -79.04},
        'pago': {'destino': '987654321', 'titular': 'Rosa', 'qr': null}, 'envio': {'orden': '12345678', 'codigo': 'C7P9', 'llego_at': null, 'con_clave': true, 'clave': null}};
      x.respuestas['pedido_publico'] = base;
      await abrir(t, '/retama/pedido/abc', tamano: tam, tienda: x);
      for (final n in ['Tu envío por Shalom', '12345678', 'C7P9', 'Actualizar envío', 'Enviado por Shalom', 'En la agencia', 'Agencia Av Tahuantinsuyo', 'Lo pagas al recoger']) { expect(find.text(n), findsOneWidget, reason: n); }
      expect(find.textContaining('Te faltan S/ 40.00. Cuando completes el pago verás aquí tu clave'), findsOneWidget);
      expect(find.text('Clave de recojo'), findsNothing);
      expect(t.takeException(), isNull);
      x.respuestas['pedido_publico'] = {...base, 'envio': {...base['envio'] as Map, 'rastreo': 'registrado', 'eventos': <Object>[]}};
      await t.pump(const Duration(seconds: 20));
      await asentar(t);
      expect(find.textContaining('Aquí verás cada movimiento'), findsOneWidget);
      x.respuestas['pedido_publico'] = {...base, 'pagado': true, 'pago': null, 'abonado': 100, 'falta': 0, 'envio': {'orden': '12345678', 'codigo': 'C7P9', 'llego_at': '2026-12-30T15:00:00Z', 'con_clave': true, 'clave': '4821', 'rastreo': 'llego', 'eventos': [{'cuando': '2026-12-30T15:00:00Z', 'texto': 'En destino', 'lugar': 'Trujillo'}, {'cuando': '2026-12-29T22:00:00Z', 'texto': 'En tránsito', 'lugar': ''}]}};
      await t.pump(const Duration(seconds: 20));
      await asentar(t);
      expect(find.text('4821'), findsOneWidget);
      expect(find.text('3 de 4 · En la agencia'), findsOneWidget);
      expect(find.textContaining('web de Shalom'), findsNothing, reason: 'Shalom le pediría una cuenta al comprador');
      expect(find.textContaining('Tu pedido ya está en la agencia'), findsOneWidget);
      expect(find.textContaining('dentro de 48 horas'), findsOneWidget);
      expect((find.text('En destino').evaluate().length, find.textContaining('Trujillo, 30 dic').evaluate().length, find.text('En tránsito').evaluate().length), (1, 1, 1), reason: 'los movimientos, del más nuevo al más viejo');
      x.respuestas['pedido_publico'] = {...x.respuestas['pedido_publico'] as Map, 'estado': 'entregado'};
      await tocar(t, find.text('Actualizar envío'));
      expect(find.text('4 de 4 · Entregado'), findsOneWidget);
      expect(find.text('En destino'), findsOneWidget);
      expect(find.text('4821'), findsNothing);
      expect(find.text('Ya lo recogí'), findsNothing);
      expect(find.text('Actualizar envío'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Shalom desde Ver comprobante funciona también antes de migrar el servidor', (t) async {
    final x = Tienda();
    final p = {...dato('pedido'), 'entrega': 'envio', 'estado': 'enviado', 'courier': 'shalom',
      'agencia': {'nombre': 'Trujillo'}, 'envio': {'orden': '12345678', 'codigo': 'C7P9', 'clave': '4821'},
      'comprobante': dato('comprobante')['comprobante'], 'pasos': {'enviado': '2026-12-28T16:00:00Z'}};
    x.respuestas['pedido_publico'] = p;
    await abrir(t, '/retama/pedido/privado', tienda: x);
    await tocar(t, find.text('Ver comprobante'));
    expect(find.text('28 dic, 11:00'), findsOneWidget);
    expect(find.text('4821'), findsNothing);
    expect(find.text('C7P9'), findsNothing);
    x.respuestas['pedido_publico'] = {...p, 'envio': {'llego_at': '2026-12-29T20:00:00Z'}};
    await tocar(t, find.text('Actualizar envío'));
    expect(find.text('29 dic, 15:00'), findsOneWidget);
    x.respuestas['pedido_publico'] = {...p, 'comprobante_token': 'otro'};
    await tocar(t, find.text('Actualizar envío'));
    expect(find.text('Tu envío por Shalom'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('envío por Shalom: cuándo debería llegar y «Ya lo recogí»', (t) async {
    String dia(int n) => fechaIso(hoyLima().add(Duration(days: n)));
    String hace(int h) => DateTime.now().toUtc().subtract(Duration(hours: h)).toIso8601String();
    final x = Tienda()..respuestas['pedido_recogido'] = null;
    Mapa con(Mapa envio, {int horas = 2, Object? comprobante}) => {...dato('pedido'), 'estado': 'enviado', 'courier': 'shalom', 'flete_destino': true, 'costo_envio': 0, 'pagado': comprobante != null, 'abonos': <Object>[], 'pasos': {'enviado': hace(horas)}, 'pago': null, 'comprobante': comprobante, 'comprobante_token': null,
      'recibe': {'nombre': 'Juan', 'documento': '•••••912'}, 'agencia': {'nombre': 'Av Tahuantinsuyo'}, 'envio': {'orden': '12345678', 'codigo': 'C7P9', 'llego_at': null, 'con_clave': false, 'clave': null, 'eventos': <Object>[], ...envio}};
    final comprobante = {'tipo': '03', 'serie': 'B001', 'numero': 5, 'estado': 'aceptado', 'prueba': false, 'cuando': hace(3)};
    x.respuestas['pedido_publico'] = {...con({}, comprobante: comprobante), 'estado': 'preparando', 'envio': null, 'pasos': {}};
    await abrir(t, '/retama/pedido/abc', tamano: const Size(360, 740), tienda: x);
    expect(find.text('1 de 4 · En preparación'), findsOneWidget);
    expect(find.text('N.° de orden'), findsNothing);
    x.respuestas['pedido_publico'] = con({'estimado': [dia(1), dia(3)]}, comprobante: comprobante);
    await tocar(t, find.text('Actualizar envío'));
    expect(find.text('2 de 4 · En camino'), findsOneWidget);
    x.respuestas['pedido_publico'] = ErrorServidor('Sin internet');
    await tocar(t, find.text('Actualizar envío'));
    expect(find.textContaining('último estado disponible'), findsOneWidget);
    expect(find.text('2 de 4 · En camino'), findsOneWidget);
    expect(find.text('Debería llegar ${entreDias(dia(1), dia(3))}.'), findsOneWidget);
    expect(find.text('Ya lo recogí'), findsNothing, reason: 'acaba de salir');
    Future<void> luego(Mapa p) async { x.respuestas['pedido_publico'] = p; await t.pump(const Duration(seconds: 20)); await asentar(t); }
    await luego(con({'estimado': [dia(-3), dia(-1)]}, horas: 90));
    expect(find.textContaining('último estado disponible'), findsNothing);
    expect(find.textContaining('Está demorando más de lo normal'), findsOneWidget);
    expect(find.text('Ya lo recogí'), findsNothing, reason: 'sin pagar no se cierra');
    await luego(con({'llego_at': hace(1)}, comprobante: comprobante));
    await tocar(t, find.text('Ya lo recogí'));
    await tocar(t, find.text('Todavía no'));
    expect(x.llamadas.where((l) => l.$1 == 'pedido_recogido'), isEmpty);
    await tocar(t, find.text('Ya lo recogí'));
    x.respuestas['pedido_publico'] = {...con({'llego_at': hace(1)}, comprobante: comprobante), 'estado': 'entregado'};
    await tocar(t, find.text('Sí, lo tengo'));
    expect(x.llamadas.lastWhere((l) => l.$1 == 'pedido_recogido').$2, {'p_token': 'abc'});
    expect(find.textContaining('Tu pedido fue entregado'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('si otro comprador acaba de consultar, se insiste solo; y si ya escribe su nombre, no', (t) async {
    final x = Tienda()..respuestas[consulta] = {'fuente': null, 'ocupado': true};
    await abrir(t, '/retama/bolsa', tienda: x, bolsa: {varianteConStock['id'] as String: 1});
    int veces() => x.llamadas.where((l) => l.$1 == consulta).length;
    await escribe(t, 'DNI (opcional)', '00000001');
    expect(find.text('Buscando'), findsOneWidget);
    x.respuestas[consulta] = {'fuente': 'dni', 'nombre': 'ROSA QUISPE'};
    await t.pump(const Duration(seconds: 10));
    await asentar(t);
    expect((veces(), campo(t, 'Nombre y apellidos').controller!.text), (2, 'Rosa Quispe'));
    x.respuestas[consulta] = {'fuente': null, 'ocupado': true};
    await escribe(t, 'DNI (opcional)', '00000002');
    await t.enterText(find.widgetWithText(TextField, 'Nombre y apellidos'), 'Lucía');
    await t.pump(const Duration(seconds: 10));
    await asentar(t);
    expect((veces(), campo(t, 'Nombre y apellidos').controller!.text), (3, 'Lucía'));
    expect(find.text('Buscando'), findsNothing);
  });

  testWidgets('lo que la persona escribió no se toca, y una consulta caída no detiene la compra', (t) async {
    final x = Tienda()..respuestas[consulta] = ErrorServidor('Algo falló');
    await abrir(t, '/retama/bolsa', tienda: x, bolsa: {varianteConStock['id'] as String: 1});
    await escribe(t, 'DNI (opcional)', '00000001');
    expect(find.text('No encontramos ese DNI. Escribe tu nombre.'), findsOneWidget);
    await escribe(t, 'Nombre y apellidos', 'Lucía Prueba');
    final van = x.llamadas.where((l) => l.$1 == consulta).length;
    await escribe(t, 'DNI (opcional)', '00000002');
    expect(x.llamadas.where((l) => l.$1 == consulta).length, van, reason: 'ya dijo su nombre: no hace falta buscar');
    expect(campo(t, 'Nombre y apellidos').controller!.text, 'Lucía Prueba');
    // Al pedir factura no se arrastra el DNI, y sin RUC no se envía.
    await tocar(t, find.text('Factura'));
    expect(campo(t, 'RUC').controller!.text, '');
    await tocar(t, find.text('Hacer pedido'));
    expect(find.text('Escribe el RUC para tu factura'), findsOneWidget);
    expect(x.de('crear_pedido'), isNull);
    await escribe(t, 'RUC', '20131312954');
    expect(find.text('Ese RUC no existe: revisa los números'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('si el servidor rechaza el pedido, se explica y la bolsa no se pierde', (t) async {
    final x = Tienda()..respuestas['crear_pedido'] = ErrorServidor('Ese celular no es válido', 'telefono');
    final (c, _) = await abrir(t, '/retama/bolsa', tienda: x, bolsa: {varianteConStock['id'] as String: 1});
    await t.enterText(find.widgetWithText(TextField, 'Nombre y apellidos'), 'Lucía Prueba');
    await t.enterText(find.widgetWithText(TextField, 'Celular con WhatsApp'), '987123456');
    await tocar(t, find.text('Yape'));
    await tocar(t, find.textContaining('Acepto que'));
    await tocar(t, find.text('Hacer pedido'));
    expect(find.text('Ese celular no es válido'), findsOneWidget);
    expect(c.enBolsa, 1);
  });

  testWidgets('una prenda no autorizada no existe para el cliente', (t) async {
    final nombres = [for (final p in listaDe(dato('tienda')['prendas'])) p['nombre']];
    expect(nombres, isNot(contains('Falda plisada')));
    await abrir(t, '/retama/catalogo');
    expect(find.text('Falda plisada'), findsNothing);
  });

  testWidgets('una tienda sin publicar muestra un aviso', (t) async {
    await abrir(t, '/otra', tienda: Tienda()..respuestas['tienda_publica'] = null);
    expect(t.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('sin conexión se explica', (t) async {
    await abrir(t, '/caida', tienda: Tienda()..respuestas['tienda_publica'] = ErrorServidor('No hay conexión. Revisa tu internet e intenta de nuevo.'));
    expect(find.textContaining('No hay conexión'), findsOneWidget);
  });
}
