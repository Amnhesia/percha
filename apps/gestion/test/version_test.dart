import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/version.dart';
import 'package:material_ui/material_ui.dart';

import 'pantallas_test.dart' show abrir, asentar;
import 'servidor_falso.dart';

void main() {
  final original = Version.publicada;
  tearDown(() { Version.publicada = original; Version.hayNueva.value = false; });

  test('solo avisa si lo publicado es más nuevo que lo abierto', () async {
    for (final (p, avisa) in [(null, false), (6, false), (7, false), (8, true)]) {
      Version.hayNueva.value = false; Version.publicada = () async => p;
      await Version.revisar(actual: 7);
      expect(Version.hayNueva.value, avisa, reason: 'publicada: $p');
    }
    Version.hayNueva.value = false; Version.publicada = () async => throw Exception('sin internet');
    await Version.revisar(actual: 7);
    expect(Version.hayNueva.value, false);
  });

  for (final ancho in const [1366.0, 360.0]) {
    testWidgets('el aviso sale en la tienda y no tapa nada ($ancho)', (t) async {
      await abrir(t, '/hoy', servidor: ServidorFalso(), tamano: Size(ancho, 900));
      expect(find.text('Actualizar'), findsNothing);
      Version.publicada = () async => 8;
      await Version.revisar(actual: 7);
      await asentar(t);
      expect(find.textContaining('Hay una versión nueva'), findsOneWidget);
      await t.tap(find.text('Actualizar'));
      await asentar(t);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('también en la administración de tiendas', (t) async {
    Version.hayNueva.value = true;
    await abrir(t, '/plataforma', servidor: ServidorFalso(plataforma: true), tamano: const Size(1366, 900));
    expect(find.text('Actualizar'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
