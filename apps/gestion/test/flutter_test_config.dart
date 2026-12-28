import 'dart:async';
import 'dart:io';

import 'package:comun/comun.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Las pruebas usan las letras reales: así un texto que se corta en la app también falla aquí.
Future<void> testExecutable(FutureOr<void> Function() prueba) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const d = '../../paquetes/comun/lib/letras';
  Future<void> letra(String familia, List<String> archivos) async {
    final l = FontLoader(familia);
    for (final a in archivos) {
      l.addFont(Future.value(ByteData.sublistView(File('$d/$a').readAsBytesSync())));
    }
    await l.load();
  }
  await letra('Archivo', ['Archivo-Regular.ttf', 'Archivo-Medium.ttf', 'Archivo-SemiBold.ttf', 'Archivo-Bold.ttf']);
  await letra('ArchivoVar', ['ArchivoVar.ttf']);
  for (final x in letras) {
    if (x.archivo != null) await letra(x.familia, [x.archivo!]);
  }
  await prueba();
}
