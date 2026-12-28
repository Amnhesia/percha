import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Las pruebas usan las letras reales: con la de prueba los textos miden otra cosa.
Future<void> testExecutable(FutureOr<void> Function() principal) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<ByteData> f(String n) async => ByteData.sublistView(File('lib/letras/$n').readAsBytesSync());
  await (FontLoader('Archivo')..addFont(f('Archivo-Regular.ttf'))..addFont(f('Archivo-SemiBold.ttf'))..addFont(f('Archivo-Bold.ttf'))).load();
  await (FontLoader('ArchivoVar')..addFont(f('ArchivoVar.ttf'))).load();
  for (final n in ['BodoniModa', 'Baloo2', 'JosefinSans', 'Nunito', 'BarlowCondensed', 'ZillaSlab']) {
    await (FontLoader(n)..addFont(f('$n.ttf'))).load();
  }
  await principal();
}
