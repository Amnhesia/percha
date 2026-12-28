import 'dart:convert';
import 'dart:typed_data';

import 'package:comun/comun.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion/areas/prendas.dart';
import 'package:gestion/obra.dart';
import 'package:gestion/piezas/hoja_calculo.dart';
import 'package:gestion/piezas/imagenes.dart';
import 'package:gestion/servidor.dart';
import 'package:gestion/venta.dart';
import 'package:image/image.dart' as img;

Diseno _con(int n) => Diseno(paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [for (var i = 0; i < n; i++) Bloque(id: 'b$i', tipo: 'texto', p: {'texto': '$i'})])]);
List<String> _ids(Obra o) => [for (final b in o.bloques) b.id];

void main() {
  group('constructor', () {
    test('mueve cuadros antes y después de otro, y al final', () {
      final o = Obra(_con(4), guardar: (_) async {});
      o.mover('b3', 'b0', despues: false);
      expect(_ids(o), ['b3', 'b0', 'b1', 'b2']);
      o.mover('b3', 'b1', despues: true);
      expect(_ids(o), ['b0', 'b1', 'b3', 'b2']);
      o.alFinal('b0');
      expect(_ids(o), ['b1', 'b3', 'b2', 'b0']);
      o.correr('b0', -1);
      expect(_ids(o), ['b1', 'b3', 'b0', 'b2']);
      o.correr('b1', -1);
      expect(_ids(o), ['b1', 'b3', 'b0', 'b2'], reason: 'el primero no puede subir más');
      o.dispose();
    });

    test('deshacer y rehacer; escribir seguido cuenta como un solo paso', () {
      final o = Obra(_con(2), guardar: (_) async {});
      o.opcion('b0', 'texto', 'H');
      o.opcion('b0', 'texto', 'Ho');
      o.opcion('b0', 'texto', 'Hola');
      o.quitar('b1');
      expect(_ids(o), ['b0']);
      o.deshacer();
      expect(_ids(o), ['b0', 'b1']);
      expect(o.bloques.first.t('texto'), 'Hola');
      o.deshacer();
      expect(o.bloques.first.t('texto'), '0');
      expect(o.puedeDeshacer, isFalse);
      o.rehacer();
      o.rehacer();
      expect(_ids(o), ['b0']);
      o.dispose();
    });

    test('agrega junto al elegido, duplica con otro id y cambia el ancho', () {
      final o = Obra(_con(2), guardar: (_) async {});
      o.elegir('b0');
      o.agregar('prenda');
      expect(o.bloques[1].tipo, 'prenda');
      expect(o.elegido?.id, o.bloques[1].id);
      o.duplicar('b0');
      expect(_ids(o).toSet().length, 4);
      o.ancho('b0', 40);
      expect(o.bloques.first.ancho, 12);
      o.dispose();
    });

    test('la página de inicio no se borra; al borrar otra vuelve al inicio', () {
      final o = Obra(_con(1), guardar: (_) async {});
      o.agregarPagina('Guía de tallas');
      final id = o.pagina.id;
      expect(id, isNot('inicio'));
      o.quitarPagina('inicio');
      expect(o.diseno.paginas.length, 2);
      o.quitarPagina(id);
      expect(o.pagina.id, 'inicio');
      o.dispose();
    });

    test('guarda solo el borrador y, si falla, avisa y no pierde el cambio', () async {
      final guardados = <Mapa>[];
      var falla = true;
      final o = Obra(_con(1), espera: const Duration(hours: 1), guardar: (b) async {
        if (falla) throw ErrorServidor('Sin conexión');
        guardados.add(b);
      });
      expect(await o.guardarYa(), isTrue);
      expect(guardados, isEmpty, reason: 'sin cambios no llama al servidor');
      o.opcion('b0', 'texto', 'Nuevo');
      expect(await o.guardarYa(), isFalse);
      expect(o.error, 'Sin conexión');
      expect(o.sinGuardar, isTrue);
      falla = false;
      expect(await o.guardarYa(), isTrue);
      expect(Diseno.de(guardados.single).inicio.bloques.single.t('texto'), 'Nuevo');
      expect(o.sinGuardar, isFalse);
      o.dispose();
    });

    test('cambiar de plantilla puede conservar los cuadros', () {
      final o = Obra(_con(3), guardar: (_) async {});
      final otra = Diseno(plantilla: 'gala', tema: const Tema(fondo: '#1B1622'), paginas: _con(1).paginas);
      o.plantilla(otra, conservar: true);
      expect(o.bloques.length, 3);
      expect(o.diseno.tema.fondo, '#1B1622');
      o.plantilla(otra);
      expect(o.bloques.length, 1);
      o.dispose();
    });
  });

  group('venta', () {
    Prenda p(double precio) => Prenda(id: 'a', nombre: 'Polo', silueta: 'polo', precio: precio, variantes: [Variante(id: 'v', talla: 'M', color: 'Negro', hex: '#000000', stock: 9)]);
    test('suma líneas, bolsas y descuentos', () {
      final v = Venta(), x = p(49.9);
      v.agregar(x, x.variantes.first);
      v.agregar(x, x.variantes.first);
      expect(v.lineas.length, 1);
      expect(v.unidades, 2);
      v.bolsas = 1;
      expect(v.total(.1), 100.4);
      v.descontar(10);
      expect(v.lineas.first.descuento, 9.98);
      expect(v.total(.1), 90.42);
      expect(v.items.first, {'variante_id': 'v', 'cantidad': 2, 'descuento': 9.98});
      expect(v.items.last, {'bolsas': 1});
    });
    test('una prenda con precio cambiado no se mezcla con las demás', () {
      final v = Venta(), x = p(50);
      v.agregar(x, x.variantes.first);
      v.lineas.first.precio = 40;
      v.agregar(x, x.variantes.first);
      expect(v.lineas.length, 2);
      expect(v.llevadas('v'), 2);
      v.quitarUna('v');
      expect(v.lineas.single.precio, 40);
    });
    test('la clave tiene forma de uuid', () => expect(nuevaClave(), matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-a[0-9a-f]{3}-[0-9a-f]{12}$'))));
  });

  group('importar', () {
    const cats = [Categoria('c1', 'Pantalones', 'pantalon')];
    test('junta tallas y colores en una prenda y dice qué filas no sirven', () {
      final (l, malas) = prendasDeFilas([
        {'nombre': 'Jean', 'categoria': 'PANTALONES', 'publico': 'Niños', 'color': 'Índigo', 'talla': '30', 'stock': '4', 'precio': 'S/ 129,90'},
        {'nombre': 'Jean', 'color': 'Índigo', 'talla': '28', 'stock': '2'},
        {'nombre': 'Jean', 'color': 'Índigo', 'talla': '28', 'stock': '9'},
        {'nombre': 'Sin precio', 'talla': 'M'},
        {'nombre': 'Polo', 'precio': '50', 'oferta': '60'},
        {'nombre': 'Polo', 'precio': '50', 'stock': 'muchos'},
        {'nombre': 'Gorro', 'precio': '20'},
      ], cats);
      expect(l.map((p) => p['nombre']), ['Jean', 'Gorro']);
      expect(l.first['categoria_id'], 'c1');
      expect(l.first['publico'], 'ninos');
      expect(l.first['precio'], 129.9);
      expect((l.first['variantes'] as List).length, 2);
      expect((l.first['variantes'] as List).first['color_hex'], '#2F4A73');
      expect((l.last['variantes'] as List).single['talla'], 'Única');
      expect(malas, ['Fila 4: se repite talla 28 Índigo', 'Fila 5: falta el precio de Sin precio', 'Fila 6: la oferta debe ser menor que el precio', 'Fila 7: el stock no es un número']);
    });
    test('ordena las tallas como en la tienda', () {
      expect(['XL', 'S', '2XL', 'M', 'XS', 'L']..sort((a, b) => ordenTalla(a).compareTo(ordenTalla(b))), ['XS', 'S', 'M', 'L', 'XL', '2XL']);
      expect(['34', '26', '30']..sort((a, b) => ordenTalla(a).compareTo(ordenTalla(b))), ['26', '30', '34']);
    });
    test('el Excel que se descarga se puede volver a leer', () {
      final b = crearLibroXlsx([const HojaXlsx('Prendas', ['Código', 'Nombre', 'Código de barras', 'Precio'], [['P1', 'Jean "ñandú" & más', '7750000000011', 129.9], ['', 'Polo', null, 40]])]);
      final f = filasComoMapas(leerHoja(b, 'x.xlsx'), {'codigo': 'codigo', 'nombre': 'nombre', 'codigo_barras': 'barras', 'precio': 'precio'});
      expect(f, [{'codigo': 'P1', 'nombre': 'Jean "ñandú" & más', 'barras': '7750000000011', 'precio': '129.9'}, {'nombre': 'Polo', 'precio': '40'}]);
    });
    test('lee CSV con punto y coma', () => expect(leerHoja(Uint8List.fromList(utf8.encode('Nombre;Precio\n"Polo; pima";49,90\n')), 'a.csv'), [['Nombre', 'Precio'], ['Polo; pima', '49,90']]));
  });

  group('imágenes', () {
    test('achica una foto grande y la pasa a JPEG', () {
      final r = achicar((img.encodePng(img.Image(width: 2400, height: 1200)..clear(img.ColorRgb8(200, 30, 60))), 1400, false));
      final i = img.decodeImage(r.bytes)!;
      expect((r.tipo, i.width, i.height), ('image/jpeg', 1400, 700));
    });
    test('un logo transparente sigue siendo transparente', () {
      final r = achicar((img.encodePng(img.Image(width: 2400, height: 800, numChannels: 4)), 1000, true));
      expect(r.tipo, 'image/png');
      expect(img.decodePng(r.bytes)!.getPixel(5, 5).a, 0);
    });
    test('rechaza lo que no es imagen', () => expect(() => achicar((Uint8List.fromList(utf8.encode('hola')), 100, false)), throwsFormatException));
  });
}
