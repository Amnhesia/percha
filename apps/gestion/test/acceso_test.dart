import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('contraseña olvidada: pide el enlace por correo ($ancho)', (t) async {
      final f = ServidorFalso()..respuestas['acceso'] = <String, dynamic>{'enviado': true};
      await abrir(t, '/hoy', servidor: f, entrar: false, tamano: Size(ancho, 900));
      await t.ensureVisible(find.text('¿Olvidaste tu contraseña?'));
      await t.tap(find.text('¿Olvidaste tu contraseña?'));
      await asentar(t);
      await t.enterText(find.widgetWithText(TextField, 'Tu correo'), 'mal');
      await t.tap(find.text('Enviar enlace'));
      await asentar(t);
      expect(find.text('Revisa el correo.'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, 'Tu correo'), 'rosa@tienda.test');
      await t.tap(find.text('Enviar enlace'));
      await asentar(t);
      expect(f.llamadas.last.$2, {'accion': 'pedir', 'correo': 'rosa@tienda.test'});
      expect(find.text('Revisa tu correo'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('el enlace del correo abre sin sesión y cambia la contraseña ($ancho)', (t) async {
      final f = ServidorFalso()..respuestas['acceso'] = <String, dynamic>{'listo': true};
      await abrir(t, '/clave?t=abc', servidor: f, entrar: false, tamano: Size(ancho, 900));
      final campos = find.byType(TextField);
      await t.enterText(campos.first, 'clave-nueva-1');
      await t.enterText(campos.last, 'clave-nueva-2');
      await t.tap(find.text('Guardar contraseña'));
      await asentar(t);
      expect(find.text('Las dos contraseñas no son iguales.'), findsOneWidget);
      await t.enterText(campos.last, 'clave-nueva-1');
      await t.tap(find.text('Guardar contraseña'));
      await asentar(t);
      expect(f.llamadas.last.$2, {'accion': 'cambiar', 'token': 'abc', 'clave': 'clave-nueva-1'});
      await t.tap(find.text('Entrar'));
      await asentar(t);
      expect(find.text('Entra a tu tienda'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('si no hay correo configurado, dice a quién pedirla', (t) async {
    final f = ServidorFalso()..respuestas['acceso'] = <String, dynamic>{'enviado': false};
    await abrir(t, '/hoy', servidor: f, entrar: false);
    await t.tap(find.text('¿Olvidaste tu contraseña?'));
    await asentar(t);
    await t.enterText(find.widgetWithText(TextField, 'Tu correo'), 'rosa@tienda.test');
    await t.tap(find.text('Enviar enlace'));
    await asentar(t);
    expect(find.textContaining('Pide una contraseña nueva a quien administra tu tienda'), findsOneWidget);
  });

  testWidgets('conectar Culqi y ver que está en pruebas', (t) async {
    final f = ServidorFalso()..respuestas['culqi'] = <String, dynamic>{'conectado': true};
    await abrir(t, '/web/entregas', servidor: f, tamano: const Size(1366, 2400));
    await t.tap(find.text('Conectar mi cuenta de Culqi'));
    await asentar(t);
    await t.enterText(find.widgetWithText(TextField, 'Llave pública'), 'pk_test_a');
    await t.enterText(find.widgetWithText(TextField, 'Llave secreta'), 'sk_test_b');
    f.tablas['pasarelas']!.add({'tienda_id': 't1', 'llave_publica': 'pk_test_a', 'activa': true});
    await t.tap(find.text('Comprobar y conectar'));
    await asentar(t);
    expect(f.llamadas.lastWhere((l) => l.$1 == 'culqi').$2['llave_secreta'], 'sk_test_b');
    expect(find.textContaining('modo de pruebas'), findsOneWidget);
    expect(find.textContaining('percha-culqi?accion=aviso'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
