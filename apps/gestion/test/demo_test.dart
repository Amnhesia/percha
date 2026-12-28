import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/areas/acceso.dart';
import 'package:gestion/sesion.dart';
import 'package:gestion/tema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pantallas_test.dart' show asentar, tamanos;
import 'servidor_falso.dart';

class _Anota extends ServidorFalso {
  String? con;
  @override
  Future<void> entrar(String correo, String clave) { con = '$correo $clave'; return super.entrar(correo, clave); }
}

Future<_Anota> _abrir(WidgetTester t, {required bool demo, Size tamano = const Size(1366, 900)}) async {
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final f = _Anota(), s = Sesion(f);
  addTearDown(s.dispose);
  await t.pumpWidget(Alcance(sesion: s, child: MaterialApp(theme: temaGestion(), home: PantallaEntrar(demo: demo))));
  await asentar(t);
  return f;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final e in tamanos.entries) {
    testWidgets('la demostración se entra con un toque en ${e.key}', (t) async {
      final f = await _abrir(t, demo: true, tamano: e.value);
      expect(t.takeException(), isNull);
      expect(find.textContaining('nada llega a SUNAT'), findsOneWidget);
      final b = find.text('Entrar como dueña de Retama');
      await t.ensureVisible(b);
      await t.tap(b);
      await asentar(t);
      expect(f.con, 'retama@percha.demo percha-demo');
    });
  }
  testWidgets('conectada a su servidor no ofrece cuentas de muestra', (t) async {
    await _abrir(t, demo: false);
    expect(find.textContaining('Demostración'), findsNothing);
    expect(find.textContaining('Entrar como'), findsNothing);
    expect(find.textContaining('¿Olvidaste tu contraseña?'), findsOneWidget);
  });
}
