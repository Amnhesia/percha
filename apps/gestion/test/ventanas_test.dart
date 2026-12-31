import 'package:comun/comun.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/sesion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

/// Toca cada texto en orden (o una acción propia) y comprueba que la ventana final se vea bien.
typedef Paso = Object;

Future<void> _tocar(WidgetTester t, Object paso) async {
  if (paso is Future<void> Function(WidgetTester)) return paso(t);
  final f = switch (paso) { final Finder x => x, final String x when x.startsWith('~') => find.textContaining(x.substring(1)), _ => find.text('$paso') };
  // El buscador se comparte entre los dos tamaños: su texto normal arrastraría lo hallado en la prueba anterior.
  final nombre = paso is Finder ? paso.toString(describeSelf: true) : '$paso';
  expect(f, findsWidgets, reason: 'no está $nombre');
  final el = f.last;
  await Scrollable.maybeOf(t.element(el))?.position.ensureVisible(t.renderObject(el), alignment: .5);
  await asentar(t);
  await t.tap(el);
  await asentar(t);
  expect(t.takeException(), isNull, reason: 'al tocar $nombre');
}

Future<void> Function(WidgetTester) escribir(String campo, String v) => (t) async { await t.enterText(find.widgetWithText(TextField, campo).last, v); await asentar(t); };
Finder ayuda(String x) => find.byTooltip(x);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Mapa vigente(ServidorFalso f) => f.tablas['comprobantes']!.first;
  final casos = <(String, String, List<Paso>, String, ServidorFalso Function()?)>[
    ('distrito', '/ajustes', ['La Victoria, Lima, Lima', escribir('', 'vict')], 'Lima, Lima', null),
    ('certificado', '/ajustes?ver=sunat', [find.widgetWithText(OutlinedButton, 'Cambiar')], 'Clave SOL', null),
    ('numeración', '/ajustes?ver=sunat', [find.widgetWithText(TextButton, 'Cambiar')], 'Numeración', null),
    ('pasar a producción', '/ajustes?ver=sunat', ['Pasar a producción'], '¿Empezar a emitir de verdad?', null),
    ('agregar persona', '/ajustes?ver=equipo', ['Agregar', 'Administrador'], 'Crear acceso', null),
    ('quitar acceso', '/ajustes?ver=equipo', [ayuda('Acciones para Rosa'), 'Cambiar el nombre'], 'Guardar', null),
    ('nueva clave', '/ajustes?ver=equipo', [ayuda('Acciones para Lucía Fernández de la Cruz'), 'Nueva contraseña', 'Crear contraseña'], 'Contraseña nueva', null),
    ('entra efectivo', '/ventas/caja', ['Entra efectivo'], 'Entra efectivo', null),
    ('sale efectivo', '/ventas/caja', ['Sale efectivo'], 'Sale efectivo', null),
    ('cerrar caja', '/ventas/caja', [find.widgetWithText(FilledButton, 'Cerrar caja')], 'Cerrar caja', null),
    ('abrir caja', '/ventas/caja', ['Abrir caja'], 'Efectivo para dar vuelto', () => ServidorFalso()..tablas['cajas']!.clear()),
    ('ver comprobante', '/ventas', ['~B001-'], 'Cambio o devolución', null),
    ('nota de crédito', '/ventas', ['~B001-', 'Cambio o devolución'], '~nota de crédito', null),
    ('baja', '/ventas', ['~F001-'], '~documento del receptor', null),
    ('corregir rechazado', '/ventas', ['~F001-', '~Corregir'], 'Corregir y volver a emitir', null),
    ('nota de venta', '/ventas', ['~B001-', '~Anular'], '¿Anular la nota de venta?', () { final f = ServidorFalso(); vigente(f).addAll({'tipo': 'NV', 'estado': 'registrado'}); return f; }),
    ('confirmar pago', '/ventas/pedidos', ['Confirmar pago'], 'Comprobante del pedido 24', null),
    ('cobrar pedido', '/ventas/pedidos', ['Confirmar pago', '~Continuar'], 'Confirmar pago y emitir', null),
    ('cancelar pedido', '/ventas/pedidos', [find.widgetWithText(TextButton, 'Cancelar')], '¿Cancelar el pedido 24?', null),
    ('escribir al cliente', '/ventas/pedidos', ['WhatsApp'], '~Lucía', null),
    ('agregar cliente', '/ventas/clientes', ['Agregar cliente'], 'Agregar cliente', null),
    ('editar cliente', '/ventas/clientes', [find.byIcon(Icons.edit_outlined)], 'Editar cliente', null),
    ('otras fechas', '/ventas/reportes', ['Otras fechas'], '~fecha', null),
    ('categorías', '/prendas', ['Más', 'Categorías'], 'Categorías', null),
    ('importar', '/prendas', ['Más', 'Importar desde Excel'], 'Importar prendas', null),
    ('archivadas', '/prendas', ['Más', 'Prendas archivadas'], 'Prendas archivadas', null),
    ('quitar ejemplo', '/prendas', ['Quitar'], '¿Quitar las prendas de ejemplo?', null),
    ('ver stock', '/prendas', [ayuda('Acciones para Jean recto de tiro alto con bolsillos'), 'Ver stock y movimientos'], '~B001-12', null),
    ('ajustar stock', '/prendas', [ayuda('Acciones para Jean recto de tiro alto con bolsillos'), 'Ajustar stock'], 'Ajustar stock', null),
    ('etiquetas', '/prendas', [ayuda('Acciones para Jean recto de tiro alto con bolsillos'), 'Imprimir etiquetas'], '~tiqueta', null),
    ('archivar', '/prendas', [ayuda('Acciones para Jean recto de tiro alto con bolsillos'), 'Archivar'], '~¿Archivar', null),
    ('agregar color', '/prendas/nueva', ['Agregar color'], 'Nombre del color', null),
    ('agregar tallas', '/prendas/nueva', ['Agregar tallas', 'Otra talla'], 'Agregar talla', null),
    ('ingreso anterior', '/prendas/ingreso', ['~Textil Gamarra'], 'Textil Gamarra', null),
    ('sacar de línea', '/web', ['Sacar de línea'], '¿Sacar la web de línea?', null),
    ('publicar incompleta', '/web', ['Publicar cambios'], 'Antes de publicar falta', () => ServidorFalso(webLista: false)..tablas['tienda_web']!.first['borrador'] = Diseno(paginas: const [Pagina(id: 'inicio', titulo: 'Inicio')]).aMapa()),
    ('crear cupón', '/web/cupones', ['Crear cupón'], 'Descuento en %', null),
    ('borrar cupón', '/web/cupones', [ayuda('Borrar VERANO15')], '¿Borrar VERANO15?', null),
    ('responder reclamo', '/web/reclamos', ['Hoja 000001-2026'], 'Tu respuesta', null),
    ('mensaje de WhatsApp', '/web/whatsapp', [ayuda('nada')], 'Así llega', null),
    ('mi contraseña', '/hoy', [ayuda('Tu cuenta y ajustes'), 'Cambiar mi contraseña'], '~ontraseña', null),
  ];
  for (final (medida, tam) in const [('computadora', Size(1366, 900)), ('celular', Size(360, 740))]) {
    for (final (nombre, ruta, pasos, espera, servidor) in casos) {
      if (nombre == 'mensaje de WhatsApp') continue;
      testWidgets('$nombre en $medida', (t) async {
        await abrir(t, ruta, servidor: servidor?.call(), tamano: tam);
        for (final p in pasos) { await _tocar(t, p); }
        expect(espera.startsWith('~') ? find.textContaining(espera.substring(1)) : find.text(espera), findsWidgets);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('cada menú de la plataforma en $medida', (t) async {
      ServidorFalso f() => ServidorFalso(plataforma: true)..tablas['miembros']!.clear();
      await abrir(t, '/plataforma', servidor: f(), tamano: tam);
      await _tocar(t, 'Crear tienda');
      expect(find.text('Crear tienda y acceso'), findsOneWidget);
      await _tocar(t, ayuda('Cerrar'));
      for (final (x, y) in [('Contrato y dominio', 'Dominio propio'), ('Nueva contraseña del dueño', '¿Crear otra contraseña?'), ('Suspender', '¿Suspender Retama?')]) {
        await _tocar(t, ayuda('Acciones para Retama'));
        await _tocar(t, x);
        expect(find.text(y), findsWidgets, reason: x);
        await _tocar(t, x == 'Contrato y dominio' ? ayuda('Cerrar') : 'Cancelar');
      }
    });

    testWidgets('panel de cada tipo de cuadro en $medida', (t) async {
      final f = ServidorFalso(), previa = Sesion(f);
      await previa.entrar('a@b.c', 'correcta-1');
      f.tablas['tienda_web']!.first['borrador'] = Diseno(paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [for (final x in tiposBloque) x.crear()])]).aMapa();
      await abrir(t, '/web/diseno', servidor: f, tamano: tam);
      expect(t.takeException(), isNull);
      for (final x in tiposBloque) {
        final cuadro = find.byWidgetPredicate((w) => w is DragTarget<String> && w.key is GlobalKey).at(tiposBloque.indexOf(x));
        await Scrollable.maybeOf(t.element(cuadro))!.position.ensureVisible(t.renderObject(cuadro), alignment: t.getSize(cuadro).height > 400 ? 0 : .3);
        await asentar(t);
        await t.tapAt(t.getTopLeft(cuadro) + const Offset(24, 12));
        await asentar(t);
        expect(find.text(x.descripcion), findsWidgets, reason: '${x.nombre} abre su panel');
        expect(t.takeException(), isNull, reason: x.nombre);
        if (medida == 'celular') { await t.tapAt(const Offset(180, 40)); await asentar(t); }
      }
    });

    testWidgets('páginas, estilo y plantillas en $medida', (t) async {
      final f = ServidorFalso();
      f.tablas['tienda_web']!.first['borrador'] = Diseno(paginas: const [Pagina(id: 'inicio', titulo: 'Inicio'), Pagina(id: 'x1', titulo: 'Nosotros')]).aMapa();
      await abrir(t, '/web/diseno', servidor: f, tamano: tam);
      await _tocar(t, find.text('Páginas'));
      expect(find.text('Nosotros'), findsWidgets);
      if (medida == 'celular') { await t.tapAt(const Offset(180, 40)); await asentar(t); }
      await _tocar(t, find.text('Estilo'));
      await _tocar(t, 'Ver plantillas');
      expect(find.text('Cambiar de plantilla'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
