/// Diseño de boletas, facturas y tickets: plantillas, logo, colores, letras y textos, con la vista previa del PDF de verdad.
library;

import 'dart:async';
import 'dart:convert';

import 'package:comun/comprobante_pdf.dart';
import 'package:comun/comun.dart';
import 'package:comun/descarga.dart';
import 'package:comun/visor_pdf.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/comunes.dart';
import '../piezas/emision.dart';
import '../piezas/imagenes.dart';
import '../sesion.dart';
import '../tema.dart';
import 'constructor_estilo.dart' show leerLogo;
import 'constructor_panel.dart' show Barrita, CampoVivo, ColorDesplegable;

/// Un comprobante de ejemplo con los datos de la tienda, para ver el diseño.
Mapa muestraCpe(Sesion s, String tipo) {
  final t = s.tienda!, u = t['ubigeos'] as Map? ?? const {}, l = s.prendas.where((p) => p.precioFinal > 0 && p.variantes.isNotEmpty).take(3).toList();
  final items = l.isNotEmpty ? [for (final (i, p) in l.indexed) (n: i == 0 ? 2 : 1, d: '${p.nombre}, talla ${p.variantes.first.talla} ${p.variantes.first.color.toLowerCase()}', p: p.precioFinal, c: p.variantes.first.sku)]
      : [(n: 2, d: 'Polo de algodón pima, talla M blanco', p: 49.9, c: 'POL-BLA-M'), (n: 1, d: 'Jean recto, talla 30 índigo', p: 129.9, c: 'JEA-IND-30')];
  final total = redondear(items.fold(0.0, (a, x) => a + x.n * x.p)), base = redondear(total / 1.18), fac = tipo == '01', nv = tipo == 'NV';
  return {
    'comprobante': {'tipo': tipo, 'serie': fac ? 'F001' : (nv ? 'NV01' : 'B001'), 'numero': 128, 'entorno': 'produccion', 'estado': 'aceptado', 'fecha_emision': fechaIso(hoyLima()), 'hora_emision': '11:42:00', 'total': total, 'total_igv': redondear(total - base), 'total_gravado': base,
      'cliente_tipo_doc': fac ? '6' : '1', 'cliente_num_doc': fac ? '20123456786' : '12345678', 'cliente_nombre': fac ? 'EMPRESA DE EJEMPLO S.A.C.' : 'CLIENTE DE EJEMPLO', if (fac) 'cliente_direccion': 'Av. Ejemplo 123, Lima', 'hash': 'EjemploDeResumen='},
    'items': [for (final x in items) {'cantidad': x.n, 'descripcion': x.d, 'codigo': x.c, 'precio': x.p, 'descuento': 0, 'total': redondear(x.n * x.p), 'icbper': 0}],
    'pagos': [{'medio': 'yape', 'monto': total}],
    'emisor': conWeb(s, {'nombre': t['nombre'], 'razon_social': t['razon_social'] ?? t['nombre'], 'ruc': t['ruc'], 'direccion': t['direccion'], 'distrito': u['distrito'], 'provincia': u['provincia'], 'departamento': u['departamento'], 'telefono': t['telefono'], 'correo': t['correo'],
      'pie': t['pie_comprobante'], 'instagram': s.web['instagram'], 'facebook': s.web['facebook'], 'tiktok': s.web['tiktok']}),
  };
}

class PantallaImpresos extends StatefulWidget {
  const PantallaImpresos({super.key});
  @override
  State<PantallaImpresos> createState() => _PantallaImpresosState();
}

class _PantallaImpresosState extends State<PantallaImpresos> {
  late final Sesion s = Alcance.leer(context);
  late Impresion i = Impresion.de(s.tienda!['impresion']);
  late String pie = '${s.tienda!['pie_comprobante'] ?? ''}', guardado = _firma();
  late String tipo = s.tienda!['ruc'] == null ? 'NV' : '03';
  bool ticket = false;
  Uint8List? logo;
  String? rutaLogo;
  ColoresLogo? colores;
  String ver = 'plantillas';

  String _firma() => jsonEncode([i.m, pie]);
  bool get cambio => _firma() != guardado;

  @override
  void initState() { super.initState(); _leerLogo(); }

  Future<void> _leerLogo() async {
    final r = i.logo ?? s.web['logo_path'] as String?;
    if (r == rutaLogo) return;
    rutaLogo = r;
    final b = r == null ? null : await bajarLogo(r), c = r == null ? null : await leerLogo(r);
    if (mounted && r == rutaLogo) setState(() { logo = b; colores = c != null && c.hay ? c : null; });
  }

  void poner(Mapa c) { setState(() => i = i.con(c)); if (c.containsKey('logo')) _leerLogo(); }

  Mapa get muestra { final m = muestraCpe(s, tipo); (m['emisor'] as Map)['pie'] = pie; return m; }

  Future<void> _guardar() async {
    await s.guardarTienda({'impresion': i.aMapa(), 'pie_comprobante': pie.trim().isEmpty ? null : pie.trim()});
    if (!mounted) return;
    setState(() => guardado = _firma());
    avisar(context, 'Diseño guardado. Tus comprobantes salen así desde ahora, también los que ya emitiste.');
  }

  @override
  Widget build(BuildContext context) {
    final listo = s.tienda!.containsKey('impresion');
    return Pantalla(titulo: 'Diseño de comprobantes', nota: 'Boletas, facturas, notas y tickets.', ancho: 1240, acciones: [
      if (cambio) TextButton(onPressed: () => setState(() { final g = jsonDecode(guardado) as List; i = Impresion.de(g[0]); pie = '${g[1]}'; _leerLogo(); }), child: const Text('Descartar')),
      BotonEspera('Guardar diseño', alTocar: cambio && listo ? _guardar : null),
    ], hijos: [
      if (!listo) const Padding(padding: EdgeInsets.only(bottom: 14), child: Aviso('El servidor todavía no tiene esta mejora. Puedes mirar los diseños, pero no guardarlos.')),
      LayoutBuilder(builder: (_, m) {
        final junto = m.maxWidth >= 900, vista = _vista(junto ? 640 : 420), controles = _controles();
        return junto ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: vista), const SizedBox(width: 22), SizedBox(width: 400, child: controles)]) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [vista, const SizedBox(height: 18), controles]);
      }),
    ]);
  }

  // ---------- Vista previa ----------
  Widget _vista(double alto) => Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Wrap(spacing: 18, runSpacing: 10, alignment: WrapAlignment.spaceBetween, children: [
      Opciones(ticket, {false: 'Hoja ${i.hoja}', true: 'Ticket ${i.rollo} mm'}, (v) => setState(() => ticket = v)),
      Opciones(tipo, {if (s.tienda!['ruc'] != null) ...const {'03': 'Boleta', '01': 'Factura'}, 'NV': 'Nota de venta'}, (v) => setState(() => tipo = v)),
    ]), const SizedBox(height: 14),
    Container(constraints: BoxConstraints(minHeight: alto), decoration: BoxDecoration(color: const Color(0xFFDDE4DF), borderRadius: BorderRadius.circular(8)), padding: const EdgeInsets.all(16), alignment: Alignment.topCenter,
      child: ConstrainedBox(constraints: BoxConstraints(maxWidth: ticket ? (i.rollo == 58 ? 260 : 340) : 620), child: VistaCpe(muestra, i, ticket: ticket, logo: logo, nitidez: ticket ? 620 : 1240))),
    const SizedBox(height: 12),
    Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      BotonEspera('Imprimir una prueba', tenue: true, icono: Icons.print_outlined, alTocar: () async => imprimirPdf(await comprobantePdf(muestra, ticket: ticket, diseno: i, logo: logo, letras: await LetrasPdf.cargar(i, rootBundle.load)))),
      const Text('Es un ejemplo: no se emite nada.', style: TextStyle(color: Tinte.tenue, fontSize: 14)),
    ]),
  ]));

  // ---------- Controles ----------
  Widget _controles() {
    Widget t(String x, [double arriba = 18]) => Padding(padding: EdgeInsets.only(top: arriba, bottom: 8), child: Text(x, style: const TextStyle(fontWeight: FontWeight.w600)));
    Widget op(String k, String v, Map<String, String> m) => Opciones(v, m, (x) => poner({k: x}));
    Widget si(String n, String k, bool v) => Interruptor(n, v, (x) => poner({k: x}));
    return Hoja(hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Opciones(ver, const {'plantillas': 'Plantillas', 'marca': 'Logo y color', 'hoja': 'Hoja', 'ticket': 'Ticket', 'textos': 'Textos'}, (v) => setState(() { ver = v; if (v == 'hoja') ticket = false; if (v == 'ticket') ticket = true; })), const SizedBox(height: 16),
      ...switch (ver) {
        'marca' => [
          Row(children: [
            Container(width: 130, height: 76, padding: const EdgeInsets.all(8), decoration: BoxDecoration(border: Border.all(color: Tinte.linea), borderRadius: BorderRadius.circular(8)), child: rutaLogo == null ? const Center(child: Text('Sin logo', style: TextStyle(color: Tinte.tenue))) : Image.network(Archivos.url(rutaLogo!), fit: BoxFit.contain, semanticLabel: 'Logo para imprimir')), const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              OutlinedButton(onPressed: () async { final r = await elegirImagenes(context); if (r != null) poner({'logo': r.first, 'con_logo': true}); }, child: Text(rutaLogo == null ? 'Subir logo' : 'Usar otro logo')),
              if (i.logo != null) TextButton(onPressed: () => poner({'logo': null}), child: const Text('Volver al de la web')),
            ])),
          ]),
          const Padding(padding: EdgeInsets.only(top: 8), child: Text('Las impresoras de tickets son de un solo color: un logo negro sobre fondo blanco sale más nítido.', style: TextStyle(color: Tinte.tenue, fontSize: 14))),
          if (rutaLogo != null && logo == null && rutaLogo!.endsWith('.webp')) const Padding(padding: EdgeInsets.only(top: 8), child: Aviso('Este logo no se puede imprimir por su formato. Súbelo en PNG o JPG.')),
          si('Mostrar el logo', 'con_logo', i.conLogo),
          if (i.conLogo) ...[Barrita('Tamaño en la hoja', i.altoLogo, 30, 110, (v) => poner({'alto_logo': v.round()})), Barrita('Tamaño en el ticket', i.logoTicket, 24, 110, (v) => poner({'logo_ticket': v.round()})), si('También como marca de agua', 'marca_agua', i.marcaAgua)],
          t('Color'),
          if (colores != null) ...[Wrap(spacing: 8, children: [for (final h in colores!.colores) Tooltip(message: 'Color de tu logo', child: Semantics(button: true, label: 'Usar $h de tu logo', child: InkWell(customBorder: const CircleBorder(), onTap: () => poner({'color': h}), child: Muestra(h, t: 34, elegida: i.color == h))))]), const SizedBox(height: 8)],
          ColorDesplegable('Color del diseño', i.color, (h) => poner({'color': h})),
          t('Letra'), Elegir('Textos', i.letra, Impresion.letrasTexto, (v) => poner({'letra': v})), const SizedBox(height: 12), Elegir('Nombre y títulos', i.titular, Impresion.letrasTitular, (v) => poner({'titular': v})),
        ],
        'hoja' => [
          t('Tamaño del papel', 0), op('hoja', i.hoja, Impresion.hojas), t('Cabecera'), op('cabeza', i.cabeza, Impresion.cabezas),
          if (!const ['banda', 'columna', 'linea'].contains(i.cabeza)) ...[t('Recuadro del RUC y número'), op('recuadro', i.recuadro, Impresion.recuadros)],
          t('Lista de prendas'), op('tabla', i.tabla, Impresion.tablas), t('Total'), op('total', i.total, Impresion.totales), const SizedBox(height: 14),
          Barrita('Esquinas redondeadas', i.esquinas, 0, 18, (v) => poner({'esquinas': v.round()})), si('Mostrar el código de cada prenda', 'codigo', i.codigo),
        ],
        'ticket' => [
          t('Ancho del rollo', 0), Opciones(i.rollo, const {80: '80 mm', 58: '58 mm'}, (v) => poner({'rollo': v})), t('Cabecera'), op('cabeza_ticket', i.cabezaTicket, Impresion.cabezasTicket),
          t('Separadores'), op('raya', i.raya, Impresion.rayas), t('Tamaño de la letra'), op('tamano', i.tamano, Impresion.tamanos), const SizedBox(height: 8),
          Interruptor('Usar mi color en el ticket', i.colorTicket, (v) => poner({'color_ticket': v}), nota: 'Solo si tu impresora imprime en colores o lo mandas en PDF'),
        ],
        'textos' => [
          CampoVivo(clave: 'saludo', etiqueta: 'Mensaje de arriba', valor: i.saludo, ayuda: 'Por ejemplo: ¡Gracias por elegirnos!', alCambiar: (v) => poner({'saludo': _corto(v, 160)})), const SizedBox(height: 12),
          CampoVivo(clave: 'condiciones', etiqueta: 'Cambios y condiciones', valor: i.condiciones, lineas: 4, alCambiar: (v) => poner({'condiciones': _corto(v, 700)})), const SizedBox(height: 12),
          CampoVivo(clave: 'pie', etiqueta: 'Texto del pie', valor: pie, lineas: 2, alCambiar: (v) => setState(() => pie = _corto(v, 300))),
          t('Qué datos mostrar'),
          si('Nombre de la tienda junto al logo', 'nombre', i.nombre), si('Teléfono', 'telefono', i.telefono), si('Correo', 'correo', i.correo), si('Dirección de tu web', 'web', i.web), si('Redes', 'redes', i.redes), si('Con qué pagó el cliente', 'cobro', i.cobro),
        ],
        _ => [
          const Text('Toca una para verla. Tu logo, tus textos y tu papel no cambian.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
          Campos([for (final p in plantillasCpe) _Plantilla(p, elegida: i.plantilla == p.$1, dibujo: () { final d = conPlantillaCpe(i, p.$1); return VistaCpe(muestra, d, ticket: ticket, logo: logo, nitidez: 420, chica: true); }(), alTocar: () => setState(() => i = conPlantillaCpe(i, p.$1)))], minimo: 150, separa: 14),
        ],
      },
      const SizedBox(height: 18),
      const Aviso('RUC, razón social, dirección, número, fecha, cliente, detalle, impuestos, total en letras, código QR y leyenda salen siempre: SUNAT los exige.', clase: 'info', icono: Icons.verified_outlined),
    ]));
  }

  String _corto(String v, int n) => v.length > n ? v.substring(0, n) : v;
}

class _Plantilla extends StatelessWidget {
  const _Plantilla(this.p, {required this.elegida, required this.dibujo, required this.alTocar});
  final (String, String, String, Mapa) p;
  final bool elegida;
  final Widget dibujo;
  final VoidCallback alTocar;
  @override
  Widget build(BuildContext context) => Semantics(button: true, selected: elegida, label: 'Diseño ${p.$2}', child: InkWell(onTap: alTocar, borderRadius: BorderRadius.circular(8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Container(height: 190, width: double.infinity, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: elegida ? Tinte.cochinilla : Tinte.linea, width: elegida ? 3 : 1)), child: AlVerse(espera: const SizedBox.expand(), construir: (_) => ExcludeSemantics(child: dibujo))),
    const SizedBox(height: 6), Text(p.$2, style: titular(15)), Text(p.$3, style: const TextStyle(fontSize: 13, height: 1.3, color: Tinte.tenue)), const SizedBox(height: 6),
  ])));
}

/// El PDF de verdad, dibujado como imagen. Mientras se arma el siguiente se queda el anterior, para que no parpadee.
class VistaCpe extends StatefulWidget {
  const VistaCpe(this.datos, this.diseno, {super.key, required this.ticket, this.logo, this.nitidez = 900, this.chica = false});
  final Mapa datos;
  final Impresion diseno;
  final bool ticket, chica;
  final Uint8List? logo;
  final int nitidez;
  @override
  State<VistaCpe> createState() => _VistaCpeState();
}

class _VistaCpeState extends State<VistaCpe> {
  /// De a uno: quince a la vez trabarían la pantalla.
  static Future<void> _fila = Future.value();
  static final _hechas = <String, Uint8List>{};
  Uint8List? imagen;
  String? firma, error;
  Timer? espera;

  String _firma() => '${widget.ticket}${widget.nitidez}${identityHashCode(widget.logo)}${jsonEncode([widget.diseno.m, widget.datos])}';

  @override
  void initState() { super.initState(); _pedir(Duration.zero); }
  @override
  void didUpdateWidget(VistaCpe o) { super.didUpdateWidget(o); if (_firma() != firma) _pedir(const Duration(milliseconds: 220)); }
  @override
  void dispose() { espera?.cancel(); super.dispose(); }

  void _pedir(Duration d) {
    final f = firma = _firma(), hecha = _hechas[f];
    if (hecha != null) { imagen = hecha; return; }
    espera?.cancel();
    espera = Timer(d, () => _fila = _fila.then((_) => _armar(f)));
  }

  Future<void> _armar(String f) async {
    if (!mounted || f != firma) return;
    try {
      final l = await LetrasPdf.cargar(widget.diseno, rootBundle.load), b = await comprobantePdf(widget.datos, ticket: widget.ticket, letras: l, logo: widget.logo, diseno: widget.diseno), p = await paginasPdf(b, ancho: widget.nitidez);
      if (p.isNotEmpty) { if (_hechas.length > 60) _hechas.clear(); _hechas[f] = p.first; }
      if (mounted && f == firma) setState(() { imagen = p.firstOrNull; error = p.isEmpty ? 'La vista previa solo se ve en el navegador.' : null; });
    } catch (_) {
      if (mounted && f == firma) setState(() => error = 'No se pudo mostrar. Prueba con «Imprimir una prueba».');
    }
  }

  @override
  Widget build(BuildContext context) {
    final proporcion = widget.ticket ? .42 : 210 / 297;
    if (imagen == null) return AspectRatio(aspectRatio: proporcion, child: ColoredBox(color: Colors.white, child: Center(child: Padding(padding: const EdgeInsets.all(12), child: Text(widget.chica ? '' : error ?? 'Preparando la vista previa', textAlign: TextAlign.center, style: const TextStyle(color: Tinte.tenue))))));
    final im = Image.memory(imagen!, fit: BoxFit.fitWidth, gaplessPlayback: true, alignment: Alignment.topCenter, width: double.infinity, semanticLabel: 'Vista previa del comprobante');
    return widget.chica ? im : DecoratedBox(decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 4))]), child: im);
  }
}
