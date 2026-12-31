/// Qué cuadros existen y qué se puede cambiar en cada uno. El editor arma sus controles a partir de aquí.
library;

import 'package:material_ui/material_ui.dart';

import 'bloques.dart' show bloquesPropios;
import 'diseno.dart';
import 'modelos.dart';

enum TipoCampo { texto, parrafo, talla, alineacion, fondo, imagen, imagenes, accion, seleccion, prenda, prendas, numero, opcion, interruptor, lista, icono, mapa, letra, fecha, video, dibujo, puntos }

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
  const TipoBloque(this.clave, this.nombre, this.icono, this.descripcion, this.campos, {this.inicial = const {}, this.ancho = 12, this.grupo = 'textos'});
  final String clave, nombre, descripcion;

  /// Con qué otros cuadros se muestra en el editor. Ver [gruposBloque].
  final String grupo;
  final IconData icono;
  final List<Campo> campos;
  final Mapa inicial;
  final int ancho;
  Bloque crear() => Bloque.nuevo(clave, ancho: ancho, p: Map<String, dynamic>.from(inicial));
}

/// Cómo se ordenan los cuadros en el editor.
const gruposBloque = {'vender': 'Para vender', 'mostrar': 'Fotos y videos', 'textos': 'Textos y botones', 'confianza': 'Para dar confianza', 'contacto': 'Que te escriban', 'adorno': 'Detalles'};

const _comoRico = '**negrita**, *cursiva*, [texto](enlace) y un guion al empezar para viñetas';
const altos = {'S': 'Bajo', 'M': 'Medio', 'L': 'Alto', 'XL': 'Muy alto'};
const _titulo = Campo('titulo', 'Título', TipoCampo.texto);
const _talla = Campo('talla', 'Talla del título', TipoCampo.talla, def: 'M');
const _alin = Campo('alineacion', 'Alineación', TipoCampo.alineacion, def: 'izquierda');
const _boton = Campo('boton', 'Texto del botón', TipoCampo.texto, ayuda: 'Vacío = sin botón');
const _accion = Campo('accion', 'Al tocar, abre', TipoCampo.accion);
const _alto = Campo('alto', 'Alto', TipoCampo.opcion, opciones: altos, def: 'M');
const _letra = Campo('letra', 'Letra de este título', TipoCampo.letra, def: '');
const _dibujo = Campo('dibujo', 'Dibujo, si no hay foto', TipoCampo.dibujo, def: '', si: 'imagen=');
const _video = Campo('video', 'Video de fondo', TipoCampo.video, ayuda: 'Corto y sin sonido: se repite solo. Tapa a la imagen');
const _oscurecer = Campo('oscurecer', 'Oscurecer la imagen (%)', TipoCampo.numero, min: 0, max: 80, def: 30);
const _selec = Campo('seleccion', 'Qué prendas muestra', TipoCampo.seleccion, def: 'nuevas');
const _escog = Campo('ids', 'Prendas escogidas', TipoCampo.prendas, si: 'seleccion=escogidas');

/// Opciones que tienen todos los cuadros.
const camposComunes = [
  Campo('fondo', 'Color de fondo', TipoCampo.fondo, def: ''),
  Campo('fondo2', 'Mezclar con otro color', TipoCampo.fondo, def: '', si: 'fondo!='),
  Campo('fondo_dir', 'Hacia dónde cambia', TipoCampo.opcion, opciones: {'': 'Abajo', 'lado': 'Al lado', 'esquina': 'En diagonal'}, def: '', si: 'fondo2!='),
  Campo('fondo_img', 'Foto de fondo', TipoCampo.imagen),
  Campo('oscurecer_fondo', 'Oscurecer la foto de fondo (%)', TipoCampo.numero, min: 0, max: 80, def: 45, si: 'fondo_img!='),
  Campo('tinta', 'Color del texto', TipoCampo.fondo, def: '', ayuda: 'Sin elegir: el que mejor se lee'),
  Campo('relleno', 'Espacio interior', TipoCampo.opcion, opciones: {'0': 'Nada', 'S': 'Poco', 'M': 'Medio', 'L': 'Mucho'}),
  Campo('completo', 'De borde a borde de la pantalla', TipoCampo.interruptor),
  Campo('entrada', 'Cómo aparece', TipoCampo.opcion, opciones: {'': 'Como toda la web', 'nada': 'Quieto', 'aparecer': 'Se aclara', 'subir': 'Sube', 'lado': 'Entra de lado', 'crecer': 'Crece'}, def: ''),
  Campo('movil', 'En el celular', TipoCampo.opcion, opciones: {'': 'Automático', 'completo': 'A lo ancho', 'medio': 'Media pantalla', 'oculto': 'No mostrar'}, def: ''),
];

/// Las opciones comunes que sí sirven en ese cuadro.
bool campoComun(Bloque b, Campo c) => switch (c.clave) {
  'completo' => b.ancho == 12 && b.tipo != 'ventana',
  'fondo_img' || 'oscurecer_fondo' || 'relleno' => !bloquesPropios.contains(b.tipo),
  'fondo2' || 'fondo_dir' => !const {'imagen', 'video', 'comparar', 'ventana', 'cinta', 'marquesina', 'carrusel', 'espacio'}.contains(b.tipo),
  'tinta' => !const {'imagen', 'video', 'comparar', 'ventana', 'espacio', 'separador', 'carrusel'}.contains(b.tipo),
  'entrada' => !const {'ventana', 'espacio', 'separador'}.contains(b.tipo),
  _ => true,
} && c.visible(b);

const tiposBloque = <TipoBloque>[
  TipoBloque('portada', 'Portada', Icons.panorama_outlined, 'Lo primero que se ve: título grande con imagen o con tus prendas colgadas', [
    _titulo, Campo('talla', 'Talla del título', TipoCampo.talla, def: 'XL'), Campo('bajada', 'Texto', TipoCampo.parrafo), _boton, _accion, Campo('boton2', 'Segundo botón', TipoCampo.texto), Campo('accion2', 'El segundo abre', TipoCampo.accion),
    _letra, Campo('imagen', 'Imagen de fondo', TipoCampo.imagen), _video, _oscurecer, _dibujo,
    Campo('colgador', 'Colgar prendas en la portada', TipoCampo.interruptor), Campo('seleccion', 'Prendas colgadas', TipoCampo.seleccion, def: 'nuevas', si: 'colgador=true'), _escog,
    Campo('alto', 'Alto', TipoCampo.opcion, opciones: altos, def: 'L'), _alin,
  ], inicial: {'titulo': 'Lo nuevo ya está colgado', 'bajada': 'Prendas elegidas talla por talla. Míralas aquí y pídelas hoy.', 'boton': 'Ver catálogo', 'accion': 'catalogo', 'talla': 'XL', 'alto': 'L', 'fondo': 'suave', 'colgador': true, 'completo': true}, grupo: 'mostrar'),
  TipoBloque('colgador', 'Colgador', Icons.dry_cleaning_outlined, 'Prendas colgadas en una barra que se arrastra', [
    _titulo, _talla, _selec, _escog, Campo('cantidad', 'Cuántas', TipoCampo.numero, min: 3, max: 20, def: 10), _alin,
  ], inicial: {'titulo': 'Recién colgado', 'seleccion': 'nuevas', 'completo': true}, grupo: 'vender'),
  TipoBloque('prenda', 'Cuadro de venta', Icons.sell_outlined, 'Una sola prenda con precio y botón, por ejemplo un jean', [
    Campo('prenda_id', 'Prenda', TipoCampo.prenda), Campo('titulo', 'Título', TipoCampo.texto, ayuda: 'Vacío = nombre de la prenda'), _talla, Campo('texto', 'Texto', TipoCampo.parrafo),
    Campo('boton', 'Texto del botón', TipoCampo.texto, def: 'Comprar'), Campo('imagen', 'Otra imagen', TipoCampo.imagen, ayuda: 'Reemplaza la foto de la prenda'),
    Campo('forma', 'Forma', TipoCampo.opcion, opciones: {'arriba': 'Imagen arriba', 'lado': 'Imagen al lado'}, def: 'arriba'), _alto,
  ], inicial: {'boton': 'Comprar', 'alto': 'M', 'fondo': 'suave'}, ancho: 4, grupo: 'vender'),
  TipoBloque('prendas', 'Grupo de prendas', Icons.grid_view_outlined, 'Varias prendas en cuadrícula: nuevas, ofertas, por categoría o las que escojas', [
    _titulo, _talla, _selec, _escog, Campo('cantidad', 'Cuántas', TipoCampo.numero, min: 1, max: 40, def: 8), Campo('columnas', 'Por fila', TipoCampo.numero, min: 1, max: 6, def: 4),
    Campo('boton', 'Botón al final', TipoCampo.texto), _accion, _alin,
  ], inicial: {'titulo': 'Lo más nuevo', 'seleccion': 'nuevas', 'cantidad': 8, 'columnas': 4}, grupo: 'vender'),
  TipoBloque('banner', 'Anuncio', Icons.campaign_outlined, 'Imagen o color con título y botón', [
    Campo('imagen', 'Imagen', TipoCampo.imagen), _video, _oscurecer, _dibujo, _titulo, _talla, _letra, Campo('bajada', 'Texto', TipoCampo.parrafo), _boton, _accion, _alto, _alin,
    Campo('vertical', 'Posición del texto', TipoCampo.opcion, opciones: {'arriba': 'Arriba', 'centro': 'Al centro', 'abajo': 'Abajo'}, def: 'abajo'),
  ], inicial: {'titulo': 'Jeans que sí te quedan', 'bajada': 'Tallas de la 26 a la 36.', 'boton': 'Ver jeans', 'accion': 'catalogo', 'fondo': 'primario', 'alto': 'M'}, ancho: 6, grupo: 'mostrar'),
  TipoBloque('categorias', 'Categorías', Icons.category_outlined, 'Accesos a cada tipo de prenda', [
    _titulo, _talla, Campo('estilo', 'Estilo', TipoCampo.opcion, opciones: {'cuadros': 'Cuadros con dibujo', 'botones': 'Botones'}, def: 'cuadros'), _alin,
  ], inicial: {'titulo': 'Busca por prenda'}, grupo: 'vender'),
  TipoBloque('titulo', 'Título', Icons.title, 'Un título suelto para acomodar donde quieras', [Campo('texto', 'Título', TipoCampo.texto), _talla, _letra, Campo('bajada', 'Texto debajo', TipoCampo.parrafo), _alin],
      inicial: {'texto': 'Escribe tu título', 'talla': 'L'}, grupo: 'textos'),
  TipoBloque('texto', 'Texto', Icons.notes, 'Un párrafo libre, con negritas, enlaces y viñetas', [Campo('texto', 'Texto', TipoCampo.parrafo, ayuda: _comoRico), Campo('tamano', 'Tamaño', TipoCampo.numero, min: 13, max: 28, def: 17), _alin],
      inicial: {'texto': 'Cuenta aquí quiénes son, cómo hacen su ropa o cualquier detalle que ayude a comprar.'}, ancho: 6, grupo: 'textos'),
  TipoBloque('imagen', 'Imagen', Icons.image_outlined, 'Una foto tuya', [
    Campo('imagen', 'Imagen', TipoCampo.imagen), _dibujo, _alto, Campo('ajuste', 'Ajuste', TipoCampo.opcion, opciones: {'cubrir': 'Llenar el cuadro', 'contener': 'Mostrar completa'}, def: 'cubrir'), Campo('pie', 'Texto debajo', TipoCampo.texto), _accion,
  ], inicial: {'alto': 'M'}, ancho: 6, grupo: 'mostrar'),
  TipoBloque('galeria', 'Galería', Icons.photo_library_outlined, 'Varias fotos juntas', [Campo('imagenes', 'Imágenes', TipoCampo.imagenes), Campo('columnas', 'Por fila', TipoCampo.numero, min: 1, max: 6, def: 4), _alto], inicial: {'columnas': 4, 'alto': 'S'}, grupo: 'mostrar'),
  TipoBloque('video', 'Video', Icons.play_circle_outline, 'De YouTube, TikTok, Instagram, Facebook o Vimeo, o uno corto que subas', [
    Campo('enlace', 'Enlace del video', TipoCampo.texto, ayuda: 'Copia el enlace desde YouTube, TikTok, Instagram, Facebook o Vimeo'), Campo('archivo', 'O sube un video corto', TipoCampo.video),
    Campo('solo', 'Empieza solo, sin sonido, y se repite', TipoCampo.interruptor, si: 'archivo!='), Campo('forma', 'Forma', TipoCampo.opcion, opciones: {'horizontal': 'Echado', 'vertical': 'Parado, como TikTok'}, def: 'horizontal'),
    Campo('portada', 'Foto antes de reproducir', TipoCampo.imagen), _titulo, _alto,
  ], inicial: {'alto': 'M'}, ancho: 6, grupo: 'mostrar'),
  TipoBloque('ventajas', 'Ventajas', Icons.checklist, 'Envíos, cambios, pagos: lo que da confianza', [
    Campo('items', 'Ventajas', TipoCampo.lista, sub: [Campo('icono', 'Ícono', TipoCampo.icono), Campo('titulo', 'Título', TipoCampo.texto), Campo('texto', 'Texto', TipoCampo.texto)]), _alin,
  ], inicial: {'items': [{'icono': 'envio', 'titulo': 'Envíos a domicilio', 'texto': 'Elige tu zona al comprar.'}, {'icono': 'cambio', 'titulo': 'Cambios de talla', 'texto': 'Con tu boleta y la etiqueta puesta.'}, {'icono': 'pago', 'titulo': 'Paga con Yape o Plin', 'texto': 'También por transferencia.'}]}, grupo: 'confianza'),
  TipoBloque('testimonios', 'Opiniones', Icons.format_quote, 'Lo que dicen tus clientes', [
    _titulo, _talla, Campo('items', 'Opiniones', TipoCampo.lista, sub: [Campo('texto', 'Qué dijo', TipoCampo.parrafo), Campo('nombre', 'Nombre', TipoCampo.texto)]),
  ], inicial: {'titulo': 'Quienes ya compraron', 'items': []}, grupo: 'confianza'),
  TipoBloque('preguntas', 'Preguntas frecuentes', Icons.help_outline, 'Respuestas que se despliegan', [
    _titulo, _talla, Campo('items', 'Preguntas', TipoCampo.lista, sub: [Campo('pregunta', 'Pregunta', TipoCampo.texto), Campo('respuesta', 'Respuesta', TipoCampo.parrafo, ayuda: _comoRico)]),
  ], inicial: {'titulo': 'Antes de comprar', 'items': [
    {'pregunta': '¿Cómo sé mi talla?', 'respuesta': 'En cada prenda verás las tallas disponibles. Si dudas entre dos, escríbenos por WhatsApp con tus medidas.'},
    {'pregunta': '¿Puedo cambiar la prenda?', 'respuesta': 'Sí, con tu comprobante y la etiqueta puesta.'}, {'pregunta': '¿Cómo pago?', 'respuesta': 'Al terminar tu pedido verás los datos para pagar.'}]}, grupo: 'confianza'),
  TipoBloque('whatsapp', 'WhatsApp', Icons.chat_outlined, 'Invita a escribirte con el mensaje ya puesto', [
    _titulo, _talla, Campo('texto', 'Texto', TipoCampo.parrafo), Campo('boton', 'Texto del botón', TipoCampo.texto, def: 'Escríbenos'), Campo('mensaje', 'Mensaje ya escrito', TipoCampo.parrafo, ayuda: 'Vacío = tu mensaje de consulta general'), _alin,
  ], inicial: {'titulo': '¿Dudas con la talla?', 'texto': 'Mándanos tus medidas y te decimos cuál te queda.', 'boton': 'Escríbenos', 'fondo': 'suave'}, grupo: 'contacto'),
  TipoBloque('ubicacion', 'Dónde estamos', Icons.place_outlined, 'Tu tienda en el mapa, con dirección, horario y cómo llegar', [
    _titulo, _talla, Campo('punto', 'Mapa', TipoCampo.mapa),
    Campo('referencia', 'Cómo reconocer el local', TipoCampo.texto, ayuda: 'Por ejemplo: segundo piso, al costado del banco'),
    Campo('lugares', 'Lugares cercanos', TipoCampo.lista, sub: [Campo('nombre', 'Lugar', TipoCampo.texto, ayuda: 'Una estación, una galería, un parque'), Campo('nota', 'Nota', TipoCampo.texto, ayuda: 'Por ejemplo: a dos cuadras')]),
    Campo('imagen', 'Foto del local', TipoCampo.imagen), _alto,
  ], inicial: {'titulo': 'Visítanos'}, grupo: 'contacto'),
  TipoBloque('cinta', 'Cinta de aviso', Icons.horizontal_rule, 'Una franja con un mensaje corto', [Campo('texto', 'Mensaje', TipoCampo.texto), _accion], inicial: {'texto': 'Nueva temporada en tienda', 'fondo': 'acento', 'completo': true}, grupo: 'adorno'),
  TipoBloque('redes', 'Redes sociales', Icons.alternate_email, 'Botones a tus redes', [_titulo, _alin], inicial: {'titulo': 'Síguenos', 'alineacion': 'centro'}, ancho: 6, grupo: 'contacto'),
  TipoBloque('espacio', 'Espacio', Icons.height, 'Aire entre cuadros', [Campo('alto_px', 'Alto', TipoCampo.numero, min: 8, max: 200, def: 48), Campo('linea', 'Con línea', TipoCampo.interruptor)], inicial: {'alto_px': 48}, grupo: 'adorno'),
  TipoBloque('carrusel', 'Carrusel', Icons.view_carousel_outlined, 'Varios anuncios que se turnan solos o al deslizar', [
    Campo('items', 'Láminas', TipoCampo.lista, sub: [Campo('titulo', 'Título', TipoCampo.texto), Campo('bajada', 'Texto', TipoCampo.parrafo), Campo('imagen', 'Imagen', TipoCampo.imagen), Campo('video', 'Video de fondo', TipoCampo.video), Campo('dibujo', 'Dibujo, si no hay foto', TipoCampo.dibujo, def: '', si: 'imagen='), Campo('fondo', 'Color de fondo', TipoCampo.fondo, def: ''), Campo('boton', 'Texto del botón', TipoCampo.texto), _accion]),
    Campo('segundos', 'Segundos por lámina (0: no se mueve sola)', TipoCampo.numero, min: 0, max: 15, def: 6), Campo('talla', 'Talla del título', TipoCampo.talla, def: 'L'), _letra, Campo('alto', 'Alto', TipoCampo.opcion, opciones: altos, def: 'L'), _oscurecer, _alin,
  ], inicial: {'completo': true, 'items': [{'titulo': 'Lo nuevo ya llegó', 'bajada': 'Mira las prendas de esta semana.', 'boton': 'Ver lo nuevo', 'accion': 'catalogo', 'fondo': 'primario', 'dibujo': 'vestido'}, {'titulo': 'Últimas tallas', 'bajada': 'Precio rebajado hasta agotar.', 'boton': 'Ver ofertas', 'accion': 'ofertas', 'fondo': 'acento', 'dibujo': 'casaca'}]}, grupo: 'mostrar'),
  TipoBloque('foto_texto', 'Foto con texto', Icons.vertical_split_outlined, 'Una foto a un lado y tu historia al otro', [
    Campo('imagen', 'Imagen', TipoCampo.imagen), _dibujo, Campo('fondo_foto', 'Fondo del dibujo', TipoCampo.fondo, def: '', si: 'dibujo!='), _titulo, _talla, Campo('texto', 'Texto', TipoCampo.parrafo, ayuda: _comoRico), _boton, _accion,
    Campo('lado', 'La foto va', TipoCampo.opcion, opciones: {'izquierda': 'A la izquierda', 'derecha': 'A la derecha'}, def: 'izquierda'), _alto, _alin,
  ], inicial: {'titulo': 'Hecho con calma', 'texto': 'Cuenta quién cose tus prendas, con qué tela y qué cuidas en cada una.', 'dibujo': 'polera', 'alto': 'L'}, grupo: 'textos'),
  TipoBloque('tarjetas', 'Tarjetas', Icons.dashboard_outlined, 'Cuadros con foto, título y botón: colecciones, servicios, sedes', [
    _titulo, _talla, Campo('items', 'Tarjetas', TipoCampo.lista, sub: [Campo('titulo', 'Título', TipoCampo.texto), Campo('texto', 'Texto', TipoCampo.parrafo), Campo('imagen', 'Imagen', TipoCampo.imagen), Campo('dibujo', 'Dibujo, si no hay foto', TipoCampo.dibujo, def: '', si: 'imagen='), Campo('fondo', 'Fondo del dibujo', TipoCampo.fondo, def: '', si: 'imagen='), Campo('boton', 'Texto del botón', TipoCampo.texto), _accion]),
    Campo('estilo', 'Estilo', TipoCampo.opcion, opciones: {'limpia': 'Texto debajo', 'encima': 'Texto encima', 'caja': 'En caja'}, def: 'limpia'), Campo('columnas', 'Por fila', TipoCampo.numero, min: 1, max: 6, def: 3), Campo('alto', 'Alto de la foto', TipoCampo.opcion, opciones: altos, def: 'S'),
    Campo('de_a_dos', 'De a dos en el celular', TipoCampo.interruptor), _alin,
  ], inicial: {'titulo': 'Nuestras colecciones', 'columnas': 3, 'items': [{'titulo': 'Para el trabajo', 'texto': 'Blusas y pantalones que no se arrugan.', 'dibujo': 'camisa', 'accion': 'catalogo'}, {'titulo': 'Para el fin de semana', 'texto': 'Polos, jeans y poleras.', 'dibujo': 'polera', 'accion': 'catalogo'}, {'titulo': 'Para salir', 'texto': 'Vestidos y faldas.', 'dibujo': 'vestido', 'accion': 'catalogo'}]}, grupo: 'mostrar'),
  TipoBloque('pestanas', 'Prendas en pestañas', Icons.tab_outlined, 'Cambia de grupo sin salir de la página', [
    _titulo, _talla, Campo('items', 'Pestañas', TipoCampo.lista, sub: [Campo('titulo', 'Nombre', TipoCampo.texto), _selec]), Campo('cantidad', 'Cuántas en cada una', TipoCampo.numero, min: 1, max: 24, def: 8), Campo('columnas', 'Por fila', TipoCampo.numero, min: 1, max: 6, def: 4), _alin,
  ], inicial: {'titulo': 'Elige por dónde empezar', 'items': [{'titulo': 'Lo nuevo', 'seleccion': 'nuevas'}, {'titulo': 'En oferta', 'seleccion': 'ofertas'}, {'titulo': 'Destacadas', 'seleccion': 'destacadas'}]}, grupo: 'vender'),
  TipoBloque('cuenta', 'Cuenta regresiva', Icons.timer_outlined, 'Días, horas y minutos que faltan para algo', [
    _titulo, Campo('talla', 'Talla del título', TipoCampo.talla, def: 'L'), Campo('bajada', 'Texto', TipoCampo.parrafo), Campo('hasta', 'Termina', TipoCampo.fecha), Campo('final', 'Texto cuando termina', TipoCampo.texto, ayuda: 'Vacío: el cuadro desaparece solo'), _boton, _accion, _alin,
  ], inicial: {'titulo': 'La oferta termina en', 'boton': 'Ver ofertas', 'accion': 'ofertas', 'fondo': 'primario', 'alineacion': 'centro', 'relleno': 'M'}, grupo: 'vender'),
  TipoBloque('puntos', 'Foto para comprar', Icons.ads_click, 'Una foto con puntos que se tocan para ver cada prenda', [
    _titulo, _talla, Campo('imagen', 'Imagen', TipoCampo.imagen), Campo('items', 'Prendas marcadas', TipoCampo.puntos), Campo('alto', 'Alto', TipoCampo.opcion, opciones: altos, def: 'L'),
  ], inicial: {'titulo': 'Compra lo que ves', 'alto': 'L', 'items': []}, grupo: 'vender'),
  TipoBloque('comparar', 'Antes y después', Icons.compare_outlined, 'Dos fotos y una línea que se arrastra', [
    Campo('antes', 'Foto de antes', TipoCampo.imagen), Campo('texto_antes', 'Palabra', TipoCampo.texto, def: 'Antes'), Campo('despues', 'Foto de después', TipoCampo.imagen), Campo('texto_despues', 'Palabra', TipoCampo.texto, def: 'Después'), _alto,
  ], inicial: {'alto': 'M'}, ancho: 6, grupo: 'mostrar'),
  TipoBloque('botones', 'Botones', Icons.smart_button_outlined, 'Uno o varios botones hacia donde quieras', [
    _titulo, _talla, Campo('items', 'Botones', TipoCampo.lista, sub: [Campo('texto', 'Texto', TipoCampo.texto), _accion, Campo('estilo', 'Estilo', TipoCampo.opcion, opciones: {'': 'Como toda la web', 'solido': 'Lleno', 'borde': 'Con borde', 'suave': 'Suave', 'texto': 'Solo texto'}, def: ''), Campo('icono', 'Ícono', TipoCampo.icono, def: '')]),
    Campo('tamano', 'Tamaño', TipoCampo.opcion, opciones: {'S': 'Chico', 'M': 'Normal', 'L': 'Grande'}, def: 'M'), Campo('anchos', 'Uno debajo del otro, a lo ancho', TipoCampo.interruptor), _alin,
  ], inicial: {'items': [{'texto': 'Ver catálogo', 'accion': 'catalogo', 'estilo': '', 'icono': ''}, {'texto': 'Escríbenos', 'accion': 'whatsapp', 'estilo': 'borde', 'icono': 'whatsapp'}], 'alineacion': 'centro'}, grupo: 'textos'),
  TipoBloque('cifras', 'Tus números', Icons.pin_outlined, 'Años, prendas o ciudades: datos tuyos que dan confianza', [
    _titulo, _talla, Campo('items', 'Números', TipoCampo.lista, sub: [Campo('numero', 'Número', TipoCampo.texto), Campo('texto', 'Qué es', TipoCampo.texto)]), _alin,
  ], inicial: {'items': []}, grupo: 'confianza'),
  TipoBloque('pasos', 'Pasos', Icons.format_list_numbered, 'Cómo se compra, cómo se hace un pedido', [
    _titulo, _talla, Campo('items', 'Pasos', TipoCampo.lista, sub: [Campo('titulo', 'Paso', TipoCampo.texto), Campo('texto', 'Explicación', TipoCampo.texto), Campo('icono', 'Ícono en vez del número', TipoCampo.icono, def: '')]),
  ], inicial: {'titulo': 'Así compras', 'items': [{'titulo': 'Elige tu prenda', 'texto': 'Mira color, talla y precio.'}, {'titulo': 'Paga como prefieras', 'texto': 'Yape, Plin o transferencia.'}, {'titulo': 'Recíbela', 'texto': 'A domicilio, por agencia o en la tienda.'}]}, grupo: 'confianza'),
  TipoBloque('marcas', 'Marcas', Icons.workspace_premium_outlined, 'Los logos de las marcas que vendes', [
    _titulo, _talla, Campo('imagenes', 'Logos', TipoCampo.imagenes), Campo('alto_px', 'Alto de cada logo', TipoCampo.numero, min: 24, max: 120, def: 54), Campo('gris', 'En gris', TipoCampo.interruptor), _alin,
  ], inicial: {'alineacion': 'centro'}, grupo: 'confianza'),
  TipoBloque('formulario', 'Formulario', Icons.fact_check_outlined, 'El cliente llena sus datos y te llegan por WhatsApp', [
    _titulo, _talla, Campo('texto', 'Texto', TipoCampo.parrafo), Campo('items', 'Preguntas', TipoCampo.lista, sub: [Campo('nombre', 'Pregunta', TipoCampo.texto), Campo('ayuda', 'Ejemplo dentro de la caja', TipoCampo.texto), Campo('obligatorio', 'Obligatoria', TipoCampo.interruptor), Campo('largo', 'Respuesta larga', TipoCampo.interruptor)]),
    Campo('boton', 'Texto del botón', TipoCampo.texto, def: 'Enviar por WhatsApp'), Campo('mensaje', 'Cómo empieza el mensaje', TipoCampo.parrafo),
  ], inicial: {'titulo': 'Pide tu cotización', 'boton': 'Enviar por WhatsApp', 'fondo': 'suave', 'items': [{'nombre': 'Tu nombre', 'obligatorio': true}, {'nombre': 'Qué necesitas', 'ayuda': 'Prenda, tallas y cantidad', 'obligatorio': true, 'largo': true}]}, grupo: 'contacto'),
  TipoBloque('ventana', 'Ventana que sale sola', Icons.web_asset_outlined, 'Un anuncio que aparece al entrar: una promo, un aviso', [
    _titulo, Campo('texto', 'Texto', TipoCampo.parrafo), Campo('imagen', 'Imagen', TipoCampo.imagen), _dibujo, _boton, _accion, Campo('segundos', 'Sale a los (segundos)', TipoCampo.numero, min: 0, max: 60, def: 4), Campo('cada', 'La ve', TipoCampo.opcion, opciones: {'visita': 'Una vez por visita', 'dia': 'Una vez al día', 'semana': 'Una vez por semana'}, def: 'dia'),
  ], inicial: {'titulo': 'Antes de irte', 'texto': 'Escribe aquí tu promoción.', 'boton': 'Ver ofertas', 'accion': 'ofertas', 'segundos': 4, 'cada': 'dia'}, grupo: 'contacto'),
  TipoBloque('marquesina', 'Texto que pasa', Icons.text_rotation_none, 'Una franja con frases que corren sin parar', [
    Campo('texto', 'Frases, una por línea', TipoCampo.parrafo), Campo('talla', 'Talla de la letra', TipoCampo.talla, def: 'S'), _letra, Campo('icono', 'Ícono entre frases', TipoCampo.icono, def: 'estrella'), Campo('velocidad', 'Velocidad', TipoCampo.numero, min: 20, max: 200, def: 60), _accion,
  ], inicial: {'texto': 'Envíos a todo el Perú\nCambios de talla\nPaga con Yape o Plin', 'fondo': 'texto', 'completo': true}, grupo: 'adorno'),
  TipoBloque('separador', 'Borde con forma', Icons.waves, 'Una onda o un corte entre dos partes de la página', [
    Campo('forma', 'Forma', TipoCampo.opcion, opciones: {'onda': 'Onda', 'arco': 'Arco', 'diagonal': 'Diagonal', 'zigzag': 'Zigzag', 'festones': 'Festones'}, def: 'onda'), Campo('alto_px', 'Alto', TipoCampo.numero, min: 16, max: 180, def: 60), Campo('voltear', 'Al revés', TipoCampo.interruptor),
  ], inicial: {'fondo': 'suave', 'completo': true, 'alto_px': 60}, grupo: 'adorno'),
];
TipoBloque tipoBloque(String k) => tiposBloque.firstWhere((t) => t.clave == k, orElse: () => tiposBloque.firstWhere((t) => t.clave == 'texto'));

/// Lista de destinos para "Al tocar, abre".
Map<String, String> accionesPosibles(DatosTienda d, Diseno diseno) => {
  '': 'Nada', 'pagina:inicio': 'La página de inicio', 'catalogo': 'Todo el catálogo', 'ofertas': 'Las ofertas', 'whatsapp': 'WhatsApp',
  for (final c in d.categorias) 'categoria:${c.id}': 'Categoría: ${c.nombre}',
  for (final x in const {'mujer': 'Mujer', 'hombre': 'Hombre', 'ninos': 'Niños', 'bebe': 'Bebé'}.entries) 'publico:${x.key}': 'Para: ${x.value}',
  if (d.permiteMapa) 'ubicacion': 'Dónde estamos', 'cambios': 'Cambios y devoluciones', if (!d.personal) 'comprobante': 'Buscar un comprobante',
  for (final p in diseno.paginas) if (!p.esInicio) 'pagina:${p.id}': 'Página: ${p.titulo}',
};
Map<String, String> seleccionesPosibles(DatosTienda d) => {
  'nuevas': 'Las más nuevas', 'ofertas': 'En oferta', 'destacadas': 'Destacadas', 'escogidas': 'Las escojo yo',
  for (final c in d.categorias) 'categoria:${c.id}': 'Categoría: ${c.nombre}',
  for (final x in const {'mujer': 'Mujer', 'hombre': 'Hombre', 'ninos': 'Niños'}.entries) 'publico:${x.key}': 'Para: ${x.value}',
};
