import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/celular.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir;
import 'servidor_falso.dart';

/// La gestión abierta dentro de Percha Cobros.
void main() {
  setUp(() { SharedPreferences.setMockInitialValues({}); Celular.version = Celular.ultima; });
  tearDown(() => Celular.version = null);
  const celu = Size(390, 844);

  testWidgets('el resumen trae ventas, ganancia y visitas', (t) async {
    await abrir(t, '/hoy', tamano: celu);
    for (final x in ['Vendido hoy', 'Por atender', 'Tu negocio y tu web', 'Ganancia', 'Visitas a tu web', 'Pedidos de la web']) { expect(find.text(x), findsOneWidget, reason: x); }
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Pedidos')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('«Más» lleva a cada parte y se puede volver', (t) async {
    await abrir(t, '/mas', tamano: celu);
    for (final x in ['Comprobantes', 'Por cobrar', 'Visitas', 'Reclamos', 'Cobros de este celular', 'Ajustes de la tienda']) { await t.scrollUntilVisible(find.text(x).last, 200, scrollable: find.byType(Scrollable).first); expect(find.text(x), findsOneWidget, reason: x); }
    expect(find.text('WhatsApp'), findsNothing);
    await t.scrollUntilVisible(find.text('Comprobantes'), -200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Comprobantes')); await t.pumpAndSettle();
    await t.tap(find.byTooltip('Volver a Más')); await t.pumpAndSettle();
    expect(find.text('Ventas y dinero'), findsOneWidget);
  });

  testWidgets('un vendedor no ve ganancias, visitas ni ajustes', (t) async {
    final f = ServidorFalso(rol: 'vendedor');
    await abrir(t, '/hoy', servidor: f, tamano: celu);
    expect(find.text('Tu negocio y tu web'), findsNothing);
    await t.tap(find.text('Más')); await t.pumpAndSettle();
    for (final x in ['Reportes', 'Gastos', 'Visitas', 'Ajustes de la tienda']) { expect(find.text(x), findsNothing, reason: x); }
    expect(find.text('Comprobantes'), findsOneWidget);
  });

  testWidgets('avisa si la app quedó vieja', (t) async {
    Celular.version = Celular.ultima - 1;
    await abrir(t, '/hoy', tamano: celu);
    expect(find.text('Hay una versión nueva de Percha Cobros.'), findsOneWidget);
  });
}
