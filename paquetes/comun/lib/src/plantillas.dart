/// Plantillas listas. Cada una arma una web completa con las prendas y categorías de la tienda; después todo se puede cambiar.
library;

import 'diseno.dart';
import 'formato.dart';
import 'modelos.dart';

part 'plantillas_mas.dart';

/// Para filtrar las plantillas por lo que se vende.
const gruposPlantilla = {'ropa': 'Ropa', 'calzado': 'Calzado y carteras', 'accesorios': 'Joyas y accesorios', 'deporte': 'Deporte y playa', 'familia': 'Bebés y niños', 'ocasion': 'Novias y ocasiones', 'negocio': 'Por mayor y uniformes'};

class Plantilla {
  const Plantilla(this.clave, this.nombre, this.para, this.crear, {this.grupos = const ['ropa']});
  final String clave, nombre, para;

  /// Claves de [gruposPlantilla] en las que aparece.
  final List<String> grupos;
  final Diseno Function(DatosTienda d) crear;
}

Bloque _b(String tipo, Mapa p, [int ancho = 12]) => Bloque.nuevo(tipo, ancho: ancho, p: p);

/// Categoría que mejor calza con alguna de las siluetas pedidas (o la primera).
Categoria? _cat(DatosTienda d, List<String> siluetas) =>
    d.categorias.where((c) => siluetas.contains(c.silueta) && d.prendas.any((p) => p.categoriaId == c.id)).firstOrNull ??
    d.categorias.where((c) => d.prendas.any((p) => p.categoriaId == c.id)).firstOrNull ?? d.categorias.firstOrNull;
String _ir(Categoria? c) => c == null ? 'catalogo' : 'categoria:${c.id}';
Prenda? _pr(DatosTienda d, int i) => d.prendas.isEmpty ? null : d.prendas[i % d.prendas.length];
Bloque _venta(DatosTienda d, int i, int ancho, [Mapa p = const {}]) => _b('prenda', {'prenda_id': _pr(d, i)?.id ?? '', 'boton': 'Comprar', 'alto': 'M', 'fondo': 'suave', ...p}, ancho);

List<Mapa> _ventajas(DatosTienda d) {
  final gratis = d.web['envio_gratis_desde'];
  return [
    if (d.zonas.isNotEmpty || d.prendas.isEmpty) {'icono': 'envio', 'titulo': gratis == null ? 'Envíos a domicilio' : 'Envío gratis desde ${soles(decimal(gratis))}', 'texto': 'Elige tu zona al comprar.'},
    if (d.shalom != null) {'icono': 'envio', 'titulo': 'A todo el Perú por Shalom', 'texto': 'Recoges en la agencia que elijas.'},
    if (d.web['recojo'] != false) {'icono': 'tienda', 'titulo': 'Recoge en tienda', 'texto': d.direccionCompleta.isEmpty ? 'Te avisamos cuando esté listo.' : d.direccionCompleta},
    {'icono': 'cambio', 'titulo': 'Cambios de talla', 'texto': 'Con tu comprobante y la etiqueta puesta.'},
    {'icono': 'whatsapp', 'titulo': 'Te ayudamos a elegir', 'texto': 'Escríbenos con tus medidas.'},
  ];
}

Pagina _nosotros(DatosTienda d) => Pagina(id: 'nosotros', titulo: 'Nosotros', bloques: [
  _b('titulo', {'texto': d.nombre, 'talla': 'L', 'bajada': 'Escribe aquí tu historia: quién empezó la tienda, dónde hacen la ropa y qué cuidan en cada prenda.'}),
  _b('imagen', {'alto': 'L'}, 6),
  _b('texto', {'texto': 'Cuéntales a tus clientes por qué comprarte a ti. Una foto del taller o de la tienda ayuda más que diez adjetivos.'}, 6),
  _b('ubicacion', {'titulo': 'Visítanos', 'fondo': 'suave'}),
]);

final plantillas = <Plantilla>[..._primeras, ..._mas];

final _primeras = <Plantilla>[
  Plantilla('colgador', 'Colgador', 'Boutique o tienda de todo un poco', (d) => Diseno(
    plantilla: 'colgador', tema: const Tema(fondo: '#FFFFFF', suave: '#F1EEF2', texto: '#231722', primario: '#A3154C', acento: '#F2B632', esquinas: 4),
    paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
      _b('portada', {'titulo': 'Lo nuevo ya está colgado', 'bajada': 'Mira cada prenda en su color y pide tu talla hoy.', 'boton': 'Ver catálogo', 'accion': 'catalogo', 'talla': 'XL', 'alto': 'L', 'fondo': 'suave', 'colgador': true, 'completo': true}),
      _b('categorias', {'titulo': 'Busca por prenda', 'estilo': 'cuadros'}),
      _b('prendas', {'titulo': 'Lo más nuevo', 'seleccion': 'nuevas', 'cantidad': 8, 'columnas': 4, 'boton': 'Ver todo', 'accion': 'catalogo'}),
      _b('banner', {'titulo': 'Todo lo que está en oferta', 'bajada': 'Hasta agotar tallas.', 'boton': 'Ver ofertas', 'accion': 'ofertas', 'fondo': 'primario', 'alto': 'M', 'talla': 'L'}, 7),
      _b('whatsapp', {'titulo': '¿Dudas con la talla?', 'texto': 'Mándanos tus medidas y te decimos cuál te queda.', 'boton': 'Escríbenos', 'fondo': 'acento', 'relleno': 'M'}, 5),
      _b('ventajas', {'items': _ventajas(d), 'relleno': 'S'}),
      _b('ubicacion', {'titulo': 'Visítanos'}),
    ]), _nosotros(d)])),
  Plantilla('denim', 'Taller denim', 'Jeans, casacas y ropa urbana', (d) {
    final j = _cat(d, ['jean', 'pantalon']), c = _cat(d, ['casaca', 'polera']);
    return Diseno(plantilla: 'denim', tema: const Tema(fondo: '#F7F9FC', suave: '#DFE7F1', texto: '#101C33', primario: '#23407E', acento: '#E8A33D', letraTitulos: 'BarlowCondensed', esquinas: 0, tarjeta: 'etiqueta'),
      paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
        _b('banner', {'titulo': 'Denim para usarlo todos los días', 'bajada': 'Encuentra tu tiro, tu largo y tu talla.', 'boton': 'Ver ${j?.nombre.toLowerCase() ?? 'jeans'}', 'accion': _ir(j), 'fondo': 'primario', 'alto': 'XL', 'talla': 'XL'}, 8),
        _venta(d, 0, 4, {'alto': 'L', 'fondo': 'suave'}),
        _venta(d, 1, 4), _venta(d, 2, 4), _venta(d, 3, 4),
        _b('banner', {'titulo': c?.nombre ?? 'Casacas', 'bajada': 'Para salir cuando refresca.', 'boton': 'Ver más', 'accion': _ir(c), 'fondo': 'acento', 'alto': 'M', 'talla': 'L'}, 6),
        _b('banner', {'titulo': 'Ofertas de la semana', 'bajada': 'Últimas tallas.', 'boton': 'Ver ofertas', 'accion': 'ofertas', 'fondo': 'texto', 'alto': 'M', 'talla': 'L'}, 6),
        _b('prendas', {'titulo': 'Recién salido del taller', 'seleccion': 'nuevas', 'cantidad': 8, 'columnas': 4}),
        _b('ventajas', {'items': _ventajas(d), 'fondo': 'suave', 'relleno': 'M'}),
        _b('ubicacion', {'titulo': 'Dónde estamos'}),
      ]), _nosotros(d)]);
  }),
  Plantilla('feria', 'Feria', 'Ofertas, volumen y venta rápida', (d) => Diseno(
    plantilla: 'feria', anuncio: 'Pregunta por el precio por docena', tema: const Tema(fondo: '#FFFFFF', suave: '#FFF3CC', texto: '#201B0E', primario: '#C22A3A', acento: '#F0B21B', esquinas: 8, tarjeta: 'marco'),
    paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
      _b('banner', {'titulo': 'Precios que se agotan', 'bajada': 'Mira las ofertas de hoy antes de que se acabe tu talla.', 'boton': 'Ver ofertas', 'accion': 'ofertas', 'fondo': 'acento', 'alto': 'M', 'talla': 'XL', 'completo': true}),
      _b('categorias', {'estilo': 'botones', 'alineacion': 'centro'}),
      _b('prendas', {'titulo': 'En oferta', 'seleccion': 'ofertas', 'cantidad': 10, 'columnas': 5}),
      _venta(d, 4, 6, {'forma': 'lado', 'talla': 'M'}), _venta(d, 5, 6, {'forma': 'lado', 'talla': 'M'}),
      _b('prendas', {'titulo': 'Todo el catálogo', 'seleccion': 'nuevas', 'cantidad': 15, 'columnas': 5, 'boton': 'Ver más prendas', 'accion': 'catalogo', 'alineacion': 'izquierda'}),
      _b('whatsapp', {'titulo': 'Compra por docena', 'texto': 'Dinos qué prenda y qué tallas necesitas.', 'boton': 'Pedir precio por mayor', 'mensaje': 'Hola, ${d.nombre}. Quisiera el precio por docena de: ', 'fondo': 'primario'}),
      _b('ubicacion', {'titulo': 'Encuéntranos'}),
    ])]), grupos: const ['ropa', 'negocio']),
  Plantilla('basicos', 'Básicos', 'Pocas prendas, muy bien mostradas', (d) => Diseno(
    plantilla: 'basicos', encabezado: 'centrado', tema: const Tema(fondo: '#FBFCFA', suave: '#E6EDE4', texto: '#15251F', primario: '#1E5A47', acento: '#E8C547', letraTitulos: 'JosefinSans', esquinas: 0, ancho: 1120),
    paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
      _b('titulo', {'texto': 'Ropa simple, bien hecha', 'talla': 'L', 'alineacion': 'centro', 'bajada': 'Pocas prendas que combinan entre sí.', 'relleno': 'M'}),
      _venta(d, 0, 6, {'alto': 'L', 'boton': 'Ver prenda'}), _venta(d, 1, 6, {'alto': 'L', 'boton': 'Ver prenda'}),
      _b('texto', {'texto': 'Cuenta aquí de qué está hecha tu ropa y cómo cuidarla para que dure.', 'alineacion': 'centro', 'tamano': 20, 'relleno': 'M'}),
      _b('prendas', {'seleccion': 'destacadas', 'cantidad': 6, 'columnas': 3}),
      _b('ventajas', {'items': _ventajas(d), 'relleno': 'M'}),
      _b('preguntas', tipoPreguntas),
    ]), _nosotros(d)])),
  Plantilla('pequenos', 'Pequeños', 'Ropa de bebés y niños', (d) => Diseno(
    plantilla: 'pequenos', tema: const Tema(fondo: '#FFFFFF', suave: '#E3F1F6', texto: '#1C2B45', primario: '#D9483B', acento: '#FFD35C', letraTitulos: 'Baloo2', letraTexto: 'Nunito', esquinas: 26),
    paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
      _b('portada', {'titulo': 'Para trepar, saltar y ensuciarse', 'bajada': 'Ropa cómoda que aguanta la lavadora y el recreo.', 'boton': 'Ver ropa de niños', 'accion': 'publico:ninos', 'talla': 'XL', 'alto': 'L', 'fondo': 'suave', 'colgador': true, 'completo': true}),
      _b('banner', {'titulo': 'Bebés', 'boton': 'Ver', 'accion': 'publico:bebe', 'fondo': 'acento', 'alto': 'S', 'talla': 'L'}, 4),
      _b('banner', {'titulo': 'Niños', 'boton': 'Ver', 'accion': 'publico:ninos', 'fondo': 'primario', 'alto': 'S', 'talla': 'L'}, 4),
      _b('banner', {'titulo': 'Ofertas', 'boton': 'Ver', 'accion': 'ofertas', 'fondo': 'texto', 'alto': 'S', 'talla': 'L'}, 4),
      _b('prendas', {'titulo': 'Recién llegado', 'seleccion': 'nuevas', 'cantidad': 8, 'columnas': 4, 'alineacion': 'centro'}),
      _b('ventajas', {'items': _ventajas(d), 'fondo': 'suave'}),
      _b('whatsapp', {'titulo': '¿Qué talla usa?', 'texto': 'Dinos su edad y su estatura, y te ayudamos.', 'boton': 'Preguntar', 'mensaje': 'Hola, ${d.nombre}. Mi hijo tiene __ años y mide __ cm. ¿Qué talla le queda?', 'fondo': 'acento'}),
    ]), _nosotros(d)]), grupos: const ['familia']),
  Plantilla('gala', 'Gala', 'Vestidos, noche y ocasiones', (d) {
    final v = _cat(d, ['vestido', 'falda']);
    return Diseno(plantilla: 'gala', encabezado: 'centrado', tema: const Tema(fondo: '#1B1622', suave: '#2A2333', texto: '#F3EEF5', primario: '#D7A6C8', acento: '#C9B27C', letraTitulos: 'BodoniModa', esquinas: 2),
      paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
        _b('portada', {'titulo': 'Para la noche que ya tiene fecha', 'bajada': 'Pruébatelo en tienda o pídelo a tu medida.', 'boton': 'Ver ${v?.nombre.toLowerCase() ?? 'vestidos'}', 'accion': _ir(v), 'talla': 'XL', 'alto': 'XL', 'fondo': 'suave', 'colgador': true, 'seleccion': v == null ? 'nuevas' : 'categoria:${v.id}', 'completo': true}),
        _venta(d, 2, 5, {'alto': 'L', 'talla': 'M', 'boton': 'Ver detalle'}),
        _b('prendas', {'seleccion': 'destacadas', 'cantidad': 4, 'columnas': 2}, 7),
        _b('titulo', {'texto': 'Reserva tu prueba', 'talla': 'L', 'alineacion': 'centro', 'bajada': 'Te esperamos con las prendas que elijas.', 'relleno': 'M'}),
        _b('whatsapp', {'titulo': '', 'texto': '', 'boton': 'Reservar por WhatsApp', 'mensaje': 'Hola, ${d.nombre}. Quisiera reservar una prueba en tienda para el día: ', 'alineacion': 'centro'}),
        _b('ubicacion', {'titulo': 'La tienda', 'fondo': 'suave'}),
      ]), _nosotros(d)]);
  }, grupos: const ['ocasion']),
];

const tipoPreguntas = <String, dynamic>{'titulo': 'Antes de comprar', 'items': [
  {'pregunta': '¿Cómo sé mi talla?', 'respuesta': 'En cada prenda verás las tallas disponibles. Si dudas entre dos, escríbenos por WhatsApp con tus medidas.'},
  {'pregunta': '¿Puedo cambiar la prenda?', 'respuesta': 'Sí, con tu comprobante y la etiqueta puesta.'},
  {'pregunta': '¿Cómo pago?', 'respuesta': 'Al terminar tu pedido verás los datos para pagar.'},
]};
