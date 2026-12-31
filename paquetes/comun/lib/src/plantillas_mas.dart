part of 'plantillas.dart';

/// Frases cortas y ciertas de la tienda, para el texto que pasa.
String _frases(DatosTienda d, List<String> propias) => [...propias, if (d.shalom != null) 'Envíos a todo el Perú por Shalom', if (d.web['envio_gratis_desde'] != null) 'Envío gratis desde ${soles(decimal(d.web['envio_gratis_desde']))}', if (d.web['recojo'] != false) 'Recoge en tienda'].join('\n');

/// Hasta [n] categorías con prendas, para armar accesos.
List<Mapa> _accesos(DatosTienda d, int n, List<String> fondos, {String boton = ''}) => [
  for (final (i, c) in d.categorias.where((c) => d.prendas.any((p) => p.categoriaId == c.id)).take(n).indexed) {'titulo': c.nombre, 'texto': '', 'dibujo': c.silueta, 'fondo': fondos[i % fondos.length], 'boton': boton, 'accion': 'categoria:${c.id}'},
];

Mapa _paso(String titulo, String texto, [String icono = '']) => {'titulo': titulo, 'texto': texto, 'icono': icono};
Mapa _dato(String nombre, String ayuda, {bool obligatorio = false, bool largo = false}) => {'nombre': nombre, 'ayuda': ayuda, 'obligatorio': obligatorio, 'largo': largo};
Mapa _enlace(String texto, String accion, String icono) => {'texto': texto, 'accion': accion, 'icono': icono};

/// Prendas agrupadas por categoría; si hay pocas, por novedad y oferta.
List<Mapa> _pestanas(DatosTienda d) {
  final l = [for (final c in d.categorias) if (d.prendas.any((p) => p.categoriaId == c.id)) {'titulo': c.nombre, 'seleccion': 'categoria:${c.id}'}];
  return l.length >= 2 ? [{'titulo': 'Lo nuevo', 'seleccion': 'nuevas'}, ...l.take(4)] : [{'titulo': 'Lo nuevo', 'seleccion': 'nuevas'}, {'titulo': 'En oferta', 'seleccion': 'ofertas'}, {'titulo': 'Destacadas', 'seleccion': 'destacadas'}];
}

final _mas = <Plantilla>[
  // Azul de caja de zapatos y mucho espacio para medir bien el pie.
  Plantilla('horma', 'Horma', 'Zapatillas, zapatos y sandalias', (d) {
    final z = _cat(d, ['zapatilla']), t = _cat(d, ['taco']);
    return Diseno(plantilla: 'horma', menu: const MenuWeb(forma: 'pildora', boton: 'Mi talla', accion: 'pagina:talla'),
      tema: const Tema(fondo: '#FFFFFF', suave: '#E8ECF7', texto: '#141A33', primario: '#2C3E94', acento: '#F4703A', letraTitulos: 'Figtree', letraTexto: 'Figtree', esquinas: 14, tarjeta: 'sombra', foto: 'cuadrada', pasar: 'acercar', formaBoton: 'redondo'),
      paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
        _b('carrusel', {'completo': true, 'alto': 'L', 'talla': 'XL', 'segundos': 7, 'items': [
          {'titulo': 'El par que no te vas a sacar', 'bajada': 'Mira cada modelo de cerca y elige tu número.', 'boton': 'Ver ${z?.nombre.toLowerCase() ?? 'zapatillas'}', 'accion': _ir(z), 'fondo': 'primario', 'dibujo': 'zapatilla'},
          {'titulo': 'Altura que sí se camina', 'bajada': 'Taco, plantilla y material, explicados en cada par.', 'boton': 'Ver ${t?.nombre.toLowerCase() ?? 'zapatos'}', 'accion': _ir(t), 'fondo': 'acento', 'dibujo': 'taco'},
        ]}),
        _b('pestanas', {'titulo': 'Busca tu par', 'items': _pestanas(d), 'cantidad': 8, 'columnas': 4}),
        _b('foto_texto', {'titulo': '¿Entre dos números?', 'texto': 'Párate sobre una hoja, marca el talón y el dedo más largo, y mide esa línea.\n\nCon los centímetros te decimos tu número en cada modelo.', 'boton': 'Cómo medir mi pie', 'accion': 'pagina:talla', 'dibujo': 'zapatilla', 'fondo_foto': 'suave', 'lado': 'derecha', 'alto': 'M'}),
        _b('ventajas', {'items': _ventajas(d), 'fondo': 'suave', 'relleno': 'M'}), _b('ubicacion', {'titulo': 'Pruébatelos en la tienda'}),
      ]), Pagina(id: 'talla', titulo: 'Mide tu pie', bloques: [
        _b('titulo', {'texto': 'Mide tu pie en tres pasos', 'talla': 'L', 'bajada': 'Hazlo al final del día: el pie se hincha un poco y así no te quedará ajustado.'}),
        _b('pasos', {'titulo': '', 'items': [_paso('Pisa una hoja', 'Pégala a la pared y apoya el talón en ella.'), _paso('Marca el dedo más largo', 'Haz una raya justo donde termina.'), _paso('Mide en centímetros', 'De la pared a la raya. Mide los dos pies y usa el mayor.')]}),
        _b('formulario', {'titulo': 'Te decimos tu número', 'texto': 'Mándanos la medida y el modelo que te gustó.', 'items': [_dato('Medida del pie en cm', 'Por ejemplo: 24.5', obligatorio: true), _dato('Modelo', 'El nombre que ves en la web'), _dato('Número que usas normalmente', '')], 'fondo': 'suave', 'boton': 'Preguntar por WhatsApp'}),
      ]), _nosotros(d)]);
  }, grupos: const ['calzado']),

  // Guinda de cuero engrasado; el menú al costado deja la vitrina entera para el producto.
  Plantilla('cuero', 'Cuero', 'Carteras, mochilas, correas y billeteras', (d) {
    final c = _cat(d, ['bolso', 'mochila']);
    return Diseno(plantilla: 'cuero', menu: const MenuWeb(lugar: 'izquierda', fondo: 'primario', forma: 'linea', logo: 60),
      tema: const Tema(fondo: '#FFFFFF', suave: '#F1E9E7', texto: '#2B1513', primario: '#6A211B', acento: '#D09A5B', letraTitulos: 'Archivo', esquinas: 0, foto: 'cuadrada', pasar: 'foto', estiloBoton: 'solido', formaBoton: 'recto'),
      paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
        _b('foto_texto', {'titulo': 'Se pone mejor con los años', 'texto': 'Carteras y mochilas para todos los días. Abre cada una para ver bolsillos, medidas y colores.', 'boton': 'Ver ${c?.nombre.toLowerCase() ?? 'todo'}', 'accion': _ir(c), 'dibujo': 'bolso', 'fondo_foto': 'acento', 'talla': 'L', 'alto': 'XL', 'lado': 'derecha'}),
        _venta(d, 0, 6, {'alto': 'L'}), _venta(d, 1, 6, {'alto': 'L'}),
        _b('prendas', {'titulo': 'Toda la vitrina', 'seleccion': 'nuevas', 'cantidad': 9, 'columnas': 3, 'boton': 'Ver todo', 'accion': 'catalogo'}),
        _b('foto_texto', {'titulo': 'Cómo cuidar el cuero', 'texto': '- Límpialo con un paño seco, nunca con alcohol.\n- Guárdalo relleno de papel para que no pierda la forma.\n- Si se moja, déjalo secar a la sombra.', 'dibujo': 'mochila', 'fondo_foto': 'suave', 'alto': 'M'}),
        _b('puntos', {'titulo': 'Míralas puestas', 'items': []}), _b('ventajas', {'items': _ventajas(d), 'fondo': 'suave', 'relleno': 'M'}), _b('ubicacion', {'titulo': 'El taller y la tienda'}),
      ]), _nosotros(d)]);
  }, grupos: const ['calzado', 'accesorios']),

  // Plata sobre azul de noche: letra fina, fotos cuadradas y nada que compita con la pieza.
  Plantilla('filigrana', 'Filigrana', 'Joyería y bisutería fina', (d) {
    final a = _cat(d, ['anillo', 'collar', 'reloj']);
    return Diseno(plantilla: 'filigrana', encabezado: 'centrado', menu: const MenuWeb(forma: 'linea', logo: 58),
      tema: const Tema(fondo: '#F5F7F9', suave: '#DFE6EC', texto: '#182430', primario: '#28495F', acento: '#C3AC6B', letraTitulos: 'Cormorant', letraTexto: 'Figtree', esquinas: 2, foto: 'cuadrada', textoTarjeta: 'centro', pasar: 'foto', estiloBoton: 'borde', ancho: 1160),
      paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
        _b('portada', {'titulo': 'Piezas pequeñas para días grandes', 'bajada': 'Anillos, collares y aretes para regalar o para quedártelos.', 'boton': 'Ver las piezas', 'accion': _ir(a), 'talla': 'XL', 'alto': 'L', 'fondo': 'primario', 'dibujo': 'collar', 'completo': true}),
        _b('prendas', {'titulo': 'Recién salidas de la mesa', 'seleccion': 'nuevas', 'cantidad': 6, 'columnas': 3, 'alineacion': 'centro', 'boton': 'Ver todas', 'accion': 'catalogo'}),
        _b('tarjetas', {'titulo': 'Para quién es', 'alineacion': 'centro', 'columnas': 3, 'estilo': 'encima', 'alto': 'M', 'items': [
          {'titulo': 'Para pedir la mano', 'dibujo': 'anillo', 'fondo': 'suave', 'accion': 'catalogo'}, {'titulo': 'Para mamá', 'dibujo': 'collar', 'fondo': 'acento', 'accion': 'catalogo'}, {'titulo': 'Para ti', 'dibujo': 'reloj', 'fondo': 'primario', 'accion': 'catalogo'}]}),
        _b('foto_texto', {'titulo': 'Grabado y medida', 'texto': '¿No sabes la medida del dedo? Mándanos el diámetro de un anillo que ya use y te decimos cuál pedir.', 'boton': 'Preguntar por WhatsApp', 'accion': 'whatsapp', 'dibujo': 'anillo', 'fondo_foto': 'suave', 'alto': 'M'}),
        _b('preguntas', {'titulo': 'Para que te dure', 'items': [{'pregunta': '¿Cómo limpio la plata?', 'respuesta': 'Con un paño suave y seco. Si está muy oscura, tráela a la tienda.'}, {'pregunta': '¿La puedo mojar?', 'respuesta': 'Mejor no: quítatela para bañarte y para dormir.'}, {'pregunta': '¿Hacen piezas a pedido?', 'respuesta': 'Escribe aquí si aceptas pedidos y en cuánto tiempo los entregas.'}]}, 12),
        _b('ubicacion', {'titulo': 'Ven a probártelas', 'fondo': 'suave'}),
      ]), _nosotros(d)]);
  }, grupos: const ['accesorios', 'ocasion']),

  // Pista atlética: rojo tartán con letra alta y carriles de esquina a esquina.
  Plantilla('pique', 'Pique', 'Ropa y calzado deportivo', (d) {
    final z = _cat(d, ['zapatilla', 'short', 'polo']);
    return Diseno(plantilla: 'pique', menu: const MenuWeb(forma: 'linea', fondo: 'texto', boton: 'Ofertas', accion: 'ofertas'),
      tema: const Tema(fondo: '#FFFFFF', suave: '#E9EFF2', texto: '#151B2C', primario: '#C8371F', acento: '#19A99A', letraTitulos: 'Anton', letraTexto: 'Archivo', esquinas: 0, tarjeta: 'limpia', pasar: 'levantar', botonTarjeta: 'Elegir talla'),
      paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
        _b('portada', {'titulo': 'Sal a correr. La ropa ya está lista.', 'bajada': 'Telas que secan rápido y tallas que no aprietan.', 'boton': 'Ver ${z?.nombre.toLowerCase() ?? 'todo'}', 'accion': _ir(z), 'boton2': 'Ver ofertas', 'accion2': 'ofertas', 'talla': 'XL', 'alto': 'XL', 'fondo': 'primario', 'dibujo': 'zapatilla', 'completo': true}),
        _b('marquesina', {'texto': _frases(d, ['Entrena', 'Compite', 'Descansa']), 'talla': 'M', 'fondo': 'texto', 'completo': true, 'icono': 'deporte', 'velocidad': 80}),
        _b('tarjetas', {'columnas': 3, 'estilo': 'encima', 'alto': 'L', 'items': [
          {'titulo': 'Correr', 'texto': 'Livianas y con agarre.', 'dibujo': 'zapatilla', 'fondo': 'acento', 'accion': 'catalogo'}, {'titulo': 'Entrenar', 'texto': 'Que se mueva contigo.', 'dibujo': 'short', 'fondo': 'primario', 'accion': 'catalogo'}, {'titulo': 'Abrigarse', 'texto': 'Para antes y después.', 'dibujo': 'polera', 'fondo': 'suave', 'accion': 'catalogo'}]}),
        _b('prendas', {'titulo': 'En la línea de partida', 'seleccion': 'nuevas', 'cantidad': 8, 'columnas': 4}),
        _b('cuenta', {'titulo': 'La oferta termina en', 'bajada': 'Hasta agotar tallas.', 'boton': 'Ver ofertas', 'accion': 'ofertas', 'fondo': 'acento', 'alineacion': 'centro', 'completo': true, 'relleno': 'M', 'talla': 'XL'}),
        _b('video', {'titulo': 'Así se ve en movimiento', 'alto': 'L'}, 12),
        _b('ventajas', {'items': _ventajas(d)}), _b('ubicacion', {'titulo': 'Pruébatela en tienda', 'fondo': 'suave'}),
      ]), _nosotros(d)]);
  }, grupos: const ['deporte', 'calzado']),

  // De noche, con letra ancha de letrero y el menú guardado: primero se mira, después se busca.
  Plantilla('cuadra', 'Cuadra', 'Urbana, gorras y poleras', (d) {
    final p = _cat(d, ['polera', 'gorra', 'casaca']);
    return Diseno(plantilla: 'cuadra', encabezado: 'centrado', menu: const MenuWeb(lugar: 'oculto', logo: 52, fijo: true),
      tema: const Tema(fondo: '#191722', suave: '#282536', texto: '#F2F0FA', primario: '#B7A0FF', acento: '#FF9E7A', letraTitulos: 'Unbounded', letraTexto: 'Figtree', esquinas: 6, tarjeta: 'encima', foto: 'larga', pasar: 'acercar', formaBoton: 'recto'),
      paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
        _b('portada', {'titulo': 'Nos vemos en la esquina', 'bajada': 'Poleras, gorras y casacas en tiraje corto.', 'boton': 'Ver ${p?.nombre.toLowerCase() ?? 'todo'}', 'accion': _ir(p), 'talla': 'XL', 'alto': 'XL', 'fondo': 'suave', 'fondo2': 'primario', 'fondo_dir': 'esquina', 'tinta': 'texto', 'dibujo': 'gorra', 'completo': true}),
        _b('marquesina', {'texto': _frases(d, ['Tiraje corto', 'Hecho para la calle']), 'talla': 'S', 'fondo': 'primario', 'completo': true, 'icono': 'fuego'}),
        _b('prendas', {'titulo': 'Último lanzamiento', 'seleccion': 'nuevas', 'cantidad': 6, 'columnas': 3}),
        _venta(d, 0, 6, {'alto': 'L'}), _venta(d, 1, 6, {'alto': 'L'}),
        _b('puntos', {'titulo': 'Arma el conjunto', 'items': []}), _b('galeria', {'columnas': 4, 'alto': 'S'}),
        _b('whatsapp', {'titulo': 'Avísame del próximo', 'texto': 'Escríbenos y te contamos el día que salga lo nuevo.', 'boton': 'Quiero enterarme', 'mensaje': 'Hola, ${d.nombre}. Avísenme cuando salga lo próximo.', 'fondo': 'acento'}), _b('redes', {'titulo': 'Síguenos', 'alineacion': 'centro'}, 12),
      ]), _nosotros(d)]);
  }),

  // Una orden de trabajo: qué, cuántos, para cuándo. El formulario es el centro.
  Plantilla('planilla', 'Planilla', 'Uniformes para empresas y colegios', (d) => Diseno(
    plantilla: 'planilla', menu: const MenuWeb(boton: 'Cotizar', accion: 'pagina:cotizar', forma: 'texto'),
    tema: const Tema(fondo: '#FFFFFF', suave: '#E8F0EC', texto: '#17271F', primario: '#1D6A45', acento: '#F3B61F', letraTitulos: 'Figtree', letraTexto: 'Figtree', esquinas: 8, tarjeta: 'marco', formaBoton: 'redondo', textoTarjeta: 'izquierda'),
    paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
      _b('foto_texto', {'titulo': 'Uniformes para todo tu equipo', 'texto': 'Polos, camisas y casacas con tu logo, en las tallas de cada persona.', 'boton': 'Pedir cotización', 'accion': 'pagina:cotizar', 'dibujo': 'camisa', 'fondo_foto': 'primario', 'talla': 'XL', 'alto': 'L', 'lado': 'derecha'}),
      _b('pasos', {'titulo': 'Del pedido a la entrega', 'items': [_paso('Cuéntanos qué necesitas', 'Prenda, cantidad y fecha.', 'lista'), _paso('Recibe tu cotización', 'Con telas y precios claros.', 'pago'), _paso('Apruebas la muestra', 'La ves y la tocas antes de seguir.', 'calidad'), _paso('Te entregamos', 'Separado por talla.', 'envio')], 'fondo': 'suave', 'relleno': 'M'}),
      _b('prendas', {'titulo': 'Modelos listos para tu logo', 'seleccion': 'nuevas', 'cantidad': 8, 'columnas': 4}),
      _b('tarjetas', {'titulo': 'Para cada sector', 'columnas': 4, 'alto': 'S', 'de_a_dos': true, 'items': [{'titulo': 'Colegios', 'dibujo': 'polera', 'fondo': 'acento', 'accion': 'pagina:cotizar'}, {'titulo': 'Restaurantes', 'dibujo': 'camisa', 'fondo': 'suave', 'accion': 'pagina:cotizar'}, {'titulo': 'Oficinas', 'dibujo': 'terno', 'fondo': 'primario', 'accion': 'pagina:cotizar'}, {'titulo': 'Obras y talleres', 'dibujo': 'casaca', 'fondo': 'acento', 'accion': 'pagina:cotizar'}]}),
      _b('marcas', {'titulo': 'Ya los usan', 'gris': true, 'alineacion': 'centro'}),
      _b('preguntas', {'titulo': 'Lo que siempre preguntan', 'items': [{'pregunta': '¿Desde cuántas prendas?', 'respuesta': 'Escribe aquí tu pedido mínimo.'}, {'pregunta': '¿Dan factura?', 'respuesta': d.personal ? 'Escribe aquí qué comprobante entregas.' : 'Sí, factura o boleta electrónica.'}, {'pregunta': '¿Bordan o estampan?', 'respuesta': 'Escribe aquí qué técnicas ofreces y cuál recomiendas.'}]}),
      _b('ubicacion', {'titulo': 'Ven a ver las telas', 'fondo': 'suave'}),
    ]), Pagina(id: 'cotizar', titulo: 'Cotizar', bloques: [
      _b('formulario', {'titulo': 'Pide tu cotización', 'talla': 'L', 'texto': 'Llénalo y se abre WhatsApp con todo escrito. Solo tienes que enviarlo.', 'boton': 'Enviar mi pedido', 'mensaje': 'Hola, ${d.nombre}. Quisiera cotizar uniformes:', 'fondo': 'suave', 'items': [_dato('Empresa o colegio', '', obligatorio: true), _dato('Prenda', 'Polo piqué, camisa, casaca'), _dato('Cantidad', 'Por ejemplo: 25', obligatorio: true), _dato('Para cuándo', 'Fecha aproximada'), _dato('Detalles', 'Color, bordado, tallas', largo: true)]}),
      _b('pasos', {'titulo': 'Ten a la mano', 'items': [_paso('Tu logo', 'En la mejor calidad que tengas.'), _paso('La lista de tallas', 'Una por persona.'), _paso('El color', 'Una foto ayuda.')]}),
    ]), _nosotros(d)]), grupos: const ['negocio']),

  // Menta y durazno, bordes de festón como un babero y el menú abajo, al alcance del pulgar.
  Plantilla('cuna', 'Cuna', 'Bebés y recién nacidos', (d) => Diseno(
    plantilla: 'cuna', encabezado: 'centrado', menu: const MenuWeb(lugar: 'abajo', celular: 'abajo', forma: 'pildora', logo: 56),
    tema: const Tema(fondo: '#FFFFFF', suave: '#E2F2EC', texto: '#24384A', primario: '#2C7A74', acento: '#FFC7B0', letraTitulos: 'Nunito', letraTexto: 'Nunito', esquinas: 24, tarjeta: 'limpia', foto: 'cuadrada', textoTarjeta: 'centro', formaBoton: 'pildora'),
    paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
      _b('portada', {'titulo': 'Lo primero que se va a poner', 'bajada': 'Algodón suave, broches fáciles y tallas por meses.', 'boton': 'Ver ropa de bebé', 'accion': 'publico:bebe', 'talla': 'XL', 'alto': 'L', 'fondo': 'acento', 'dibujo': 'mameluco', 'completo': true}),
      _b('separador', {'forma': 'festones', 'fondo': 'acento', 'voltear': true, 'completo': true, 'alto_px': 34}),
      _b('tarjetas', {'titulo': 'Por edad', 'columnas': 4, 'de_a_dos': true, 'alto': 'S', 'alineacion': 'centro', 'items': [{'titulo': 'Recién nacido', 'dibujo': 'mameluco', 'fondo': 'suave', 'accion': 'publico:bebe'}, {'titulo': '3 a 6 meses', 'dibujo': 'polo', 'fondo': 'acento', 'accion': 'publico:bebe'}, {'titulo': '6 a 12 meses', 'dibujo': 'polera', 'fondo': 'primario', 'accion': 'publico:bebe'}, {'titulo': 'Ya camina', 'dibujo': 'zapatilla', 'fondo': 'suave', 'accion': 'publico:ninos'}]}),
      _b('prendas', {'titulo': 'Recién doblado', 'seleccion': 'nuevas', 'cantidad': 8, 'columnas': 4, 'alineacion': 'centro'}),
      _b('foto_texto', {'titulo': 'Arma el regalo', 'texto': 'Dinos cuántos meses tiene y cuánto quieres gastar. Te proponemos un paquete armado.', 'boton': 'Armar un regalo', 'accion': 'whatsapp', 'dibujo': 'mameluco', 'fondo_foto': 'acento', 'alto': 'M', 'fondo': 'suave', 'relleno': 'L'}),
      _b('preguntas', {'titulo': 'Dudas de primerizos', 'items': [{'pregunta': '¿Qué talla compro?', 'respuesta': 'Guíate por el peso y la estatura más que por los meses. Si dudas, pide la más grande: crecen rápido.'}, {'pregunta': '¿Lo lavo antes de usar?', 'respuesta': 'Sí, con jabón neutro y sin suavizante.'}]}),
      _b('ventajas', {'items': _ventajas(d)}), _b('ubicacion', {'titulo': 'La tienda'}),
    ]), _nosotros(d)]), grupos: const ['familia']),

  // Perla y verde olivo del ramo. Todo lleva a una sola acción: reservar la prueba.
  Plantilla('velo', 'Velo', 'Novias, quinceañeras y fiesta', (d) {
    final v = _cat(d, ['novia', 'vestido']);
    return Diseno(plantilla: 'velo', encabezado: 'centrado', menu: const MenuWeb(forma: 'texto', logo: 64, boton: 'Reservar prueba', accion: 'pagina:cita', buscar: false),
      tema: const Tema(fondo: '#FFFFFF', suave: '#EDEFEB', texto: '#2B322C', primario: '#566B4F', acento: '#E2C8C6', letraTitulos: 'BodoniModa', letraTexto: 'Figtree', esquinas: 0, foto: 'larga', textoTarjeta: 'centro', pasar: 'foto', formaBoton: 'recto', ancho: 1140),
      paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
        _b('portada', {'titulo': 'El vestido que vas a recordar', 'bajada': 'Ven a probártelo con calma. Te esperamos con los que más te gusten.', 'boton': 'Reservar mi prueba', 'accion': 'pagina:cita', 'boton2': 'Ver vestidos', 'accion2': _ir(v), 'talla': 'XL', 'alto': 'XL', 'fondo': 'suave', 'dibujo': 'novia', 'completo': true}),
        _b('prendas', {'titulo': 'La colección', 'seleccion': v == null ? 'nuevas' : 'categoria:${v.id}', 'cantidad': 6, 'columnas': 3, 'alineacion': 'centro'}),
        _b('foto_texto', {'titulo': 'Se ajusta a ti', 'texto': 'Tomamos tus medidas, hacemos los arreglos y lo pruebas de nuevo antes de llevártelo.', 'dibujo': 'novia', 'fondo_foto': 'acento', 'alto': 'L', 'lado': 'derecha'}),
        _b('pasos', {'titulo': 'Cómo es la prueba', 'items': [_paso('Eliges tu fecha', 'Reserva por WhatsApp.', 'calendario'), _paso('Te probamos', 'Los vestidos que marcaste y otros que te sugerimos.', 'percha'), _paso('Ajustamos', 'Tomamos medidas ese mismo día.', 'medidas')], 'fondo': 'suave', 'relleno': 'L'}),
        _b('galeria', {'columnas': 3, 'alto': 'M'}), _b('testimonios', {'titulo': 'Lo contaron ellas', 'items': []}), _b('ubicacion', {'titulo': 'El salón'}),
      ]), Pagina(id: 'cita', titulo: 'Reservar prueba', bloques: [
        _b('formulario', {'titulo': 'Reserva tu prueba', 'talla': 'L', 'texto': 'Trae los zapatos que piensas usar: cambian el largo del vestido.', 'boton': 'Pedir mi fecha', 'mensaje': 'Hola, ${d.nombre}. Quisiera reservar una prueba:', 'fondo': 'suave', 'items': [_dato('Tu nombre', '', obligatorio: true), _dato('Fecha del evento', 'Día y mes', obligatorio: true), _dato('Qué día puedes venir', ''), _dato('Vestidos que te gustaron', 'Los nombres que viste en la web', largo: true)]}),
        _b('ubicacion', {'titulo': 'Cómo llegar'}),
      ]), _nosotros(d)]);
  }, grupos: const ['ocasion']),

  // Verde de feria y etiqueta de cartón: cada prenda es una sola.
  Plantilla('vuelta', 'Vuelta', 'Segunda mano y vintage', (d) => Diseno(
    plantilla: 'vuelta', anuncio: 'Una sola de cada una', menu: MenuWeb(lugar: 'izquierda', forma: 'caja', logo: 60, items: [_enlace('Todo', 'catalogo', 'percha'), _enlace('Ofertas', 'ofertas', 'oferta'), _enlace('Vende tu ropa', 'pagina:vende', 'reciclar'), _enlace('Nosotros', 'pagina:nosotros', 'corazon')]),
    tema: const Tema(fondo: '#FFFFFF', suave: '#E6EEDB', texto: '#22301A', primario: '#4C6B29', acento: '#EE8A3E', letraTitulos: 'ZillaSlab', letraTexto: 'Figtree', esquinas: 6, tarjeta: 'etiqueta', pasar: 'levantar'),
    paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
      _b('titulo', {'texto': 'Ropa con otra vuelta por dar', 'talla': 'XL', 'bajada': 'Revisada, lavada y lista. Si te gusta, no lo pienses mucho: hay una sola.', 'relleno': 'S'}),
      _b('prendas', {'seleccion': 'nuevas', 'cantidad': 12, 'columnas': 4, 'boton': 'Ver todo', 'accion': 'catalogo'}),
      _b('foto_texto', {'titulo': 'Trae lo que ya no usas', 'texto': 'Lo revisamos contigo y te decimos cuánto vale. Puedes cambiarlo por otra prenda de la tienda.', 'boton': 'Quiero vender', 'accion': 'pagina:vende', 'dibujo': 'casaca', 'fondo_foto': 'acento', 'alto': 'M', 'fondo': 'suave', 'relleno': 'M'}),
      _b('prendas', {'titulo': 'Últimas oportunidades', 'seleccion': 'ofertas', 'cantidad': 8, 'columnas': 4}),
      _b('preguntas', {'titulo': 'Bueno saberlo', 'items': [{'pregunta': '¿En qué estado está cada prenda?', 'respuesta': 'Lo escribimos en su ficha, con fotos de los detalles.'}, {'pregunta': '¿Puedo separarla?', 'respuesta': 'Escribe aquí si permites separar y por cuántos días.'}]}),
      _b('ubicacion', {'titulo': 'Ven a rebuscar'}),
    ]), Pagina(id: 'vende', titulo: 'Vende tu ropa', bloques: [
      _b('pasos', {'titulo': 'Así funciona', 'items': [_paso('Manda fotos', 'De frente, de atrás y de la etiqueta.', 'camara'), _paso('Te damos un precio', 'Por WhatsApp.', 'whatsapp'), _paso('La traes', 'Y te llevas tu pago o tu cambio.', 'bolsa')]}),
      _b('formulario', {'titulo': 'Cuéntanos qué tienes', 'fondo': 'suave', 'boton': 'Enviar y mandar fotos', 'mensaje': 'Hola, ${d.nombre}. Quiero vender mi ropa:', 'items': [_dato('Prenda y marca', 'Casaca de jean, talla M', obligatorio: true), _dato('Estado', 'Como nueva, con uso, con detalle'), _dato('Cuánto esperas', 'En soles')]}),
    ]), _nosotros(d)]), grupos: const ['ropa']),

  // Añil de tintorero, bordes en zigzag como un telar y letra con peso de madera.
  Plantilla('telar', 'Telar', 'Tejidos, alpaca y artesanía', (d) {
    final c = _cat(d, ['polera', 'casaca']);
    return Diseno(plantilla: 'telar', menu: const MenuWeb(forma: 'linea', logo: 56),
      tema: const Tema(fondo: '#FFFFFF', suave: '#ECE8F3', texto: '#241B33', primario: '#4A3A7C', acento: '#DDA233', letraTitulos: 'YoungSerif', letraTexto: 'Figtree', esquinas: 0, tarjeta: 'limpia', foto: 'alta', pasar: 'acercar'),
      paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
        _b('portada', {'titulo': 'Tejido con tiempo', 'bajada': 'Chompas, chales y ponchos. Cada uno dice quién lo hizo y con qué fibra.', 'boton': 'Ver ${c?.nombre.toLowerCase() ?? 'tejidos'}', 'accion': _ir(c), 'talla': 'XL', 'alto': 'L', 'fondo': 'primario', 'dibujo': 'polera', 'completo': true}),
        _b('separador', {'forma': 'zigzag', 'fondo': 'primario', 'voltear': true, 'completo': true, 'alto_px': 36}),
        _b('foto_texto', {'titulo': 'De la fibra a tus manos', 'texto': 'Escribe aquí de dónde viene la fibra, quién la hila y cuántos días toma cada pieza. **Es lo que hace que valga lo que cuesta.**', 'boton': 'Conócenos', 'accion': 'pagina:nosotros', 'dibujo': 'polera', 'fondo_foto': 'acento', 'alto': 'L'}),
        _b('prendas', {'titulo': 'Recién bajadas del telar', 'seleccion': 'nuevas', 'cantidad': 6, 'columnas': 3, 'boton': 'Ver todo', 'accion': 'catalogo'}),
        _b('cifras', {'items': []}), _b('separador', {'forma': 'zigzag', 'fondo': 'suave', 'completo': true, 'alto_px': 36}),
        _b('preguntas', {'titulo': 'Cómo cuidar tu tejido', 'fondo': 'suave', 'completo': true, 'relleno': 'M', 'items': [{'pregunta': '¿Se lava en máquina?', 'respuesta': 'No. A mano, con agua fría y jabón neutro, sin retorcer.'}, {'pregunta': '¿Cómo lo guardo?', 'respuesta': 'Doblado, nunca colgado, con una bolsita de lavanda o cedro.'}, {'pregunta': 'Le salieron motas', 'respuesta': 'Es normal los primeros usos. Quítalas con un peine para lana.'}]}),
        _b('ventajas', {'items': _ventajas(d)}), _b('ubicacion', {'titulo': 'El taller'}),
      ]), _nosotros(d)]);
  }, grupos: const ['ropa', 'accesorios']),

  // Rosa viejo y formas redondas. El menú a la derecha, donde cae la mano.
  Plantilla('seda', 'Seda', 'Pijamas, lencería y ropa de casa', (d) => Diseno(
    plantilla: 'seda', encabezado: 'centrado', menu: const MenuWeb(lugar: 'derecha', fondo: 'suave', forma: 'pildora', logo: 58),
    tema: const Tema(fondo: '#FFFFFF', suave: '#F6E6EB', texto: '#3B1F2A', primario: '#95385A', acento: '#CDB4E3', letraTitulos: 'JosefinSans', letraTexto: 'Figtree', esquinas: 20, foto: 'larga', textoTarjeta: 'centro', pasar: 'foto', formaBoton: 'pildora', estiloBoton: 'solido'),
    paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
      _b('banner', {'titulo': 'Para quedarse en casa', 'bajada': 'Pijamas y prendas suaves, hasta la talla que tú usas.', 'boton': 'Ver todo', 'accion': 'catalogo', 'fondo': 'primario', 'fondo2': 'acento', 'fondo_dir': 'esquina', 'alto': 'L', 'talla': 'XL', 'vertical': 'centro', 'dibujo': 'vestido', 'completo': true}),
      _b('pestanas', {'titulo': 'Elige con calma', 'items': _pestanas(d), 'cantidad': 6, 'columnas': 3, 'alineacion': 'centro'}),
      _b('foto_texto', {'titulo': 'Tu talla, con calma', 'texto': 'Escríbenos con tus medidas y te ayudamos a elegir. No hace falta mandar fotos.', 'boton': 'Preguntar mi talla', 'accion': 'whatsapp', 'dibujo': 'camisa', 'fondo_foto': 'suave', 'alto': 'M'}),
      _b('ventajas', {'items': _ventajas(d), 'fondo': 'suave', 'relleno': 'M'}),
      _b('preguntas', {'titulo': 'Antes de elegir', 'items': [{'pregunta': '¿Se puede cambiar?', 'respuesta': 'Escribe aquí tu regla para ropa interior y para pijamas.'}, {'pregunta': '¿Cómo la lavo?', 'respuesta': 'A mano o en una bolsa de lavado, con agua fría.'}]}),
      _b('ubicacion', {'titulo': 'Ven a verlas'}),
    ]), _nosotros(d)]), grupos: const ['ropa']),

  // Vitrina de galería: cada casillero de un color, con su pieza al centro.
  Plantilla('vitrina', 'Vitrina', 'Lentes, relojes, gorras y accesorios', (d) => Diseno(
    plantilla: 'vitrina', menu: const MenuWeb(forma: 'pildora', logo: 48),
    tema: const Tema(fondo: '#FFFFFF', suave: '#DFF1F3', texto: '#0F2B30', primario: '#0C7480', acento: '#FFB1C4', letraTitulos: 'Syne', letraTexto: 'Figtree', esquinas: 18, tarjeta: 'limpia', foto: 'cuadrada', pasar: 'levantar', formaBoton: 'pildora'),
    paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
      _b('banner', {'titulo': 'El detalle que cambia todo', 'bajada': 'Lentes, relojes, gorras y más.', 'boton': 'Ver todo', 'accion': 'catalogo', 'fondo': 'primario', 'alto': 'XL', 'talla': 'XL', 'vertical': 'centro', 'dibujo': 'lentes'}, 8),
      _b('banner', {'titulo': 'Relojes', 'boton': 'Ver', 'accion': _ir(_cat(d, ['reloj'])), 'fondo': 'acento', 'alto': 'XL', 'talla': 'M', 'dibujo': 'reloj'}, 4),
      _b('tarjetas', {'titulo': 'Casillero por casillero', 'columnas': 4, 'de_a_dos': true, 'alto': 'S', 'alineacion': 'centro', 'items': _accesos(d, 8, ['suave', 'acento', 'primario', 'suave', 'primario', 'acento'])}),
      _b('prendas', {'titulo': 'Recién puestos en vitrina', 'seleccion': 'nuevas', 'cantidad': 10, 'columnas': 5}),
      _b('foto_texto', {'titulo': '¿Es para regalo?', 'texto': 'Dinos para quién es y cuánto quieres gastar. Te proponemos tres opciones.', 'boton': 'Pedir un regalo', 'accion': 'whatsapp', 'dibujo': 'gorra', 'fondo_foto': 'acento', 'alto': 'M', 'lado': 'derecha'}),
      _b('ventajas', {'items': _ventajas(d), 'fondo': 'suave', 'relleno': 'M'}), _b('ubicacion', {'titulo': 'Dónde encontrarnos'}),
    ]), _nosotros(d)]), grupos: const ['accesorios']),

  // Lista de precios de almacén: compacta, con marcos y el pedido siempre a un toque.
  Plantilla('docena', 'Docena', 'Venta por mayor y por docena', (d) => Diseno(
    plantilla: 'docena', anuncio: 'Precio especial por docena', menu: const MenuWeb(lugar: 'izquierda', forma: 'texto', boton: 'Pedir por mayor', accion: 'pagina:mayor', logo: 54),
    tema: const Tema(fondo: '#FFFFFF', suave: '#EEF1F6', texto: '#1A2233', primario: '#B93412', acento: '#FFC52E', letraTitulos: 'Archivo', esquinas: 6, tarjeta: 'marco', foto: 'cuadrada', pasar: 'nada', botonTarjeta: 'Ver tallas y precio', estiloBoton: 'solido', ancho: 1400),
    paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
      _b('banner', {'titulo': 'Llena tu tienda desde aquí', 'bajada': 'Surtido por talla y color. Escríbenos y te pasamos la lista por docena.', 'boton': 'Pedir por mayor', 'accion': 'pagina:mayor', 'fondo': 'acento', 'alto': 'S', 'talla': 'L', 'vertical': 'centro'}, 8),
      _b('whatsapp', {'titulo': 'Lista de precios', 'talla': 'S', 'texto': 'Te la mandamos al WhatsApp.', 'boton': 'Pedir la lista', 'mensaje': 'Hola, ${d.nombre}. Me pueden enviar la lista de precios por mayor?', 'fondo': 'suave'}, 4),
      _b('categorias', {'estilo': 'botones'}), _b('prendas', {'titulo': 'Lo que más sale', 'seleccion': 'destacadas', 'cantidad': 10, 'columnas': 5}),
      _b('prendas', {'titulo': 'Todo el almacén', 'seleccion': 'nuevas', 'cantidad': 20, 'columnas': 5, 'boton': 'Ver todo', 'accion': 'catalogo'}),
      _b('ventajas', {'items': _ventajas(d), 'fondo': 'suave', 'relleno': 'S'}), _b('ubicacion', {'titulo': 'El almacén'}),
    ]), Pagina(id: 'mayor', titulo: 'Por mayor', bloques: [
      _b('formulario', {'titulo': 'Arma tu pedido por mayor', 'talla': 'L', 'texto': 'Llénalo y se abre WhatsApp con tu pedido escrito. Solo tienes que enviarlo.', 'boton': 'Enviar pedido', 'mensaje': 'Hola, ${d.nombre}. Pedido por mayor:', 'fondo': 'suave', 'items': [_dato('Qué prendas', 'Nombre o código', obligatorio: true, largo: true), _dato('Cuántas docenas', '', obligatorio: true), _dato('Tallas y colores', 'Surtido o detallado'), _dato('Ciudad de envío', '')]}),
      _b('pasos', {'titulo': 'Cómo trabajamos', 'items': [_paso('Separas', 'Con un adelanto.', 'pago'), _paso('Armamos', 'Surtido por talla.', 'lista'), _paso('Enviamos', 'Con tu comprobante.', 'envio')]}),
    ]), _nosotros(d)]), grupos: const ['negocio']),

  // Un solo lanzamiento: la fecha, la pieza y un aviso al entrar.
  Plantilla('capsula', 'Cápsula', 'Lanzamientos y colecciones cortas', (d) => Diseno(
    plantilla: 'capsula', encabezado: 'centrado', menu: const MenuWeb(lugar: 'oculto', celular: 'menu', logo: 50, buscar: false),
    tema: const Tema(fondo: '#F2F1FD', suave: '#DEDAFA', texto: '#1C1440', primario: '#5630D6', acento: '#FF7B4F', letraTitulos: 'Syne', letraTexto: 'Figtree', esquinas: 28, tarjeta: 'sombra', foto: 'alta', pasar: 'levantar', formaBoton: 'pildora', entrada: 'crecer'),
    paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
      _b('cuenta', {'titulo': 'La nueva colección sale en', 'talla': 'XL', 'bajada': 'Son pocas prendas y no se repiten.', 'final': 'Ya está disponible', 'boton': 'Avísame', 'accion': 'whatsapp', 'fondo': 'primario', 'fondo2': 'acento', 'fondo_dir': 'esquina', 'alineacion': 'centro', 'relleno': 'L', 'completo': true}),
      _venta(d, 0, 12, {'forma': 'lado', 'talla': 'L', 'alto': 'L'}),
      _b('prendas', {'titulo': 'Las piezas', 'seleccion': 'destacadas', 'cantidad': 6, 'columnas': 3, 'alineacion': 'centro'}),
      _b('video', {'alto': 'L', 'titulo': 'Cómo se hizo'}, 12), _b('galeria', {'columnas': 3, 'alto': 'M'}),
      _b('redes', {'titulo': 'Mira el detrás de cámaras', 'alineacion': 'centro', 'fondo': 'suave'}, 12),
      _b('ventana', {'titulo': 'Entérate primero', 'texto': 'Escríbenos y te avisamos por WhatsApp el día que salga.', 'boton': 'Avísame', 'accion': 'whatsapp', 'segundos': 8, 'cada': 'semana'}),
    ]), _nosotros(d)]), grupos: const ['ropa']),

  // Mar, espuma y letra a mano. Ondas entre cada parte y el menú abajo, como en una app.
  Plantilla('costa', 'Costa', 'Ropa de baño, playa y verano', (d) {
    final b = _cat(d, ['bano', 'short']);
    return Diseno(plantilla: 'costa', menu: const MenuWeb(lugar: 'abajo', celular: 'abajo', fondo: 'texto', forma: 'pildora', logo: 52),
      tema: const Tema(fondo: '#FFFFFF', suave: '#D9F0F2', texto: '#0C3142', primario: '#006C85', acento: '#FF8E63', letraTitulos: 'Caveat', letraTexto: 'Nunito', esquinas: 22, tarjeta: 'limpia', foto: 'alta', pasar: 'acercar', formaBoton: 'pildora'),
      paginas: [Pagina(id: 'inicio', titulo: 'Inicio', bloques: [
        _b('portada', {'titulo': 'Ya huele a verano', 'bajada': 'Ropa de baño, shorts y vestidos frescos para llevar en una sola mochila.', 'boton': 'Ver ${b?.nombre.toLowerCase() ?? 'todo'}', 'accion': _ir(b), 'talla': 'XL', 'alto': 'L', 'fondo': 'suave', 'dibujo': 'bano', 'completo': true}),
        _b('separador', {'forma': 'onda', 'fondo': 'suave', 'voltear': true, 'completo': true, 'alto_px': 80}),
        _b('prendas', {'titulo': 'Para la arena', 'seleccion': 'nuevas', 'cantidad': 8, 'columnas': 4}),
        _b('tarjetas', {'titulo': 'Qué llevar', 'columnas': 3, 'alto': 'M', 'estilo': 'encima', 'items': [{'titulo': 'Al agua', 'dibujo': 'bano', 'fondo': 'primario', 'accion': _ir(b)}, {'titulo': 'Al malecón', 'dibujo': 'vestido', 'fondo': 'acento', 'accion': 'catalogo'}, {'titulo': 'Al sol', 'dibujo': 'lentes', 'fondo': 'suave', 'accion': 'catalogo'}]}),
        _b('separador', {'forma': 'onda', 'fondo': 'primario', 'completo': true, 'alto_px': 80}),
        _b('whatsapp', {'titulo': '¿Viajas pronto?', 'talla': 'L', 'texto': 'Dinos qué día sales y vemos si te llega a tiempo.', 'boton': 'Preguntar', 'mensaje': 'Hola, ${d.nombre}. Viajo el día __ a __. ¿Me llega a tiempo?', 'fondo': 'primario', 'completo': true, 'alineacion': 'centro', 'relleno': 'L'}),
        _b('ventajas', {'items': _ventajas(d)}), _b('ubicacion', {'titulo': 'Dónde estamos', 'fondo': 'suave'}),
      ]), _nosotros(d)]);
  }, grupos: const ['deporte', 'ropa']),
];
