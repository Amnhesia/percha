import 'package:comun/comun.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<void> tocar(WidgetTester t, Finder f) async { await t.ensureVisible(f); await asentar(t); await t.tap(f); await asentar(t); }
  Mapa pedido(ServidorFalso f, [Mapa d = const {}]) => {...f.tablas['pedidos']!.first, 'estado': 'preparando', 'courier': 'shalom', 'zona': 'Shalom', 'comprobante_id': null, 'total': 100, 'pagado': 60, 'pago_at': null, 'costo_envio': 0, 'flete_destino': true, 'recibe_nombre': 'Juan Pérez Prueba', 'recibe_doc': '45678912',
    'agencia': {'nombre': 'Av Tahuantinsuyo', 'direccion': 'Av. Tahuantinsuyo N° 739, La Esperanza', 'distrito': 'La Esperanza', 'provincia': 'Trujillo', 'departamento': 'La Libertad'}, 'envio_orden': null, 'envio_codigo': null, 'envio_clave': null, 'envio_at': null, 'envio_llego_at': null, ...d};

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('un pedido por Shalom: se copian los datos, se anota el ticket y se avisa ($ancho)', (t) async {
      final copiado = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (m) async { if (m.method == 'Clipboard.setData') copiado.add('${(m.arguments as Map)['text']}'); return null; });
      final f = ServidorFalso();
      f.tablas['pedidos'] = [pedido(f)];
      await abrir(t, '/ventas/pedidos', servidor: f, tamano: Size(ancho, 1500));
      expect(find.text('Shalom, agencia Av Tahuantinsuyo'), findsOneWidget);
      expect(find.text('Recoge Juan Pérez Prueba, 45678912'), findsOneWidget);
      expect(find.text('Lo paga al recoger'), findsOneWidget);
      expect(find.text('Ya salió'), findsNothing);
      await tocar(t, find.text('Copiar datos para Shalom'));
      expect(copiado.single, allOf(contains('Agencia: Av Tahuantinsuyo (La Esperanza, Trujillo, La Libertad)'), contains('Documento: 45678912'), contains('Paga el envío: quien recoge')));

      await tocar(t, find.text('Enviar por Shalom'));
      expect(find.textContaining('El cliente la verá cuando complete su pago'), findsOneWidget);
      final c = find.descendant(of: find.byType(Dialog).evaluate().isEmpty ? find.byType(Scaffold).last : find.byType(Dialog), matching: find.byType(TextField));
      expect(c, findsAtLeastNWidgets(3));
      final n = c.evaluate().length;
      await t.enterText(c.at(n - 3), '12345678');
      await t.enterText(c.at(n - 2), 'c7p9');
      await t.enterText(c.at(n - 1), '4821');
      await asentar(t);
      f.tablas['pedidos'] = [pedido(f, {'estado': 'enviado', 'envio_orden': '12345678', 'envio_codigo': 'C7P9', 'envio_clave': '4821', 'envio_at': '2026-12-29T15:00:00Z'})];
      await tocar(t, find.text('Marcar como enviado'));
      expect(f.llamadas.lastWhere((l) => l.$1 == 'registrar_envio').$2, {'p_id': 'o1', 'p_orden': '12345678', 'p_codigo': 'c7p9', 'p_clave': '4821'});
      expect(find.textContaining('N.° de orden: 12345678'), findsOneWidget, reason: 'el aviso por WhatsApp queda listo');
      expect(find.textContaining('4821'), findsNothing, reason: 'todavía debe: la clave no va en el mensaje');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('la tienda puede dejar la emisión para después del pago', (t) async {
    final f = ServidorFalso();
    f.tablas['tienda_web']!.first['emision_automatica'] = true;
    await abrir(t, '/web/entregas', servidor: f, tamano: const Size(390, 3000));
    await tocar(t, find.text('Emitir la boleta o factura al completar el pago'));
    expect(find.textContaining('El pago queda registrado.'), findsOneWidget);
    await tocar(t, find.text('Guardar'));
    expect(f.tablas['tienda_web']!.first['emision_automatica'], isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('WhatsApp abre el comprobante del pedido con el celular del cliente', (t) async {
    final f = ServidorFalso();
    f.tablas['pedidos'] = [pedido(f, {'id': 'o1', 'comprobante_id': 'f1', 'telefono': '+51 987 654 321', 'pagado': 100, 'pago_at': '2026-12-29T15:00:00Z'})];
    f.tablas['comprobantes']!.first['pedido_id'] = 'o1';
    await abrir(t, '/ventas/pedidos', servidor: f, tamano: const Size(390, 1700));
    await tocar(t, find.text('Comprobante por WhatsApp'));
    expect(find.text('987654321'), findsOneWidget);
    expect(find.textContaining('cpe/tok1'), findsOneWidget);
    expect(find.text('Abrir WhatsApp'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('sin clave se pregunta antes de seguir', (t) async {
    final f = ServidorFalso();
    f.tablas['pedidos'] = [pedido(f)];
    await abrir(t, '/ventas/pedidos', servidor: f, tamano: const Size(1366, 1500));
    await tocar(t, find.text('Enviar por Shalom'));
    await tocar(t, find.text('Marcar como enviado'));
    expect(find.text('¿Seguir sin la clave de recojo?'), findsOneWidget);
    expect(f.llamadas.where((l) => l.$1 == 'registrar_envio'), isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('al llegar a la agencia, el aviso lleva la clave solo si está pagado', (t) async {
    final enviado = {'estado': 'enviado', 'envio_orden': '12345678', 'envio_codigo': 'C7P9', 'envio_clave': '4821', 'envio_at': '2026-12-29T15:00:00Z'};
    for (final pagado in [false, true]) {
      final f = ServidorFalso();
      f.tablas['pedidos'] = [pedido(f, {...enviado, if (pagado) ...{'pago_at': '2026-12-29T15:00:00Z', 'pagado': 100, 'comprobante_id': 'f1'}})];
      await t.pumpWidget(const SizedBox());
      await abrir(t, '/ventas/pedidos', servidor: f, tamano: const Size(1366, 1500));
      expect(find.text('Orden 12345678, código C7P9, clave 4821'), findsOneWidget);
      await tocar(t, find.text('Llegó a la agencia'));
      expect(f.llamadas.where((l) => l.$1 == 'envio_llego'), hasLength(1));
      expect(find.textContaining('Tu clave de recojo es'), pagado ? findsOneWidget : findsNothing);
      expect(find.textContaining('Te faltan S/ 40.00'), pagado ? findsNothing : findsOneWidget);
      expect(find.textContaining('DNI original'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('se activa Shalom en Entregas y pagos ($ancho)', (t) async {
      final f = ServidorFalso();
      await abrir(t, '/web/entregas', servidor: f, tamano: Size(ancho, 2600));
      await tocar(t, find.text('Envío por Shalom a todo el Perú'));
      expect(find.text('El cliente a Shalom, al recoger'), findsOneWidget);
      await tocar(t, find.text('Lo cobro en el pedido'));
      await tocar(t, find.widgetWithText(FilledButton, 'Guardar'));
      expect(find.textContaining('Escribe cuánto cobras por el envío de Shalom'), findsOneWidget);
      expect(f.llamadas.where((l) => l.$1 == 'actualizar tienda_web'), isEmpty);
      await tocar(t, find.text('El cliente a Shalom, al recoger'));
      await tocar(t, find.widgetWithText(FilledButton, 'Guardar'));
      final d = f.llamadas.lastWhere((l) => l.$1 == 'actualizar tienda_web').$2;
      expect((d['shalom'], d['shalom_costo']), (true, null));
      expect(f.llamadas.where((l) => l.$1 == 'agencias'), hasLength(1), reason: 'trae la lista de agencias');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('el rastreo gratis con el celular: vincular, activar en la app y ver que lee', (t) async {
    final f = ServidorFalso();
    f.tablas['tienda_web']!.first['shalom'] = true;
    await abrir(t, '/web/entregas', servidor: f, tamano: const Size(390, 3000));
    expect(find.textContaining('Con tu cuenta de Shalom Pro, Percha Cobros mira'), findsOneWidget);
    expect(find.text('Vincular celular'), findsOneWidget);
    String hace(int min) => DateTime.now().toUtc().subtract(Duration(minutes: min)).toIso8601String();
    final cel = <String, dynamic>{'id': 'c1', 'tienda_id': 't1', 'nombre': 'Celular de caja', 'activo': true, 'vinculado_at': hace(900), 'visto_at': hace(3), 'shalom_at': null};
    Future<void> con(Object? cuando) async { f.tablas['telefonos_pago'] = [{...cel, 'shalom_at': cuando}]; await t.pumpWidget(const SizedBox()); await abrir(t, '/web/entregas', servidor: f, tamano: const Size(390, 3000)); }
    await con(null);
    expect(find.text('Falta conectar tu cuenta en Celular de caja:'), findsOneWidget);
    expect(find.text('Actualizar la app'), findsOneWidget);
    expect(find.textContaining('17TRACK'), findsNothing, reason: 'Shalom ahora pide cuenta: no se ofrece a quien no lo tenía');
    f.tablas['telefonos_pago'] = [{...cel, 'shalom_cuenta_at': hace(2)}];
    await tocar(t, find.text('Ya la conecté'));
    expect(find.textContaining('Última revisión en Shalom con Celular de caja'), findsOneWidget);
    expect(find.textContaining('Falta conectar'), findsNothing);
    await con(hace(2));
    expect(find.textContaining('Celular de caja también lee los avisos de Shalom. Último contacto'), findsOneWidget);
    await con(hace(200));
    expect(find.textContaining('Celular de caja dejó de leer los avisos de Shalom'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('un aviso de Shalom sin reconocer: se elige el pedido y qué dice ($ancho)', (t) async {
      final f = ServidorFalso(), van = {'estado': 'enviado', 'envio_orden': '12345678', 'envio_codigo': 'C7P9', 'envio_at': '2026-12-29T15:00:00Z'};
      f.tablas['tienda_web']!.first['shalom'] = true;
      f.tablas['pedidos'] = [pedido(f, van), {...pedido(f, van), 'id': 'o9', 'numero': 77, 'nombre': 'Rosa Quispe'}];
      f.tablas['avisos_envio'] = [{'id': 'v1', 'tienda_id': 't1', 'texto': 'Tu guía 99887766 tiene novedades', 'lectura': null, 'recibido_at': '2026-12-30T15:00:00Z', 'pedido_id': 'o9', 'estado': 'por_reconocer'}];
      await abrir(t, '/ventas/pedidos', servidor: f, tamano: Size(ancho, 3000));
      expect(find.text('Avisos de Shalom por reconocer'), findsOneWidget);
      await tocar(t, find.text('Elegir pedido'));
      final suyo = find.textContaining('Pedido 77, Rosa Quispe').last;
      await tocar(t, suyo);
      expect(f.llamadas.where((l) => l.$1 == 'resolver_aviso'), isEmpty, reason: 'primero hay que decir qué avisó');
      await tocar(t, find.widgetWithText(ChoiceChip, 'Llegó a la agencia'));
      f.tablas['avisos_envio'] = [];
      await tocar(t, suyo);
      expect(f.llamadas.lastWhere((l) => l.$1 == 'resolver_aviso').$2, {'p_id': 'v1', 'p_pedido': 'o9', 'p_lectura': 'llego'});
      expect(find.text('Avisos de Shalom por reconocer'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('dice cuándo debería llegar y avisa si se demora', (t) async {
    final f = ServidorFalso(), van = {'estado': 'enviado', 'envio_orden': '12345678', 'envio_codigo': 'C7P9'}, hoy = hoyLima();
    String dia(int n) => fechaIso(hoy.add(Duration(days: n)));
    f.tablas['pedidos'] = [
      pedido(f, {...van, 'envio_at': DateTime.now().toUtc().toIso8601String(), 'envio_desde': dia(1), 'envio_hasta': dia(3)}),
      {...pedido(f, {...van, 'envio_at': DateTime.now().toUtc().subtract(const Duration(days: 4)).toIso8601String(), 'envio_desde': dia(-3), 'envio_hasta': dia(-1)}), 'id': 'o8'},
      {...pedido(f, {...van, 'envio_at': DateTime.now().toUtc().subtract(const Duration(days: 6)).toIso8601String()}), 'id': 'o7'},
      {...pedido(f, {...van, 'envio_at': '2026-12-20T15:00:00Z', 'envio_llego_at': '2026-12-22T15:00:00Z'}), 'id': 'o6'},
    ];
    await abrir(t, '/ventas/pedidos', servidor: f, tamano: const Size(390, 5000));
    expect(find.text('Debería llegar ${entreDias(dia(1), dia(3))}.'), findsOneWidget);
    expect(find.textContaining('Ya debería haber llegado'), findsNWidgets(2));
    expect(find.text('Avisar que llegó'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('17TRACK solo para quien ya lo tenía: se cambia la llave, se ve cómo va y se apaga', (t) async {
    final f = ServidorFalso()..respuestas['rastreo'] = <String, dynamic>{'revisadas': 1};
    f.tablas['tienda_web']!.first['shalom'] = true;
    f.tablas['rastreos'] = [{'tienda_id': 't1', 'restantes': 3, 'error': null, 'leido_at': null}];
    await abrir(t, '/web/entregas', servidor: f, tamano: const Size(390, 3000));
    await tocar(t, find.text('Cambiar llave'));
    await t.enterText(find.widgetWithText(TextField, 'Llave de 17TRACK'), ' ABCDEF0123456789ABCDEF0123456789 ');
    f.tablas['rastreos'] = [{'tienda_id': 't1', 'restantes': 200, 'error': null, 'leido_at': '2026-12-30T15:09:00Z'}];
    await tocar(t, find.text('Comprobar y activar'));
    expect(f.llamadas.lastWhere((l) => l.$1 == 'rastreo').$2, {'accion': 'conectar', 'tienda_id': 't1', 'llave': 'ABCDEF0123456789ABCDEF0123456789'});
    expect(find.textContaining('17TRACK activado. Se revisa cada media hora; la última, el'), findsOneWidget);
    expect(find.text('Te quedan 200 envíos en 17TRACK.'), findsOneWidget);
    f.tablas['rastreos'] = [];
    await tocar(t, find.text('Apagar'));
    await tocar(t, find.widgetWithText(FilledButton, 'Apagar'));
    expect(f.llamadas.where((l) => l.$1 == 'rastreo_desconectar'), hasLength(1));
    expect(find.textContaining('17TRACK'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Shalom muestra los avisos siguientes y encuentra una orden fuera de la primera página', (t) async {
    final f = ServidorFalso();
    f.tablas['tienda_web']!.first['shalom'] = true;
    f.tablas['telefonos_pago'] = [{'activo': true, 'tienda_id': 't1', 'shalom_at': DateTime.now().toUtc().subtract(const Duration(hours: 2)).toIso8601String()}];
    f.tablas['pedidos'] = [for (var i = 1; i <= 51; i++) pedido(f, {
      'id': 'p$i', 'numero': i, 'nombre': 'Comprador $i', 'estado': 'enviado', 'envio_orden': '810000$i',
      'envio_codigo': 'C7P9', 'envio_at': '2026-12-29T15:00:00Z',
    })];
    f.tablas['avisos_envio'] = [for (var i = 1; i <= 21; i++) {
      'id': 'v$i', 'tienda_id': 't1', 'texto': 'Aviso de envío $i', 'lectura': 'llego',
      'recibido_at': '2026-12-30T15:00:00Z', 'estado': 'por_reconocer',
    }];
    await abrir(t, '/ventas/pedidos', servidor: f, tamano: const Size(1366, 1500));
    expect(find.text('Ver más pedidos'), findsOneWidget);
    expect(find.textContaining('Hace más de 45 minutos'), findsOneWidget);
    expect(find.text('Elegir pedido'), findsNWidgets(20));
    await tocar(t, find.text('Ver más avisos de Shalom'));
    expect(find.text('Elegir pedido'), findsNWidgets(21));
    await tocar(t, find.text('Elegir pedido').last);
    await t.enterText(find.widgetWithText(TextField, 'Buscar por orden, pedido o nombre'), '81000051');
    await asentar(t);
    await tocar(t, find.textContaining('Pedido 51, Comprador 51').last);
    expect(f.llamadas.lastWhere((l) => l.$1 == 'resolver_aviso').$2, {'p_id': 'v21', 'p_pedido': 'p51', 'p_lectura': 'llego'});
    expect(t.takeException(), isNull);
  });

  testWidgets('el pedido muestra lo que informa Shalom y lo que hay que revisar', (t) async {
    final f = ServidorFalso(), base = {'estado': 'enviado', 'envio_orden': '12345678', 'envio_codigo': 'C7P9', 'envio_at': '2026-12-29T15:00:00Z'};
    f.tablas['pedidos'] = [pedido(f, {...base, 'envio_rastreo': 'en_camino', 'envio_eventos': [{'cuando': '2026-12-30T08:00:00Z', 'texto': 'En tránsito', 'lugar': 'Chimbote'}]}), {...pedido(f, {...base, 'envio_rastreo': 'registrado', 'envio_eventos': <Object>[], 'envio_aviso': 'El rastreo todavía no encuentra este envío'}), 'id': 'o9', 'numero': 99}];
    await abrir(t, '/ventas/pedidos', servidor: f, tamano: const Size(390, 3000));
    expect(find.textContaining('Shalom: En tránsito, Chimbote, 30 dic'), findsOneWidget);
    expect(find.text('Rastreo automático activado, todavía sin movimientos.'), findsOneWidget);
    expect(find.text('El rastreo todavía no encuentra este envío.'), findsOneWidget);
    expect(find.text('Llegó a la agencia'), findsNWidgets(2), reason: 'se puede marcar a mano igual');
    expect(t.takeException(), isNull);
  });
}
