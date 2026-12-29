import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:comun/comprobante_pdf.dart';
import 'package:comun/comun.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'ayuda.dart';

void main() {
  test('montos', () {
    expect(soles(1234567.895), 'S/ 1,234,567.90');
    expect(soles(-0.001), 'S/ 0.00');
    expect(leerMonto('S/ 1,200.50'), 1200.5);
    expect(leerMonto('129,90'), 129.9);
    expect(leerMonto('1,200'), 1200);
    expect(leerMonto('abc'), null);
    expect(redondear(1.005), 1.01);
  });
  test('RUC y dirección web', () {
    expect(rucValido('20131312955'), isTrue);
    expect(rucValido('20131312954'), isFalse);
    expect(direccionWeb('Ñusta & Retama S.A.C.'), 'nusta-retama-s-a-c');
    expect(coincide('Vestido camisero ÍNDIGO', 'indigo vest'), isTrue);
  });
  test('los mensajes omiten las líneas sin datos', () {
    final m = redactar('prenda', {'tienda': 'Retama', 'prenda': 'Jean', 'talla': '30', 'color': null, 'precio': null, 'enlace': 'https://x'});
    expect(m, 'Hola, Retama. Me interesa esta prenda:\n*Jean*\nTalla: 30\nhttps://x\n\n¿La tienen disponible?');
    expect(redactar('general', {'tienda': 'Retama'}, propios: {'general': 'Buenas, {tienda}'}), 'Buenas, Retama');
    expect(redactar('general', {'tienda': 'Retama'}, propios: {'general': '  '}), startsWith('Hola, Retama'));
    expect('${enlaceWhatsapp('a b', celular: '987 654 321')}', 'https://wa.me/51987654321?text=a%20b');
    for (final x in mensajesWa) {
      final usadas = RegExp(r'\{(\w+)\}').allMatches(x.texto).map((v) => v.group(1)).toSet();
      expect(x.variables.toSet().containsAll(usadas), isTrue, reason: x.clave);
    }
  });
  test('mover cuadros', () {
    final l = [for (final x in 'abcd'.split('')) Bloque(id: x, tipo: 'texto')];
    String o(List<Bloque> x) => x.map((b) => b.id).join();
    expect(o(moverBloque(l, 'a', 'c', despues: true)), 'bcad');
    expect(o(moverBloque(l, 'd', 'a', despues: false)), 'dabc');
    expect(o(moverBloque(l, 'b', 'b', despues: true)), 'abcd');
    expect(o(moverBloque(l, 'x', 'a', despues: true)), 'abcd');
  });
  test('filas de 12 columnas', () {
    final l = [for (final (i, a) in [8, 4, 6, 6, 3, 3, 3, 3, 7].indexed) Bloque(id: '$i', tipo: 'texto', ancho: a)];
    expect(filasDe(l, 1200).map((f) => f.length), [2, 2, 4, 1]);
    expect(filasDe(l, 400).map((f) => f.length), [1, 1, 1, 1, 2, 2, 1]);
  });
  test('el diseño se guarda y se recupera igual', () {
    for (final p in plantillas) {
      final d = p.crear(tiendaDePrueba());
      expect(Diseno.de(jsonDecode(jsonEncode(d.aMapa())) as Mapa).huella, d.huella, reason: p.clave);
      expect(d.paginas.expand((x) => x.bloques).map((b) => b.id).toSet().length, d.paginas.expand((x) => x.bloques).length);
    }
    final roto = Diseno.de({'tema': {'primario': 'rojo'}, 'paginas': []});
    expect(roto.tema.primario, const Tema().primario);
    expect(roto.inicio.bloques, isEmpty);
  });

  Future<void> montar(WidgetTester t, DatosTienda d, Diseno dis, double w, {bool editando = false}) async {
    t.view.physicalSize = Size(w, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final e = Estilo(dis.tema);
    await t.pumpWidget(MaterialApp(theme: e.material, home: Scaffold(body: EntornoWeb(datos: d, diseno: dis, estilo: e, ir: (_) {}, whatsapp: (_) {}, editando: editando,
      child: SingleChildScrollView(child: Column(children: [const Encabezado(enBolsa: 2), for (final p in dis.paginas) LienzoPagina(bloques: p.bloques), const PieWeb()]))))));
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
  }

  testWidgets('cada plantilla se dibuja sin desbordes, con y sin prendas', (t) async {
    for (final p in plantillas) {
      for (final w in [340.0, 390.0, 800.0, 1366.0]) {
        await montar(t, tiendaDePrueba(), p.crear(tiendaDePrueba()), w);
      }
      await montar(t, tiendaDePrueba(prendas: 0), p.crear(tiendaDePrueba(prendas: 0)), 390);
    }
  });
  testWidgets('cada cuadro se dibuja en cualquier ancho', (t) async {
    final todos = [for (final a in [2, 3, 4, 6, 12]) for (final x in tiposBloque) x.crear().con(ancho: a)];
    for (final w in [340.0, 700.0, 1366.0]) {
      for (final ed in [true, false]) {
        await montar(t, tiendaDePrueba(), Diseno(paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: todos)]), w, editando: ed);
      }
    }
  });

  test('PDF de cada tipo en A4 y ticket', () async {
    ByteData f(String n) => ByteData.sublistView(File('lib/letras/$n').readAsBytesSync());
    final l = LetrasPdf(f('Archivo-Regular.ttf'), f('Archivo-Bold.ttf'));
    for (final (tipo, ruc) in [('01', true), ('03', true), ('07', true), ('NV', true), ('NV', false)]) {
      for (final n in [1, 60]) {
        final d = {
          'comprobante': {'tipo': tipo, 'serie': 'B001', 'numero': 12, 'entorno': 'beta', 'estado': 'aceptado', 'fecha_emision': '2026-12-28', 'hora_emision': '14:05:00', 'total': 298.3, 'total_igv': 45.43, 'total_gravado': 252.37, 'total_icbper': .5,
            'cliente_tipo_doc': '1', 'cliente_num_doc': '45678912', 'cliente_nombre': 'Rosa Ñahui', 'hash': 'abc=', 'ref_tipo': '03', 'ref_serie': 'B001', 'ref_numero': 3, 'motivo': 'Cambio de talla'},
          'items': [for (var i = 0; i < n; i++) {'cantidad': 2, 'descripcion': 'Jean recto índigo talla 30', 'codigo': 'P1-IND-30', 'precio': 129.9, 'descuento': i.isEven ? 5 : 0, 'total': 259.8, 'icbper': 0}],
          'pagos': [{'medio': 'yape', 'monto': 298.3}], 'emisor': {'nombre': 'Retama', 'razon_social': 'RETAMA S.A.C.', 'ruc': ruc ? '20000000001' : null, 'direccion': 'Jr. Gamarra 123', 'pie': 'Gracias por tu compra'},
        };
        for (final tk in [true, false]) {
          final b = await comprobantePdf(d, ticket: tk, letras: l);
          expect(b.length, greaterThan(5000));
          final dir = Platform.environment['GUARDAR_PDF'];
          if (dir != null && n == 1) File('$dir/$tipo${ruc ? '' : '-personal'}-${tk ? 'ticket' : 'a4'}.pdf').writeAsBytesSync(b);
        }
      }
    }
  });

  test('último dígito del RUC y dígitos que faltan', () {
    for (final r in ['20131312955', '20100047218', '20100070970', '20000000001']) { expect(rucPorCompletar(r.substring(0, 10)), r); expect(rucValido(r), isTrue); }
    for (final v in ['', '2013131295512', '3013131295', '201313129']) { expect(rucPorCompletar(v), isNull); }
    expect([faltanDigitos('', 8), faltanDigitos('1', 8), faltanDigitos('1234567', 8), faltanDigitos('12345678', 8)], ['', 'Faltan 7 dígitos', 'Falta 1 dígito', '']);
  });
}
