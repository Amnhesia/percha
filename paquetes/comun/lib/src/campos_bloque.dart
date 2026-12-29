/// Qué cuadros existen y qué se puede cambiar en cada uno. El editor arma sus controles a partir de aquí.
library;

import 'package:material_ui/material_ui.dart';

import 'diseno.dart';
import 'modelos.dart';

enum TipoCampo { texto, parrafo, talla, alineacion, fondo, imagen, imagenes, accion, seleccion, prenda, prendas, numero, opcion, interruptor, lista, icono, mapa }

class Campo {
  const Campo(this.clave, this.nombre, this.tipo, {this.opciones = const {}, this.min = 1, this.max = 12, this.def, this.sub = const [], this.ayuda, this.si});
  final String clave, nombre;
  final TipoCampo tipo;
  final Map<String, String> opciones;
  final int min, max;
  final Object? def;
  final List<Campo> sub;
  final String? ayuda;

  /// Solo se muestra cuando otra opción tiene ese valor: 'clave=valor' o 'clave!=valor'.
  final String? si;
  bool visible(Bloque b) {
    if (si == null) return true;
    final no = si!.contains('!=');
    final x = si!.split(no ? '!=' : '=');
    return (('${b.p[x[0]] ?? ''}') == x[1]) != no;
  }
}

class TipoBloque {
  const TipoBloque(this.clave, this.nombre, this.icono, this.descripcion, this.campos, {this.inicial = const {}, this.ancho = 12});
  final String clave, nombre, descripcion;
  final IconData icono;
  final List<Campo> campos;
  final Mapa inicial;
  final int ancho;
  Bloque crear() => Bloque.nuevo(clave, ancho: ancho, p: Map<String, dynamic>.from(inicial));
}

const altos = {'S': 'Bajo', 'M': 'Medio', 'L': 'Alto', 'XL': 'Muy alto'};
const _titulo = Campo('titulo', 'Título', TipoCampo.texto);
const _talla = Campo('talla', 'Talla del título', TipoCampo.talla, def: 'M');
const _alin = Campo('alineacion', 'Alineación', TipoCampo.alineacion, def: 'izquierda');
const _boton = Campo('boton', 'Texto del botón', TipoCampo.texto, ayuda: 'Vacío = sin botón');
const _accion = Campo('accion', 'Al tocar, abre', TipoCampo.accion);
const _alto = Campo('alto', 'Alto', TipoCampo.opcion, opciones: altos, def: 'M');
const _selec = Campo('seleccion', 'Qué prendas muestra', TipoCampo.seleccion, def: 'nuevas');
const _escog = Campo('ids', 'Prendas escogidas', TipoCampo.prendas, si: 'seleccion=escogidas');

/// Opciones que tienen todos los cuadros.
const camposComunes = [
  Campo('fondo', 'Color de fondo', TipoCampo.fondo, def: ''),
  Campo('relleno', 'Espacio interior', TipoCampo.opcion, opciones: {'0': 'Nada', 'S': 'Poco', 'M': 'Medio', 'L': 'Mucho'}),
  Campo('completo', 'De borde a borde de la pantalla', TipoCampo.interruptor),
  Campo('movil', 'En el celular', TipoCampo.opcion, opciones: {'': 'Automático', 'completo': 'A lo ancho', 'medio': 'Media pantalla', 'oculto': 'No mostrar'}, def: ''),
];

const tiposBloque = <TipoBloque>[
  TipoBloque('portada', 'Portada', Icons.panorama_outlined, 'Lo primero que se ve: título grande con imagen o con tus prendas colgadas', [
    _titulo, Campo('talla', 'Talla del título', TipoCampo.talla, def: 'XL'), Campo('bajada', 'Texto', TipoCampo.parrafo), _boton, _accion, Campo('boton2', 'Segundo botón', TipoCampo.texto), Campo('accion2', 'El segundo abre', TipoCampo.accion),
    Campo('imagen', 'Imagen de fondo', TipoCampo.imagen), Campo('oscurecer', 'Oscurecer la imagen (%)', TipoCampo.numero, min: 0, max: 80, def: 30),
    Campo('colgador', 'Colgar prendas en la portada', TipoCampo.interruptor), Campo('seleccion', 'Prendas colgadas', TipoCampo.seleccion, def: 'nuevas', si: 'colgador=true'), _escog,
    Campo('alto', 'Alto', TipoCampo.opcion, opciones: altos, def: 'L'), _alin,
  ], inicial: {'titulo': 'Lo nuevo ya está colgado', 'bajada': 'Prendas elegidas talla por talla. Míralas aquí y pídelas hoy.', 'boton': 'Ver catálogo', 'accion': 'catalogo', 'talla': 'XL', 'alto': 'L', 'fondo': 'suave', 'colgador': true, 'completo': true}),
  TipoBloque('colgador', 'Colgador', Icons.dry_cleaning_outlined, 'Prendas colgadas en una barra que se arrastra', [
    _titulo, _talla, _selec, _escog, Campo('cantidad', 'Cuántas', TipoCampo.numero, min: 3, max: 20, def: 10), _alin,
  ], inicial: {'titulo': 'Recién colgado', 'seleccion': 'nuevas', 'completo': true}),
  TipoBloque('prenda', 'Cuadro de venta', Icons.sell_outlined, 'Una sola prenda con precio y botón, por ejemplo un jean', [
    Campo('prenda_id', 'Prenda', TipoCampo.prenda), Campo('titulo', 'Título', TipoCampo.texto, ayuda: 'Vacío = nombre de la prenda'), _talla, Campo('texto', 'Texto', TipoCampo.parrafo),
    Campo('boton', 'Texto del botón', TipoCampo.texto, def: 'Comprar'), Campo('imagen', 'Otra imagen', TipoCampo.imagen, ayuda: 'Reemplaza la foto de la prenda'),
    Campo('forma', 'Forma', TipoCampo.opcion, opciones: {'arriba': 'Imagen arriba', 'lado': 'Imagen al lado'}, def: 'arriba'), _alto,
  ], inicial: {'boton': 'Comprar', 'alto': 'M', 'fondo': 'suave'}, ancho: 4),
  TipoBloque('prendas', 'Grupo de prendas', Icons.grid_view_outlined, 'Varias prendas en cuadrícula: nuevas, ofertas, por categoría o las que escojas', [
    _titulo, _talla, _selec, _escog, Campo('cantidad', 'Cuántas', TipoCampo.numero, min: 1, max: 40, def: 8), Campo('columnas', 'Por fila', TipoCampo.numero, min: 1, max: 6, def: 4),
    Campo('boton', 'Botón al final', TipoCampo.texto), _accion, _alin,
  ], inicial: {'titulo': 'Lo más nuevo', 'seleccion': 'nuevas', 'cantidad': 8, 'columnas': 4}),
  TipoBloque('banner', 'Anuncio', Icons.campaign_outlined, 'Imagen o color con título y botón', [
    Campo('imagen', 'Imagen', TipoCampo.imagen), Campo('oscurecer', 'Oscurecer la imagen (%)', TipoCampo.numero, min: 0, max: 80, def: 30), _titulo, _talla, Campo('bajada', 'Texto', TipoCampo.parrafo), _boton, _accion, _alto, _alin,
    Campo('vertical', 'Posición del texto', TipoCampo.opcion, opciones: {'arriba': 'Arriba', 'centro': 'Al centro', 'abajo': 'Abajo'}, def: 'abajo'),
  ], inicial: {'titulo': 'Jeans que sí te quedan', 'bajada': 'Tallas de la 26 a la 36.', 'boton': 'Ver jeans', 'accion': 'catalogo', 'fondo': 'primario', 'alto': 'M'}, ancho: 6),
  TipoBloque('categorias', 'Categorías', Icons.category_outlined, 'Accesos a cada tipo de prenda', [
    _titulo, _talla, Campo('estilo', 'Estilo', TipoCampo.opcion, opciones: {'cuadros': 'Cuadros con dibujo', 'botones': 'Botones'}, def: 'cuadros'), _alin,
  ], inicial: {'titulo': 'Busca por prenda'}),
  TipoBloque('titulo', 'Título', Icons.title, 'Un título suelto para acomodar donde quieras', [Campo('texto', 'Título', TipoCampo.texto), _talla, Campo('bajada', 'Texto debajo', TipoCampo.parrafo), _alin],
      inicial: {'texto': 'Escribe tu título', 'talla': 'L'}),
  TipoBloque('texto', 'Texto', Icons.notes, 'Un párrafo libre', [Campo('texto', 'Texto', TipoCampo.parrafo), Campo('tamano', 'Tamaño', TipoCampo.numero, min: 13, max: 28, def: 17), _alin],
      inicial: {'texto': 'Cuenta aquí quiénes son, cómo hacen su ropa o cualquier detalle que ayude a comprar.'}, ancho: 6),
  TipoBloque('imagen', 'Imagen', Icons.image_outlined, 'Una foto tuya', [
    Campo('imagen', 'Imagen', TipoCampo.imagen), _alto, Campo('ajuste', 'Ajuste', TipoCampo.opcion, opciones: {'cubrir': 'Llenar el cuadro', 'contener': 'Mostrar completa'}, def: 'cubrir'), Campo('pie', 'Texto debajo', TipoCampo.texto), _accion,
  ], inicial: {'alto': 'M'}, ancho: 6),
  TipoBloque('galeria', 'Galería', Icons.photo_library_outlined, 'Varias fotos juntas', [Campo('imagenes', 'Imágenes', TipoCampo.imagenes), Campo('columnas', 'Por fila', TipoCampo.numero, min: 1, max: 6, def: 4), _alto], inicial: {'columnas': 4, 'alto': 'S'}),
  TipoBloque('video', 'Video', Icons.play_circle_outline, 'Un video de YouTube', [Campo('enlace', 'Enlace de YouTube', TipoCampo.texto), _titulo, _alto], inicial: {'alto': 'M'}, ancho: 6),
  TipoBloque('ventajas', 'Ventajas', Icons.checklist, 'Envíos, cambios, pagos: lo que da confianza', [
    Campo('items', 'Ventajas', TipoCampo.lista, sub: [Campo('icono', 'Ícono', TipoCampo.icono), Campo('titulo', 'Título', TipoCampo.texto), Campo('texto', 'Texto', TipoCampo.texto)]), _alin,
  ], inicial: {'items': [{'icono': 'envio', 'titulo': 'Envíos a domicilio', 'texto': 'Elige tu zona al comprar.'}, {'icono': 'cambio', 'titulo': 'Cambios de talla', 'texto': 'Con tu boleta y la etiqueta puesta.'}, {'icono': 'pago', 'titulo': 'Paga con Yape o Plin', 'texto': 'También por transferencia.'}]}),
  TipoBloque('testimonios', 'Opiniones', Icons.format_quote, 'Lo que dicen tus clientes', [
    _titulo, _talla, Campo('items', 'Opiniones', TipoCampo.lista, sub: [Campo('texto', 'Qué dijo', TipoCampo.parrafo), Campo('nombre', 'Nombre', TipoCampo.texto)]),
  ], inicial: {'titulo': 'Quienes ya compraron', 'items': []}),
  TipoBloque('preguntas', 'Preguntas frecuentes', Icons.help_outline, 'Respuestas que se despliegan', [
    _titulo, _talla, Campo('items', 'Preguntas', TipoCampo.lista, sub: [Campo('pregunta', 'Pregunta', TipoCampo.texto), Campo('respuesta', 'Respuesta', TipoCampo.parrafo)]),
  ], inicial: {'titulo': 'Antes de comprar', 'items': [
    {'pregunta': '¿Cómo sé mi talla?', 'respuesta': 'En cada prenda verás las tallas disponibles. Si dudas entre dos, escríbenos por WhatsApp con tus medidas.'},
    {'pregunta': '¿Puedo cambiar la prenda?', 'respuesta': 'Sí, con tu comprobante y la etiqueta puesta.'}, {'pregunta': '¿Cómo pago?', 'respuesta': 'Al terminar tu pedido verás los datos para pagar.'}]}),
  TipoBloque('whatsapp', 'WhatsApp', Icons.chat_outlined, 'Invita a escribirte con el mensaje ya puesto', [
    _titulo, _talla, Campo('texto', 'Texto', TipoCampo.parrafo), Campo('boton', 'Texto del botón', TipoCampo.texto, def: 'Escríbenos'), Campo('mensaje', 'Mensaje ya escrito', TipoCampo.parrafo, ayuda: 'Vacío = tu mensaje de consulta general'), _alin,
  ], inicial: {'titulo': '¿Dudas con la talla?', 'texto': 'Mándanos tus medidas y te decimos cuál te queda.', 'boton': 'Escríbenos', 'fondo': 'suave'}),
  TipoBloque('ubicacion', 'Dónde estamos', Icons.place_outlined, 'Tu tienda en el mapa, con dirección, horario y cómo llegar', [
    _titulo, _talla, Campo('punto', 'Mapa', TipoCampo.mapa),
    Campo('referencia', 'Cómo reconocer el local', TipoCampo.texto, ayuda: 'Por ejemplo: segundo piso, al costado del banco'),
    Campo('lugares', 'Lugares cercanos', TipoCampo.lista, sub: [Campo('nombre', 'Lugar', TipoCampo.texto, ayuda: 'Una estación, una galería, un parque'), Campo('nota', 'Nota', TipoCampo.texto, ayuda: 'Por ejemplo: a dos cuadras')]),
    Campo('imagen', 'Foto del local', TipoCampo.imagen), _alto,
  ], inicial: {'titulo': 'Visítanos'}),
  TipoBloque('cinta', 'Cinta de aviso', Icons.horizontal_rule, 'Una franja con un mensaje corto', [Campo('texto', 'Mensaje', TipoCampo.texto), _accion], inicial: {'texto': 'Nueva temporada en tienda', 'fondo': 'acento', 'completo': true}),
  TipoBloque('redes', 'Redes sociales', Icons.alternate_email, 'Botones a tus redes', [_titulo, _alin], inicial: {'titulo': 'Síguenos', 'alineacion': 'centro'}, ancho: 6),
  TipoBloque('espacio', 'Espacio', Icons.height, 'Aire entre cuadros', [Campo('alto_px', 'Alto', TipoCampo.numero, min: 8, max: 200, def: 48), Campo('linea', 'Con línea', TipoCampo.interruptor)], inicial: {'alto_px': 48}),
];
TipoBloque tipoBloque(String k) => tiposBloque.firstWhere((t) => t.clave == k, orElse: () => tiposBloque.firstWhere((t) => t.clave == 'texto'));

/// Lista de destinos para "Al tocar, abre".
Map<String, String> accionesPosibles(DatosTienda d, Diseno diseno) => {
  '': 'Nada', 'catalogo': 'Todo el catálogo', 'ofertas': 'Las ofertas', 'whatsapp': 'WhatsApp',
  for (final c in d.categorias) 'categoria:${c.id}': 'Categoría: ${c.nombre}',
  for (final x in const {'mujer': 'Mujer', 'hombre': 'Hombre', 'ninos': 'Niños', 'bebe': 'Bebé'}.entries) 'publico:${x.key}': 'Para: ${x.value}',
  for (final p in diseno.paginas) 'pagina:${p.id}': 'Página: ${p.titulo}',
};
Map<String, String> seleccionesPosibles(DatosTienda d) => {
  'nuevas': 'Las más nuevas', 'ofertas': 'En oferta', 'destacadas': 'Destacadas', 'escogidas': 'Las escojo yo',
  for (final c in d.categorias) 'categoria:${c.id}': 'Categoría: ${c.nombre}',
  for (final x in const {'mujer': 'Mujer', 'hombre': 'Hombre', 'ninos': 'Niños'}.entries) 'publico:${x.key}': 'Para: ${x.value}',
};
