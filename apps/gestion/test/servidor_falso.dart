import 'dart:async';
import 'dart:typed_data';

import 'package:comun/comun.dart';
import 'package:gestion/servidor.dart';

/// Servidor en memoria: guarda lo que se le pide y responde con datos de una tienda de prueba.
class ServidorFalso implements Servidor {
  ServidorFalso({this.rol = 'dueno', this.plataforma = false, this.gestionLista = true, this.publicada = true, this.webLista = true, bool conPrendas = true}) {
    final variantes = <Mapa>[];
    void prenda(int n, String nombre, String silueta, String estado, double precio, double? oferta, List<(String, String)> colores, List<String> tallas) {
      final v = [for (final (i, c) in colores.indexed) for (final (j, t) in tallas.indexed) {'id': 'v$n-$i-$j', 'prenda_id': 'p$n', 'talla': t, 'talla_orden': j, 'color': c.$1, 'color_orden': i, 'color_hex': c.$2, 'sku': 'P$n-$i-$j', 'codigo_barras': i == 0 && j == 0 ? '775000000$n' : null, 'stock': (n + i + j * 2) % 5, 'activa': true}];
      variantes.addAll(v);
      tablas['prendas']!.add({'id': 'p$n', 'tienda_id': 't1', 'codigo': 'P00$n', 'nombre': nombre, 'silueta': silueta, 'categoria_id': 'c${n % 2 + 1}', 'publico': 'mujer', 'precio': precio, 'precio_oferta': oferta, 'costo': 20, 'web_estado': estado, 'destacada': n == 1, 'activa': true, 'ejemplo': n == 3, 'material': '100 % algodón', 'created_at': '2026-12-2${n}T15:00:00Z', 'variantes': v, 'prenda_fotos': <Mapa>[]});
    }
    if (conPrendas) {
      prenda(1, 'Jean recto de tiro alto con bolsillos', 'jean', 'publicada', 129.9, null, [('Índigo', '#2F4A73'), ('Negro', '#23262B')], ['26', '28', '30', '32', '34']);
      prenda(2, 'Polo pima', 'polo', 'pendiente', 49.9, 39.9, [('Blanco', '#F4F4F0')], ['S', 'M', 'L', 'XL']);
      prenda(3, 'Vestido camisero de lino lavado', 'vestido', 'oculta', 169.9, null, [('Terracota', '#B5583A')], ['S', 'M', 'L']);
    }
  }
  final String rol;
  final bool plataforma, publicada, webLista;
  bool gestionLista;
  String? _u;
  final llamadas = <(String, Mapa)>[];
  final _cambios = StreamController<bool>.broadcast();
  void Function(bool)? avisoPedido;

  /// Respuesta o error (ErrorServidor) preparados para una función.
  final respuestas = <String, Object?>{};

  /// Como si se cortara el internet.
  bool sinRed = false;
  void _red() { if (sinRed) throw ErrorServidor.sinRed(); }

  late final tablas = <String, List<Mapa>>{
    'plataforma_admins': [if (plataforma) {'user_id': 'u1'}],
    'miembros': [{'rol': rol, 'nombre': 'Rosa', 'tienda_id': 't1', 'user_id': 'u1', 'activo': true, 'correo': 'rosa@tienda.test', 'tiendas': {'id': 't1', 'nombre': 'Retama', 'slug': 'retama', 'activa': true}}, {'rol': 'vendedor', 'nombre': 'Lucía Fernández de la Cruz', 'tienda_id': 't1', 'user_id': 'u2', 'activo': false, 'correo': 'lucia.fernandez.delacruz@tienda.test'}],
    'tiendas': [{'id': 't1', 'nombre': 'Retama', 'slug': 'retama', 'ruc': '20131312955', 'razon_social': 'RETAMA S.A.C.', 'direccion': 'Jr. Gamarra 740', 'ubigeo': '150115', 'telefono': '987654321', 'correo': 'hola@retama.test', 'activa': true, 'sunat_entorno': 'beta', 'sunat_envio_automatico': true, 'afectacion_igv': '10', 'precio_bolsa': 0.1, 'alerta_stock': 2, 'vender_sin_stock': false, 'descuento_max_vendedor': 10, 'ubigeos': {'distrito': 'LA VICTORIA', 'provincia': 'LIMA', 'departamento': 'LIMA'}}],
    'tienda_web': [{'tienda_id': 't1', 'borrador': null, 'whatsapp': '987654321', 'mensajes': <String, dynamic>{}, 'yape': '987654321', 'recojo': true, 'contraentrega': false, 'zonas_envio': [{'nombre': 'Lima Metropolitana', 'costo': 10, 'plazo': '24 a 48 horas'}], 'mostrar_precios': true, 'horario': 'Lunes a sábado de 10 a 20 h'}],
    'categorias': [{'id': 'c1', 'nombre': 'Polos', 'silueta': 'polo', 'orden': 1}, {'id': 'c2', 'nombre': 'Pantalones', 'silueta': 'pantalon', 'orden': 2}],
    'prendas': [],
    'cajas': [{'id': 'k1', 'tienda_id': 't1', 'user_id': 'u1', 'abierta_at': '2026-12-28T14:00:00Z', 'monto_inicial': 100, 'cerrada_at': null}, {'id': 'k0', 'tienda_id': 't1', 'user_id': 'u2', 'abierta_at': '2026-12-27T14:00:00Z', 'monto_inicial': 50, 'cerrada_at': '2026-12-28T01:00:00Z', 'esperado': 480.5, 'contado': 470.5}],
    'caja_movimientos': [{'id': 1, 'caja_id': 'k1', 'tipo': 'venta', 'medio': 'efectivo', 'monto': 129.9, 'concepto': 'Venta B001-12', 'created_at': '2026-12-28T15:00:00Z'}, {'id': 2, 'caja_id': 'k1', 'tipo': 'egreso', 'medio': 'efectivo', 'monto': -20, 'concepto': 'Pago de movilidad', 'created_at': '2026-12-28T16:00:00Z'}],
    'comprobantes': [
      {'id': 'f1', 'tienda_id': 't1', 'entorno': 'beta', 'tipo': '03', 'serie': 'B001', 'numero': 12, 'estado': 'aceptado', 'fecha_emision': '2026-12-28', 'created_at': '2026-12-28T15:00:00Z', 'cliente_tipo_doc': '1', 'cliente_num_doc': '45678912', 'cliente_nombre': 'QUISPE MAMANI LUCIA ESPERANZA', 'total': 129.9, 'total_gravado': 110.08, 'total_igv': 19.82, 'acreditado': 0, 'token': 'tok1', 'xml_path': 'x', 'cdr_path': 'x',
        'comprobante_items': [{'id': 'i1', 'orden': 1, 'variante_id': 'v1-0-0', 'descripcion': 'Jean recto de tiro alto con bolsillos talla 26 índigo', 'cantidad': 1, 'precio': 129.9, 'descuento': 0, 'total': 129.9, 'icbper': 0, 'icbper_cantidad': 0, 'devuelto': 0, 'devuelto_monto': 0}], 'comprobante_pagos': [{'medio': 'yape', 'monto': 129.9, 'referencia': '123456'}]},
      {'id': 'f2', 'tienda_id': 't1', 'entorno': 'beta', 'tipo': '01', 'serie': 'F001', 'numero': 3, 'estado': 'rechazado', 'sunat_codigo': '2017', 'sunat_descripcion': 'El número de documento del receptor no es válido', 'fecha_emision': '2026-12-28', 'created_at': '2026-12-28T16:00:00Z', 'cliente_tipo_doc': '6', 'cliente_num_doc': '20100130204', 'cliente_nombre': 'IMPORTACIONES Y EXPORTACIONES TEXTILES DEL SUR SOCIEDAD ANONIMA CERRADA', 'total': 1249.5, 'acreditado': 0, 'token': 'tok2', 'comprobante_items': <Mapa>[], 'comprobante_pagos': <Mapa>[]},
    ],
    'clientes': [{'id': 'cl1', 'tienda_id': 't1', 'tipo_doc': '1', 'num_doc': '45678912', 'nombre': 'QUISPE MAMANI LUCIA ESPERANZA', 'telefono': '987654321', 'correo': 'lucia@correo.test', 'tallas': 'Polo M, pantalón 30'}],
    'pedidos': [
      {'id': 'o1', 'tienda_id': 't1', 'numero': 24, 'token': 'ped1', 'estado': 'nuevo', 'nombre': 'Lucía Quispe Mamani', 'telefono': '987654321', 'correo': 'lucia@correo.test', 'tipo_doc': '1', 'num_doc': '45678912', 'entrega': 'envio', 'zona': 'Lima Metropolitana', 'direccion': 'Av. Los Constructores 1234, departamento 502', 'distrito': 'La Molina', 'referencia': 'Frente al parque', 'metodo_pago': 'yape', 'operacion': '00123456', 'subtotal': 129.9, 'descuento': 12.99, 'cupon': 'HOLA10', 'costo_envio': 10, 'total': 126.91, 'created_at': '2026-12-28T15:00:00Z', 'pedido_items': [{'descripcion': 'Jean recto de tiro alto con bolsillos', 'talla': '26', 'color': 'Índigo', 'cantidad': 1, 'total': 116.91}]},
      {'id': 'o2', 'tienda_id': 't1', 'numero': 23, 'token': 'ped2', 'estado': 'preparando', 'nombre': 'José', 'telefono': '912345678', 'tipo_doc': '0', 'num_doc': '-', 'entrega': 'recojo', 'metodo_pago': 'contraentrega', 'subtotal': 39.9, 'descuento': 0, 'costo_envio': 0, 'total': 39.9, 'comprobante_id': 'f1', 'created_at': '2026-12-27T15:00:00Z', 'pedido_items': [{'descripcion': 'Polo pima', 'talla': 'M', 'color': 'Blanco', 'cantidad': 1, 'total': 39.9}]},
    ],
    'cupones': [{'id': 'q1', 'codigo': 'VERANO15', 'porcentaje': 15, 'minimo': 100, 'vence': '2027-01-31', 'activo': true, 'usos': 4, 'created_at': '2026-12-01T00:00:00Z'}],
    'reclamos': [{'id': 'r1', 'numero': 1, 'anio': 2026, 'token': 'rec1', 'tipo': 'reclamo', 'nombre': 'Ana Torres', 'tipo_doc': '1', 'num_doc': '40404040', 'direccion': 'Jr. Uno 123', 'telefono': '999888777', 'correo': 'ana@correo.test', 'bien': 'producto', 'bien_detalle': 'Polo pima talla M', 'monto': 49.9, 'detalle': 'Llegó con una mancha.', 'pedido': 'Cambio de prenda', 'vence': '2027-01-20', 'created_at': '2026-12-28T10:00:00Z'}],
    'ingresos': [{'id': 'g1', 'proveedor': 'Textil Gamarra', 'documento': 'F001-88', 'unidades': 40, 'total': 800, 'created_at': '2026-12-20T15:00:00Z'}],
    'movimientos_stock': [{'id': 9, 'variante_id': 'v1-0-0', 'tipo': 'venta', 'cantidad': -1, 'saldo': 3, 'detalle': 'B001-12', 'created_at': '2026-12-28T15:00:00Z'}],
    'series': [for (final (i, x) in const [('01', null, 'F001'), ('03', null, 'B001'), ('07', '01', 'FC01'), ('07', '03', 'BC01'), ('NV', null, 'NV01')].indexed) {'id': 's$i', 'entorno': 'beta', 'tipo': x.$1, 'afecta': x.$2, 'serie': x.$3, 'correlativo': i * 4}],
    'sunat_credenciales': [{'cert_titular': 'RETAMA S.A.C.', 'cert_ruc': '20131312955', 'cert_vence': '2027-01-15', 'sol_usuario': 'FACTURA1'}],
    'locales': [{'id': 'l1', 'tienda_id': 't1', 'nombre': 'Principal', 'principal': true, 'activo': true, 'codigo_sunat': '0000', 'direccion': 'Jr. Gamarra 740'}], 'avisos_envio': [], 'separaciones': [], 'traslados': [], 'rastreos': [], 'guias': [], 'creditos': [], 'gastos': [], 'cambios': [], 'promociones': [], 'guias_medidas': [], 'avisos': [], 'telefonos_pago': [], 'pagos_recibidos': [], 'pasarelas': [],
    'sunat_lotes': [], 'vales': [{'codigo': 'VABC1234', 'saldo': 30, 'monto': 50}], 'ubigeos': [{'codigo': '150115', 'distrito': 'LA VICTORIA', 'provincia': 'LIMA', 'departamento': 'LIMA'}],
  };

  Mapa get marcha => {
    'gestion': [{'clave': 'datos', 'hecho': true}, {'clave': 'prendas', 'hecho': gestionLista}, {'clave': 'stock', 'hecho': gestionLista}],
    'web': [{'clave': 'plantilla', 'hecho': tablas['tienda_web']!.first['borrador'] != null}, {'clave': 'autorizar', 'hecho': true}, {'clave': 'whatsapp', 'hecho': webLista}, {'clave': 'entrega', 'hecho': true}],
    'gestion_lista': gestionLista, 'web_lista': gestionLista && webLista && tablas['tienda_web']!.first['borrador'] != null, 'en_linea': publicada, 'publicada_at': publicada ? '2026-12-20T00:00:00Z' : null, 'cambios_sin_publicar': true, 'opcional': {'certificado': true, 'produccion': false},
  };

  @override
  String? get usuario => _u;
  @override
  String? get correo => _u == null ? null : 'rosa@tienda.test';
  @override
  Stream<bool> get cambios => _cambios.stream;
  @override
  Future<void> entrar(String correo, String clave) async {
    if (clave != 'correcta-1') throw ErrorServidor('El correo o la contraseña no coinciden.');
    _u = 'u1';
  }
  @override
  Future<void> salir() async { _u = null; _cambios.add(false); }
  @override
  Future<void> cambiarMiClave(String nueva) async => llamadas.add(('cambiarMiClave', {'nueva': nueva}));

  @override
  Future<Object?> rpc(String funcion, [Mapa datos = const {}]) async {
    _red();
    llamadas.add((funcion, datos));
    if (respuestas.containsKey(funcion)) { final r = respuestas[funcion]; if (r is ErrorServidor) throw r; return r; }
    return switch (funcion) {
      'puesta_en_marcha' || 'publicar_web' => marcha,
      'resumen_hoy' => {'hoy': 1249.5, 'ventas_hoy': 7, 'ayer': 980, 'dias': [for (var i = 0; i < 14; i++) {'dia': '2026-12-${15 + i}', 'total': i * 90.0}], 'pedidos_nuevos': 1, 'pedidos_curso': 2, 'por_autorizar': 1, 'sunat': {'por_enviar': 1, 'rechazados': 1, 'con_error': 0}, 'reclamos': 1, 'curvas_rotas': [{'id': 'p1', 'nombre': 'Jean recto de tiro alto con bolsillos', 'color': 'Índigo', 'color_hex': '#2F4A73', 'silueta': 'jean', 'vendidas': 8, 'tallas': [{'talla': '26', 'stock': 0}, {'talla': '28', 'stock': 3}]}]},
      'reporte' => {'ventas': 12495.5, 'ventas_antes': 9800, 'comprobantes': 84, 'comprobantes_antes': 70, 'igv': 1906.1, 'devoluciones': 129.9, 'unidades': 133, 'costo': 5200, 'sin_igv': 10589.4, 'por_dia': [for (var i = 1; i < 29; i++) {'dia': '2026-12-${'$i'.padLeft(2, '0')}', 'total': (i % 6) * 130.0}], 'por_medio': [{'nombre': 'yape', 'total': 7000}, {'nombre': 'efectivo', 'total': 5495.5}], 'por_prenda': [{'nombre': 'Jean recto de tiro alto con bolsillos', 'unidades': 40, 'total': 5196, 'costo': 2480}], 'por_talla': [{'nombre': 'M', 'unidades': 50}, {'nombre': 'XL', 'unidades': 12}], 'por_color': [{'nombre': 'Índigo', 'unidades': 40}], 'por_categoria': [{'nombre': 'Pantalones', 'total': 5196}], 'por_vendedor': [{'nombre': 'Rosa', 'total': 12495.5, 'ventas': 84}]},
      'estadisticas_web' => {'visitas': 420, 'vieron': 210, 'bolsa': 38, 'whatsapp': 12, 'pedidos': 9, 'pagados': 6, 'vendido': 812.4, 'por_dia': [for (var i = 1; i < 29; i++) {'dia': '2026-12-${'$i'.padLeft(2, '0')}', 'total': i * 2}], 'origenes': [{'nombre': 'instagram', 'total': 260}, {'nombre': 'directo', 'total': 160}], 'prendas': [{'nombre': 'Jean recto índigo', 'vistas': 120, 'pedidas': 4}, {'nombre': 'Polo pima', 'vistas': 90, 'pedidas': 0}]},
      'plataforma_tiendas' => [{'id': 't1', 'nombre': 'Retama', 'slug': 'retama', 'ruc': '20131312955', 'activa': true, 'contrato_hasta': '2027-01-05', 'contacto': 'Rosa, 987654321', 'entorno': 'beta', 'en_linea': false, 'dominio': null, 'prendas': 3, 'ventas_30d': 7, 'marcha': marcha, 'equipo': [{'user_id': 'u1', 'nombre': 'Rosa', 'correo': 'rosa@tienda.test', 'rol': 'dueno', 'activo': true}]}],
      'vender' || 'cobrar_pedido' => {...tablas['comprobantes']!.first, 'estado': 'emitido', 'cliente_id': null},
      _ => null,
    };
  }

  @override
  Future<List<Mapa>> leer(String tabla, {String campos = '*', Map<String, Object?> iguales = const {}, List<(String, String, Object?)> filtros = const [], String? o, String? orden, bool desc = false, int? limite, int desde = 0}) async => [
    for (final f in tablas[tabla]!) if (iguales.entries.every((e) => !f.containsKey(e.key) && e.value != null || f[e.key] == e.value)) f,
  ];
  @override
  Future<Mapa> insertar(String tabla, Mapa fila) async {
    _red(); llamadas.add(('insertar $tabla', fila)); final f = {'id': 'n${llamadas.length}', ...fila}; tablas[tabla]!.add(f); return f; }
  @override
  Future<void> actualizar(String tabla, Mapa cambios, Map<String, Object> donde) async {
    llamadas.add(('actualizar $tabla', cambios));
    if (respuestas['actualizar $tabla'] is ErrorServidor) throw respuestas['actualizar $tabla']! as ErrorServidor;
    for (final f in tablas[tabla]!.where((f) => donde.entries.every((e) => f[e.key] == e.value))) { f.addAll(cambios); }
  }
  @override
  Future<void> borrar(String tabla, Map<String, Object> donde) async { llamadas.add(('borrar $tabla', donde)); tablas[tabla]!.removeWhere((f) => donde.entries.every((e) => f[e.key] == e.value)); }
  @override
  Future<Mapa> funcion(String nombre, Mapa cuerpo) async {
    llamadas.add((nombre, cuerpo));
    return Mapa.from(respuestas[nombre] as Map? ?? switch (nombre) { 'consulta-documento' => {'fuente': 'sunat', 'nombre': 'SUPERINTENDENCIA NACIONAL', 'direccion': 'Av. Garcilaso 1472, LA VICTORIA, LIMA, LIMA', 'calle': 'Av. Garcilaso 1472', 'ubigeo': '150115', 'estado': 'ACTIVO', 'condicion': 'HABIDO'}, 'sunat' => {'estado': 'aceptado'}, _ => <String, dynamic>{} });
  }
  @override
  Future<void> subir(String ruta, Uint8List bytes, String tipo) async => llamadas.add(('subir', {'ruta': ruta}));
  @override
  Future<void> borrarArchivos(List<String> rutas, {bool videos = false}) async => llamadas.add(('borrarArchivos', {'rutas': rutas}));
  @override
  Future<List<String>> archivos(String carpeta, {bool videos = false}) async => [];
  @override
  void Function() escucharPedidos(String tienda, void Function(bool nuevo) alCambiar) { avisoPedido = alCambiar; return () => avisoPedido = null; }
}
