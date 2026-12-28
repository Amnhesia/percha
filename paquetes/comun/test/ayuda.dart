import 'package:comun/comun.dart';

DatosTienda tiendaDePrueba({int prendas = 9}) => DatosTienda(
  tienda: {'nombre': 'Retama', 'slug': 'retama', 'direccion': 'Jr. Gamarra 123', 'distrito': 'LA VICTORIA', 'provincia': 'LIMA', 'telefono': '987654321', 'ruc': '20000000001', 'correo': 'hola@retama.test'},
  web: {'whatsapp': '987654321', 'mostrar_precios': true, 'recojo': true, 'horario': 'Lunes a sábado de 10 a 20 h', 'instagram': 'retama', 'zonas_envio': [{'nombre': 'Lima', 'costo': 10, 'plazo': '48 horas'}]},
  categorias: [for (final (i, s) in siluetas.keys.indexed) Categoria('c$i', siluetas[s]!, s)],
  prendas: [for (var i = 0; i < prendas; i++) Prenda.de({
    'id': 'p$i', 'nombre': i == 3 ? 'Vestido camisero de lino lavado con bolsillos laterales' : 'Prenda $i', 'silueta': siluetas.keys.elementAt(i % siluetas.length), 'categoria_id': 'c${i % siluetas.length}',
    'precio': 99.9 + i, 'precio_oferta': i.isEven ? 79.9 : null, 'destacada': i < 4,
    'variantes': [for (final (n, c) in const [('Negro', '#23262B'), ('Arena', '#D8C9AE')].indexed) for (final (o, t) in const ['S', 'M', 'L'].indexed) {'id': '$i-$n-$t', 'talla': t, 'talla_orden': o, 'color': c.$1, 'color_hex': c.$2, 'stock': i == 5 ? 0 : 3}],
  })],
);
