import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:comun/comprobante_pdf.dart';
import 'package:comun/comun.dart';
import 'package:comun/guia_pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'ayuda.dart';

void main() {
  test('cuándo debería llegar un envío', () {
    expect(entreDias('2027-01-02', '2027-01-04'), 'entre el 2 y el 4 ene');
    expect(entreDias('2026-12-31', '2027-01-02'), 'entre el 31 dic y el 2 ene');
    expect(entreDias('2027-01-02', '2027-01-02'), 'el 2 ene');
    expect(entreDias(null, null), '');
    expect((yaPaso(fechaIso(hoyLima())), yaPaso(fechaIso(hoyLima().subtract(const Duration(days: 1)))), yaPaso(null)), (false, true, false));
  });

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

  Future<void> montar(WidgetTester t, DatosTienda d, Diseno dis, double w, {bool editando = false, bool mapas = false}) async {
    t.view.physicalSize = Size(w, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final e = Estilo(dis.tema);
    await t.pumpWidget(MaterialApp(theme: e.material, home: Scaffold(body: EntornoWeb(datos: d, diseno: dis, estilo: e, ir: (_) {}, whatsapp: (_) {}, editando: editando, mapas: mapas,
      child: SingleChildScrollView(child: Column(children: [ArmazonWeb(suelto: true, enBolsa: 2, contenido: (_) => Column(mainAxisSize: MainAxisSize.min, children: [for (final p in dis.paginas) LienzoPagina(bloques: p.bloques)])), const BarraAbajo(enBolsa: 2), const PieWeb()]))))));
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

  testWidgets('el menú en cada lugar y con cada forma, en celular y computadora', (t) async {
    final propios = [{'texto': 'Vestidos de temporada', 'accion': 'catalogo', 'icono': 'vestido'}, {'texto': 'Ofertas', 'accion': 'catalogo', 'icono': ''}];
    for (final lugar in MenuWeb.lugares.keys) {
      for (final (forma, celular, items) in [('texto', 'menu', const <Mapa>[]), ('linea', 'abajo', propios), ('pildora', 'abajo', const <Mapa>[]), ('caja', 'menu', propios)]) {
        final d = plantillas.first.crear(tiendaDePrueba());
        for (final w in [340.0, 900.0, 1366.0]) {
          await montar(t, tiendaDePrueba(), d.con(menu: MenuWeb(lugar: lugar, forma: forma, celular: celular, items: items, logo: 90, boton: 'Escríbenos', fondo: 'texto')), w);
        }
      }
    }
    expect((lugarMenu(plantillas.first.crear(tiendaDePrueba()).con(menu: const MenuWeb(lugar: 'derecha')), 390), lugarMenu(plantillas.first.crear(tiendaDePrueba()).con(menu: const MenuWeb(lugar: 'derecha')), 1366)), ('oculto', 'derecha'));
    expect(MenuWeb.de(const {'lugar': 'techo', 'logo': 900}).aMapa(), const MenuWeb(logo: 110).aMapa());          // lo que no existe vuelve a lo normal
  });

  test('las plantillas no se repiten y todas se pueden leer', () {
    expect((plantillas.length >= 21, {for (final p in plantillas) p.nombre}.length), (true, plantillas.length));
    for (final p in plantillas) {
      final d = p.crear(tiendaDePrueba()), x = d.tema;
      for (final (a, b, m) in [(x.texto, x.fondo, 7.0), (x.texto, x.suave, 5.0), (x.primario, x.fondo, 3.0)]) { expect(contraste(colorHex(a), colorHex(b)), greaterThanOrEqualTo(m), reason: '${p.nombre}: $a sobre $b'); }
      expect(Diseno.de(jsonDecode(jsonEncode(d.aMapa())) as Mapa).aMapa(), d.aMapa(), reason: p.nombre);          // se guarda y se lee igual
    }
  });

  test('los colores salen del logo y siempre se leen', () {
    // Un logo de 40 x 40: un cuadro del primer color con una franja del segundo, sobre [papel] (null: transparente).
    ColoresLogo logo(int uno, int dos, int? papel) {
      final b = Uint8List(40 * 40 * 4);
      for (var y = 0; y < 40; y++) { for (var x = 0; x < 40; x++) {
        final c = x < 8 || x > 31 || y < 8 || y > 31 ? papel : y > 24 ? dos : uno, i = (y * 40 + x) * 4;
        if (c != null) { b[i] = c >> 16 & 255; b[i + 1] = c >> 8 & 255; b[i + 2] = c & 255; b[i + 3] = 255; }
      } }
      return ColoresLogo.de(b, 40, 40);
    }
    final a = logo(0x8A1538, 0xE8A33D, 0xFFFFFF);
    expect(a.colores, ['#8A1538', '#E8A33D']); expect(a.claro, false);
    expect(a.propuestas.first.tema['primario'], '#8A1538'); expect(a.propuestas.first.tema['fondo'], '#FFFFFF');
    expect(logo(0x8A1538, 0xE8A33D, null).colores, a.colores);          // da igual si trae fondo blanco o transparente
    final blanco = logo(0xFFFFFF, 0xFFFFFF, null); expect(blanco.hay && !blanco.claro, false);
    for (final (x, y, p) in [(0x8A1538, 0xE8A33D, 0xFFFFFF), (0xFFE100, 0xFFE100, null), (0x111111, 0x111111, 0xFFFFFF), (0x00B8D4, 0xFF4081, 0x111111), (0xF8D7DA, 0xF8D7DA, null), (0x0B1F4B, 0xC0C0C0, null)]) {
      final l = logo(x, y, p); expect(l.propuestas, isNotEmpty, reason: '$x');
      for (final o in l.propuestas) {
        final k = {for (final e in o.tema.entries) e.key: colorHex('${e.value}')};
        expect(contraste(k['texto']!, k['fondo']!), greaterThan(7), reason: '$x ${o.nombre}'); expect(contraste(k['primario']!, k['fondo']!), greaterThan(4.4), reason: '$x ${o.nombre}');
      }
      for (final t in plantillas) { final d = l.aplicar(t.crear(tiendaDePrueba())); expect(contraste(colorHex(d.tema.texto), colorHex(d.tema.fondo)), greaterThan(7), reason: t.nombre); }
    }
    expect(ColoresLogo.de(Uint8List(0), 0, 0).propuestas, isEmpty);
  });

  test('enlaces de video de cada red, y los que no sirven', () {
    for (final (u, red, vertical) in [('https://www.youtube.com/watch?v=aqz-KE-bpKQ&t=10s', 'YouTube', false), ('youtu.be/aqz-KE-bpKQ?si=abc', 'YouTube', false), ('https://youtube.com/shorts/aqz-KE-bpKQ', 'YouTube', true), ('https://vimeo.com/76979871', 'Vimeo', false),
      ('https://www.tiktok.com/@tienda/video/7123456789012345678?lang=es', 'TikTok', true), ('https://www.instagram.com/reel/Cabc_123-x/?igsh=1', 'Instagram', true), ('https://www.facebook.com/tienda/videos/1234567890123/', 'Facebook', false)]) {
      final v = videoDe(u); expect((v?.red, v?.vertical, problemaVideo(u)), (red, vertical, null), reason: u); expect(Uri.parse(v!.insertado).scheme, 'https');
    }
    expect(problemaVideo('https://vm.tiktok.com/ZM123/'), contains('corto'));
    for (final u in ['https://youtube.com.malo.pe/watch?v=aqz-KE-bpKQ', 'javascript:alert(1)', 'https://otro.pe/video.mp4', 'https://youtu.be/"><script>']) { expect(videoDe(u), null, reason: u); expect(problemaVideo(u), contains('No reconocemos')); }
    expect(problemaVideo('  '), null);
  });

  test('cuentas bancarias: una por línea, y lo escrito antes a mano', () {
    const l = [(banco: 'BCP', numero: '191-0000000-0-00', cci: '00219100000000000000'), (banco: 'Banco de la Nación', numero: '04-000-000000', cci: ''), (banco: 'Caja Sur', numero: '', cci: '80300000000000000000')];
    expect(escribirCuentas(l), 'BCP: 191-0000000-0-00 | CCI 00219100000000000000\nBanco de la Nación: 04-000-000000\nCaja Sur:  | CCI 80300000000000000000');
    expect(leerCuentas(escribirCuentas(l)), l);
    expect(leerCuentas('BCP soles 191-0000000-0-00, CCI 002-191-000000000000-00'), [(banco: 'BCP', numero: '191-0000000-0-00', cci: '002-191-000000000000-00')]);
    expect(leerCuentas('Interbank 000-0000000000'), [(banco: 'Interbank', numero: '000-0000000000', cci: '')]);
    expect(leerCuentas('Pregunta por WhatsApp antes de depositar'), [(banco: '', numero: 'Pregunta por WhatsApp antes de depositar', cci: '')]);
    expect(leerCuentas(null), isEmpty); expect(escribirCuentas(const [(banco: 'BBVA', numero: ' ', cci: '')]), null);
    expect((cciMal(''), cciMal('002-191-000000000000-00'), cciMal('0021910')), (false, false, true));
  });

  test('seguimiento Shalom sin fechas inventadas ni claves en el ticket', () {
    final s = SeguimientoShalom.pedido({
      'estado': 'entregado', 'pasos': {'enviado': '2026-12-28T15:00:00Z', 'entregado': '2026-12-29T22:30:00Z'},
      'envio': {'clave': '4821', 'estimado': ['2026-12-28', '2026-12-30']},
    });
    expect(s.aviso, isNull);
    expect(s.paraImprimir, 'Envío por Shalom al generar este PDF\nEn camino · 28 dic, 10:00\nEntregado · 29 dic, 17:30');
    expect(SeguimientoShalom({'estado': 'enviado', 'rastreo': 'problema'}).aviso, contains('revisando'));
  });

  test('ticket de pago antes y después de emitir el comprobante', () async {
    ByteData f(String n) => ByteData.sublistView(File('lib/letras/$n').readAsBytesSync());
    final l = LetrasPdf(f('Archivo-Regular.ttf'), f('Archivo-Bold.ttf'));
    final p = <String, dynamic>{'numero': 73, 'pagado': true, 'total': 80, 'pago_at': '2026-12-30T14:00:00Z', 'courier': 'shalom', 'estado': 'enviado',
      'items': [{'cantidad': 2, 'descripcion': 'Polo pima', 'talla': 'M', 'color': 'Azul', 'total': 80}],
      'abonos': [{'medio': 'yape', 'monto': 30}, {'medio': 'plin', 'monto': 50}], 'pasos': {'enviado': '2026-12-30T17:00:00Z'}};
    final b = await ticketPagoPdf(p, 'Retama', letras: l);
    expect(b.length, greaterThan(5000));
    final dir = Platform.environment['GUARDAR_PDF'];
    if (dir != null) File('$dir/ticket-pago.pdf').writeAsBytesSync(b);
    p['comprobante'] = {'tipo': '03', 'serie': 'B001', 'numero': 12};
    expect((await ticketPagoPdf(p, 'Retama', letras: l)).length, greaterThan(5000));
    await expectLater(ticketPagoPdf({...p, 'pagado': false}, 'Retama', letras: l), throwsStateError);
  });

  test('PDF de cada tipo en A4 y ticket', () async {
    ByteData f(String n) => ByteData.sublistView(File('lib/letras/$n').readAsBytesSync());
    final l = LetrasPdf(f('Archivo-Regular.ttf'), f('Archivo-Bold.ttf'));
    for (final (tipo, ruc) in [('01', true), ('03', true), ('07', true), ('NV', true), ('NV', false)]) {
      for (final n in [1, 60]) {
        final d = {
          if (tipo == '03') 'shalom': <String, dynamic>{'estado': 'enviado', 'enviado': '2026-12-30T14:00:00Z', 'llego_at': '2026-12-31T15:00:00Z'},
          'comprobante': {'tipo': tipo, 'serie': 'B001', 'numero': 12, 'entorno': 'beta', 'estado': 'aceptado', 'fecha_emision': '2026-12-28', 'hora_emision': '14:05:00', 'total': 298.3, 'total_igv': 45.43, 'total_gravado': 252.37, 'total_icbper': .5,
            'cliente_tipo_doc': '1', 'cliente_num_doc': '45678912', 'cliente_nombre': 'Rosa Ñahui', 'hash': 'abc=', 'ref_tipo': '03', 'ref_serie': 'B001', 'ref_numero': 3, 'motivo': 'Cambio de talla'},
          'items': [for (var i = 0; i < n; i++) {'cantidad': 2, 'descripcion': 'Jean recto índigo talla 30', 'codigo': 'P1-IND-30', 'precio': 129.9, 'descuento': i.isEven ? 5 : 0, 'total': 259.8, 'icbper': 0}],
          'pagos': [{'medio': 'yape', 'monto': 98.3}, {'medio': 'credito', 'monto': 200}], if (tipo == '01') 'credito': {'monto': 200, 'cuotas': [{'monto': 100, 'vence': '2027-01-28'}, {'monto': 100, 'vence': '2027-02-28'}]}, 'emisor': {'nombre': 'Retama', 'razon_social': 'RETAMA S.A.C.', 'ruc': ruc ? '20000000001' : null, 'direccion': 'Jr. Gamarra 123', 'pie': 'Gracias por tu compra'},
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

  test('los quince diseños de comprobante, en hoja y ticket', () async {
    expect(plantillasCpe.length, 15);
    expect({for (final p in plantillasCpe) p.$1}.length, 15);
    final logo = Platform.environment['LOGO'], img = logo == null ? null : File(logo).readAsBytesSync(), dir = Platform.environment['GUARDAR_PDF'];
    Future<ByteData> leer(String r) async => ByteData.sublistView(File(r.replaceFirst('packages/comun/', 'lib/')).readAsBytesSync());
    // Todo lo que se puede apagar, apagado: lo que pide SUNAT debe seguir saliendo.
    const minimo = {'nombre': false, 'telefono': false, 'correo': false, 'cobro': false, 'codigo': false, 'con_logo': false};
    for (final p in plantillasCpe) {
      for (final (caso, extra) in [('normal', <String, dynamic>{'web': true, 'redes': true, 'condiciones': 'Cambios hasta 7 días con la etiqueta puesta y tu comprobante.'}), ('minimo', {...minimo, 'hoja': 'A5', 'rollo': 58})]) {
        final i = conPlantillaCpe(Impresion(extra), p.$1), l = await LetrasPdf.cargar(i, leer);
        expect(i.m['hoja'], extra['hoja'], reason: 'la plantilla no cambia la hoja de la tienda');
        for (final (tipo, n) in [('01', 3), if (caso == 'normal') ('03', 45)]) {
          final d = {
            'comprobante': {'tipo': tipo, 'serie': tipo == '01' ? 'F001' : 'B001', 'numero': 12, 'entorno': 'produccion', 'estado': 'aceptado', 'fecha_emision': '2026-12-28', 'hora_emision': '14:05:00', 'total': 298.3, 'total_igv': 45.43, 'total_gravado': 252.37, 'total_icbper': .5,
              'cliente_tipo_doc': '6', 'cliente_num_doc': '20600055519', 'cliente_nombre': 'COMERCIAL ANDINA S.A.C.', 'cliente_direccion': 'Av. Arequipa 1234, Lince, Lima', 'hash': 'abcDEF123='},
            'items': [for (var j = 0; j < n; j++) {'cantidad': 2, 'descripcion': 'Jean recto índigo talla ${28 + j}', 'codigo': 'P1-IND-${28 + j}', 'precio': 129.9, 'descuento': j == 0 ? 5 : 0, 'total': 259.8, 'icbper': 0}],
            'pagos': [{'medio': 'yape', 'monto': 98.3}], if (tipo == '01') 'credito': {'monto': 200, 'cuotas': [{'monto': 100, 'vence': '2027-01-28'}, {'monto': 100, 'vence': '2027-02-28'}]},
            'emisor': {'nombre': 'Retama', 'razon_social': 'INVERSIONES TEXTILES RETAMA DEL SUR S.A.C.', 'ruc': '20131312955', 'direccion': 'Jr. Gamarra 740, stand 215', 'distrito': 'La Victoria', 'provincia': 'Lima', 'departamento': 'Lima', 'telefono': '987654321', 'correo': 'hola@retama.test', 'web': 'retama.test', 'instagram': 'retama', 'pie': 'Gracias por tu compra', 'impresion': i.aMapa()},
          };
          for (final tk in [true, false]) {
            final b = await comprobantePdf(d, ticket: tk, letras: l, logo: img);
            expect(b.length, greaterThan(5000), reason: '${p.$1} $caso');
            if (dir != null) File('$dir/${p.$1}-$caso-$tipo-${tk ? 'ticket' : 'hoja'}.pdf').writeAsBytesSync(b);
          }
        }
      }
    }
  });

  test('PDF de una guía de remisión en cada modalidad', () async {
    ByteData f(String n) => ByteData.sublistView(File('lib/letras/$n').readAsBytesSync());
    final l = LetrasPdf(f('Archivo-Regular.ttf'), f('Archivo-Bold.ttf'));
    for (final (modo, n) in [('auto', 1), ('camion', 70), ('empresa', 3)]) {
      final g = {'serie': 'T001', 'numero': 7, 'estado': modo == 'auto' ? 'prueba' : 'aceptado', 'motivo': modo == 'empresa' ? '01' : '04', 'fecha_emision': '2026-12-29', 'hora_emision': '10:20:30', 'fecha_traslado': '2026-12-30', 'peso': 4.5, 'bultos': 2, 'transporte': modo, 'placa': modo == 'camion' ? 'ABC123' : null, 'nota': 'Dejar en portería',
        'conductor': modo == 'camion' ? {'tipo_doc': '1', 'num_doc': '12345678', 'nombres': 'JUAN', 'apellidos': 'PÉREZ', 'licencia': 'Q12345678'} : null, 'transportista': modo == 'empresa' ? {'ruc': '20100070970', 'nombre': 'OLVA', 'mtc': null} : null,
        'destinatario': {'tipo_doc': '6', 'num_doc': '20000000001', 'nombre': 'RETAMA S.A.C.'}, 'partida': {'direccion': 'Jr. Gamarra 740', 'ubigeo': '150115'}, 'llegada': {'direccion': 'Av. Abancay 210', 'ubigeo': '150101'},
        'enlace_sunat': modo == 'auto' ? null : 'https://e-factura.sunat.gob.pe/v1/contribuyente/gre/comprobantes/descargaqr?hashqr=${'a' * 60}', 'items': [for (var i = 0; i < n; i++) {'codigo': 'P$i', 'descripcion': 'Jean recto talla 30 índigo', 'cantidad': 2}]};
      final b = await guiaPdf(g, tienda: {'nombre': 'Retama', 'razon_social': 'RETAMA S.A.C.', 'ruc': '20000000001', 'direccion': 'Jr. Gamarra 740'}, comprobante: modo == 'empresa' ? 'Boleta B001-00000012' : null, distritos: {'150115': 'La Victoria, Lima, Lima'}, letras: l);
      expect(b.length, greaterThan(5000));
      final dir = Platform.environment['GUARDAR_PDF'];
      if (dir != null) File('$dir/guia-$modo.pdf').writeAsBytesSync(b);
    }
  });

  test('último dígito del RUC y dígitos que faltan', () {
    for (final r in ['20131312955', '20100047218', '20100070970', '20000000001']) { expect(rucPorCompletar(r.substring(0, 10)), r); expect(rucValido(r), isTrue); }
    for (final v in ['', '2013131295512', '3013131295', '201313129']) { expect(rucPorCompletar(v), isNull); }
    expect([faltanDigitos('', 8), faltanDigitos('1', 8), faltanDigitos('1234567', 8), faltanDigitos('12345678', 8)], ['', 'Faltan 7 dígitos', 'Falta 1 dígito', '']);
  });

  test('coordenadas de un texto o de un enlace de Google Maps', () {
    String? c(String t) => switch (coordenadas(t)) { final p? => escribirPunto(p), _ => null };
    expect(c('-12.065123, -77.014987'), '-12.065123,-77.014987');
    expect(c(' (-12.0651 -77.0149) '), '-12.065100,-77.014900');
    expect(c('https://www.google.com/maps/place/Galer%C3%ADa/@-12.1,-77.1,17z/data=!3m1!4b1!8m2!3d-12.065123!4d-77.014987'), '-12.065123,-77.014987');
    expect(c('https://www.google.com/maps/@-12.065123,-77.014987,18z'), '-12.065123,-77.014987');
    expect(c('https://www.google.com/maps?q=-12.065123%2C-77.014987'), '-12.065123,-77.014987');
    for (final t in ['', 'Jr. Gamarra 740', '740, 12', 'https://maps.app.goo.gl/abc', '-95.123,-77.123']) { expect(c(t), isNull, reason: t); }
  });
  test('qué busca Google y a dónde lleva «Cómo llegar»', () {
    DatosTienda d(String? mapa, {String? direccion = 'Jr. Gamarra 740', bool permite = true}) => DatosTienda(tienda: {'nombre': 'Retama', 'direccion': direccion, 'distrito': 'LA VICTORIA', 'provincia': 'LIMA'}, web: {'mapa': mapa, 'mostrar_mapa': permite}, categorias: const [], prendas: const []);
    expect(lugarDeTienda(d('-12.065123,-77.014987', permite: false)), 'Jr. Gamarra 740, La Victoria, Lima, Perú');
    expect(enlaceMapa(d('-12.065123,-77.014987', permite: false)), isNot(contains('-12.06')));
    expect(lugarDeTienda(d('-12.065123,-77.014987')), '-12.065123,-77.014987');
    expect(lugarDeTienda(d(null)), 'Jr. Gamarra 740, La Victoria, Lima, Perú');
    expect(lugarDeTienda(d('https://maps.app.goo.gl/abc')), 'Jr. Gamarra 740, La Victoria, Lima, Perú');
    expect(lugarDeTienda(d(null, direccion: null)), '');
    expect(enlaceMapa(d('-12.065123,-77.014987')), 'https://www.google.com/maps/dir/?api=1&destination=-12.065123%2C-77.014987');
    expect(enlaceMapa(d('https://maps.app.goo.gl/abc')), 'https://maps.app.goo.gl/abc');
    expect([calleParaBuscar('Jr. Gamarra 740, interior 12'), calleParaBuscar('AV. AVIACION 350 STAND 15'), calleParaBuscar('Psje. Las Flores 12'), calleParaBuscar('Galería El Rey')], ['Jirón Gamarra 740', 'Avenida Aviacion 350', 'Pasaje Las Flores 12', 'Galería El Rey']);
  });
  testWidgets('el cuadro de ubicación muestra el mapa, los lugares cercanos y se puede apagar', (t) async {
    final base = tiendaDePrueba();
    Future<void> con(Mapa p, {double w = 1240, bool permite = true, bool editando = false}) => montar(t, DatosTienda(tienda: {...base.tienda, 'direccion': 'Jr. Gamarra 740', 'distrito': 'LA VICTORIA'}, web: {...base.web, 'mapa': '-12.065123,-77.014987', 'mostrar_mapa': permite}, categorias: base.categorias, prendas: base.prendas),
      Diseno(paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [Bloque.nuevo('ubicacion', p: {'titulo': 'Visítanos', ...p})])]), w, mapas: true, editando: editando);
    MapaGoogle mapa() => t.widget<MapaGoogle>(find.byType(MapaGoogle));
    await con({'referencia': 'Segundo piso', 'lugares': [{'nombre': 'Estación Gamarra', 'nota': 'A dos cuadras'}, {'nombre': '', 'nota': 'x'}]});
    expect(mapa().lugar, '-12.065123,-77.014987');
    expect(find.text('Segundo piso'), findsOneWidget);
    await t.tap(find.text('Estación Gamarra'));
    await t.pump();
    expect(mapa().lugar, 'Estación Gamarra, La Victoria, Perú');
    await con({'lugares': [{'nombre': 'Estación Gamarra'}]}, permite: false);
    expect(find.byType(MapaGoogle), findsNothing);
    expect(find.text('Estación Gamarra'), findsNothing);
    expect(find.textContaining('permite mostrarlo'), findsNothing);
    await con({}, permite: false, editando: true);
    expect(find.textContaining('permite mostrarlo'), findsOneWidget);
    await con({}, w: 340);
    expect(find.byType(MapaGoogle), findsOneWidget);
  });

  test('las promociones dan lo mismo que el servidor en 300 casos al azar', () {
    final d = jsonDecode(File('test/datos_promos.json').readAsStringSync()) as Map, prendas = {for (final p in listaDe(d['prendas'])) '${p['id']}': Prenda.de({...p, 'nombre': 'x', 'variantes': []})};
    for (final (n, c) in listaDe(d['casos']).indexed) {
      final r = aplicarPromos([for (final k in listaDe(c['promos'])) Promo.de({...k, 'id': k['nombre']})], [for (final x in c['items'] as List) (prendas['${(x as List)[0]}']!, entero(x[1]), prendas['${x[0]}']!.precioFinal)]);
      expect([for (final x in r) [x.$1, x.$2]], [for (final x in c['espera'] as List) [decimal((x as List)[0]), x[1]]], reason: 'caso $n');
    }
  });
  test('un 2x1 cobra la más cara y ninguna prenda queda en cero', () {
    Prenda p(String id, double precio) => Prenda.de({'id': id, 'nombre': id, 'precio': precio, 'variantes': []});
    const k = Promo(id: 'k', nombre: '2x1', tipo: 'nxm', lleva: 2, paga: 1);
    final r = aplicarPromos(const [k], [(p('a', 100), 1, 100), (p('b', 60), 1, 60), (p('c', 40), 1, 40)]);
    expect([for (final x in r) x.$1], [37.5, 22.5, 0]);          // paga 100 por las dos más caras; la tercera va sola
    expect([k.corta, k.larga], ['2x1', 'Lleva 2 y paga 1']);
  });
}
