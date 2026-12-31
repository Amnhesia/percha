/// Mostrador: se busca o se escanea la prenda, se toca la talla y se cobra.
library;

import 'package:comun/comun.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/cliente.dart';
import '../piezas/comunes.dart';
import 'pendientes.dart' show mostrarProvisional;
import '../piezas/emision.dart';
import '../piezas/matriz.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import '../venta.dart';
import 'caja.dart' show abrirCaja;
import 'pagos.dart' show cobrarConQr;
import 'separaciones.dart' show mostrarSeparada, separarVenta;

class PantallaVender extends StatefulWidget {
  const PantallaVender({super.key});
  @override
  State<PantallaVender> createState() => _PantallaVenderState();
}

class _PantallaVenderState extends State<PantallaVender> {
  final busca = TextEditingController(), foco = FocusNode();
  String? categoria;

  @override
  void dispose() { busca.dispose(); foco.dispose(); super.dispose(); }

  /// La pistola escribe el código y manda Enter.
  void _enter(String v) {
    final s = Alcance.leer(context), k = v.trim().toUpperCase();
    if (k.isEmpty) return;
    for (final p in s.prendas) {
      for (final x in p.variantes) {
        if (x.barras?.toUpperCase() == k || x.sku.toUpperCase() == k) {
          _agregar(p, x);
          busca.clear();
          setState(() {});
          foco.requestFocus();
          return;
        }
      }
    }
    final l = _lista(s);
    if (l.length == 1) {
      _abrir(l.first);
      return;
    }
    if (l.isEmpty) avisar(context, 'No hay ninguna prenda con "$v".', mal: true);
    foco.requestFocus();
  }

  void _agregar(Prenda p, Variante v) {
    final s = Alcance.leer(context);
    if (s.tienda!['vender_sin_stock'] != true && v.disponible - s.venta.llevadas(v.id) <= 0) return avisar(context, 'No queda ${p.nombre} talla ${v.talla} ${v.color.toLowerCase()}.', mal: true);
    setState(() => s.venta.agregar(p, v));
  }

  List<Prenda> _lista(Sesion s) => [for (final p in s.prendas) if ((categoria == null || p.categoriaId == categoria) && coincide('${p.nombre} ${p.codigo} ${p.marca ?? ''} ${p.colores.map((c) => c.$1).join(' ')} ${s.categorias.where((c) => c.id == p.categoriaId).map((c) => c.nombre).join()}', busca.text)) p];

  Future<void> _abrir(Prenda p) async {
    final s = Alcance.leer(context), alerta = entero(s.tienda!['alerta_stock']);
    await abrirPanel(context, titulo: p.nombre, ancho: 660, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [PrecioPrendaTexto(p), const SizedBox(width: 14), Expanded(child: Text([p.codigo, ?p.material].join(', '), style: const TextStyle(color: Tinte.tenue)))]),
      const SizedBox(height: 16),
      Matriz(colores: p.colores, tallas: p.tallas, celda: (t, color) {
        final v = p.variante(t, color);
        return CeldaVenta(variante: v, llevadas: v == null ? 0 : s.venta.llevadas(v.id), alerta: alerta, sinLimite: s.tienda!['vender_sin_stock'] == true, alTocar: () { _agregar(p, v!); pintar(() {}); }, alQuitar: () { setState(() => s.venta.quitarUna(v!.id)); pintar(() {}); });
      }),
      const SizedBox(height: 6),
      const Text('Toca una talla para agregarla. El número es lo que queda.', style: TextStyle(fontSize: 14, color: Tinte.tenue)),
    ])), acciones: (c) => [FilledButton(autofocus: true, onPressed: () => Navigator.pop(c), child: const Text('Listo'))]);
    if (!mounted) return;
    busca.clear();
    setState(() {});
    if (MediaQuery.sizeOf(context).width > 920) foco.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), ancho = MediaQuery.sizeOf(context).width, angosto = ancho < 920, l = _lista(s);
    final cuadros = l.isEmpty
      ? Vacio(texto: s.prendas.isEmpty ? 'Todavía no hay prendas. Agrega la primera y vuelve para venderla.' : 'Ninguna prenda coincide con tu búsqueda.', silueta: 'camisa', accion: s.prendas.isEmpty && s.esAdmin ? FilledButton(onPressed: () => context.go('/prendas/nueva'), child: const Text('Agregar una prenda')) : null)
      : GridView.builder(padding: EdgeInsets.fromLTRB(angosto ? 16 : 28, 4, angosto ? 16 : 20, 24), gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: angosto ? 190 : 208, mainAxisExtent: 246, crossAxisSpacing: 12, mainAxisSpacing: 12), itemCount: l.length, itemBuilder: (_, i) => _Tarjeta(l[i], () => _abrir(l[i]), s));
    final izquierda = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: EdgeInsets.fromLTRB(angosto ? 16 : 28, 18, angosto ? 16 : 20, 10), child: TextField(controller: busca, focusNode: foco, autofocus: !angosto, onChanged: (_) => setState(() {}), onSubmitted: _enter, textInputAction: TextInputAction.search,
        decoration: InputDecoration(hintText: 'Busca la prenda o pasa el lector', prefixIcon: const Icon(Icons.search), suffixIcon: busca.text.isEmpty ? null : IconButton(tooltip: 'Borrar', onPressed: () { busca.clear(); setState(() {}); }, icon: const Icon(Icons.close))))),
      if (s.categorias.isNotEmpty) SizedBox(height: 52, child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.symmetric(horizontal: angosto ? 16 : 28), children: [
        for (final (id, n) in [(null, 'Todo'), for (final c in s.categorias) if (s.prendas.any((p) => p.categoriaId == c.id)) (c.id, c.nombre)]) Padding(padding: const EdgeInsets.only(right: 8), child: Center(child: ChoiceChip(label: Text(n), showCheckmark: false, selected: categoria == id, labelStyle: TextStyle(fontFamily: 'Archivo', fontSize: 14, fontWeight: FontWeight.w600, color: categoria == id ? Colors.white : Tinte.tinta), onSelected: (_) => setState(() => categoria = id)))),
      ])),
      Expanded(child: cuadros),
    ]);
    if (!s.activa) return const Pantalla(titulo: 'Vender', hijos: [Vacio(texto: 'La tienda está suspendida, así que no se puede vender.')]);
    if (!angosto) return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: izquierda), SizedBox(width: ancho > 1240 ? 420 : 372, child: _Cuenta(alCambiar: () => setState(() {})))]);
    final total = s.venta.total(decimal(s.tienda!['precio_bolsa']));
    return Column(children: [
      Expanded(child: izquierda),
      if (!s.venta.vacia) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 10), child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)), onPressed: () async {
        await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (c) => Scaffold(appBar: AppBar(title: const Text('Cuenta'), backgroundColor: Colors.white), body: SafeArea(child: _Cuenta(alCambiar: () {}, alTerminar: () => Navigator.pop(c))))));
        if (mounted) setState(() {});
      }, child: Row(children: [Text('${s.venta.unidades} ${s.venta.unidades == 1 ? 'prenda' : 'prendas'}'), const Spacer(), Text('Ver cuenta, ${soles(total)}', style: const TextStyle(fontWeight: FontWeight.w700))]))),
    ]);
  }
}

class PrecioPrendaTexto extends StatelessWidget {
  const PrecioPrendaTexto(this.p, {super.key, this.t = 20});
  final Prenda p;
  final double t;
  @override
  Widget build(BuildContext context) => Text.rich(TextSpan(children: [
    TextSpan(text: soles(p.precioFinal), style: TextStyle(fontSize: t, fontWeight: FontWeight.w700, color: p.enOferta ? Tinte.cochinilla : Tinte.tinta)),
    if (p.enOferta) const TextSpan(text: '  '), if (p.enOferta) TextSpan(text: numero2(p.precio!), style: TextStyle(fontSize: t * .74, color: Tinte.tenue, decoration: TextDecoration.lineThrough)),
  ]), style: const TextStyle(fontFeatures: cifras), maxLines: 1, overflow: TextOverflow.ellipsis);
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta(this.p, this.alTocar, this.s);
  final Prenda p;
  final VoidCallback alTocar;
  final Sesion s;
  @override
  Widget build(BuildContext context) {
    final lleva = p.variantes.fold(0, (a, v) => a + s.venta.llevadas(v.id));
    return Material(color: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: lleva > 0 ? Tinte.chilca : Tinte.linea, width: lleva > 0 ? 2 : 1)), clipBehavior: Clip.antiAlias, child: InkWell(onTap: alTocar, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: Stack(fit: StackFit.expand, children: [
        ImagenPrenda(p, fondo: const Color(0xFFEFF3F0), margen: .12),
        if (lleva > 0) Positioned(right: 8, top: 8, child: CircleAvatar(radius: 15, backgroundColor: Tinte.chilca, child: Text('$lleva', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)))),
        if (p.disponible <= 0) Positioned(left: 8, top: 8, child: const Estado('Agotada', 'mal')),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(11, 9, 11, 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.3)), const SizedBox(height: 2),
        PrecioPrendaTexto(p, t: 16), const SizedBox(height: 5),
        SizedBox(height: 18, child: ClipRect(child: CurvaTallas(p, alerta: entero(s.tienda!['alerta_stock']), t: 14))),
      ])),
    ])));
  }
}

/// La cuenta: líneas, cliente, comprobante y cobro.
class _Cuenta extends StatefulWidget {
  const _Cuenta({required this.alCambiar, this.alTerminar});
  final VoidCallback alCambiar;
  final VoidCallback? alTerminar;
  @override
  State<_Cuenta> createState() => _CuentaState();
}

class _CuentaState extends State<_Cuenta> {
  void _cambio(VoidCallback f) { setState(f); widget.alCambiar(); }

  Future<void> _precio(Linea l) async {
    final p = TextEditingController(text: numero2(l.precio)), d = TextEditingController(text: l.descuento > 0 ? numero2(l.descuento) : '');
    await abrirPanel(context, titulo: 'Precio y descuento', ancho: 420, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) {
      final precio = leerMonto(p.text) ?? 0, desc = leerMonto(d.text) ?? 0, total = redondear(precio * l.cantidad - desc);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${l.prenda.nombre}, talla ${l.variante.talla} ${l.variante.color.toLowerCase()}', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
        CampoMonto('Precio de cada una', p, alCambiar: (_) => pintar(() {})), const SizedBox(height: 14),
        CampoMonto('Descuento en total', d, alCambiar: (_) => pintar(() {})), const SizedBox(height: 10),
        Wrap(spacing: 8, children: [for (final x in const [5, 10, 15, 20, 30]) ActionChip(label: Text('$x %'), onPressed: () => pintar(() => d.text = numero2(redondear(precio * l.cantidad * x / 100))))]), const SizedBox(height: 14),
        Renglon('Queda en', soles(total), fuerte: true), const SizedBox(height: 16),
        FilledButton(onPressed: precio <= 0 || total <= 0 ? null : () { _cambio(() { l.precio = precio; l.descuento = desc; }); Navigator.pop(c); }, child: const Text('Aplicar')),
      ]);
    }));
  }

  Future<void> _separar() async {
    final s = Alcance.leer(context), v = s.venta, donde = widget.alTerminar == null ? context : Navigator.of(context, rootNavigator: true).context;
    final r = await separarVenta(context, v);
    if (r == null || !mounted) return;
    s.venta = Venta();
    widget.alTerminar?.call();
    widget.alCambiar();
    s.refrescarPrendas().ignore();
    if (donde.mounted) await mostrarSeparada(donde, r);
  }

  Future<void> _cobrar() async {
    final s = Alcance.leer(context), v = s.venta, tipo = s.personal ? 'NV' : v.tipo;
    final total = v.total(decimal(s.tienda!['precio_bolsa']));
    final c = v.cliente;
    if ('${c['tipo_doc']}' != '0') {
      if (!documentoValido('${c['tipo_doc']}', '${c['num_doc']}')) return avisar(context, 'Revisa el número de documento del cliente.', mal: true);
      if ('${c['nombre'] ?? ''}'.trim().length < 2) return avisar(context, 'Escribe el nombre del cliente.', mal: true);
    }
    if (tipo == '01' && '${c['tipo_doc']}' != '6') return avisar(context, 'La factura necesita el RUC del cliente.', mal: true);
    if (tipo == '03' && total > 700 && '${c['tipo_doc']}' == '0') return avisar(context, 'Una boleta de más de S/ 700 necesita el DNI del cliente.', mal: true);
    final r = await cobrar(context, total: total, si: 'Cobrar y emitir', credito: s.vendeAlCredito && '${c['tipo_doc']}' != '0', alCobrar: (pagos) => s.vender({'tipo': tipo, 'clave': v.clave, 'promo': v.descuentoPromo, 'local_id': s.localId, 'cliente': c}, v.items, pagos, total: total));
    if (r == null || !mounted) return;
    s.venta = Venta();
    final donde = widget.alTerminar == null ? context : Navigator.of(context, rootNavigator: true).context;
    widget.alTerminar?.call();
    if (r.$1['provisional'] == true) {
      if (donde.mounted) await mostrarProvisional(donde, r.$1, vuelto: r.$2);
      return;
    }
    s.refrescarPrendas().ignore();
    s.refrescarCaja().ignore();
    if (!donde.mounted) return;
    await mostrarEmitido(donde, r.$1, vuelto: r.$2, celular: c['telefono'] as String?);
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), v = s.venta, tipo = s.personal ? 'NV' : v.tipo, bolsa = decimal(s.tienda!['precio_bolsa']), total = v.total(bolsa), desc = v.lineas.fold(0.0, (a, l) => a + l.descuento), promos = v.promociones;
    return Container(decoration: const BoxDecoration(color: Colors.white, border: Border(left: BorderSide(color: Tinte.linea))), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.alTerminar == null) Padding(padding: const EdgeInsets.fromLTRB(20, 14, 8, 2), child: Row(children: [Expanded(child: Text('Cuenta', style: titular(21))), if (!v.vacia) TextButton(onPressed: () => _cambio(() => s.venta = Venta()), child: const Text('Vaciar'))])),
      Expanded(child: v.vacia ? const Center(child: SingleChildScrollView(child: Vacio(texto: 'Escoge una prenda o pasa el lector de código de barras.', silueta: 'polo'))) : ListView(padding: const EdgeInsets.fromLTRB(20, 4, 12, 18), children: [
        for (final (n, l) in v.lineas.indexed) Padding(key: ObjectKey(l), padding: const EdgeInsets.symmetric(vertical: 7), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(borderRadius: BorderRadius.circular(6), child: SizedBox(width: 46, height: 58, child: ImagenPrenda(l.prenda, color: l.variante.color, fondo: const Color(0xFFEFF3F0)))), const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.prenda.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.25)),
            Text('Talla ${l.variante.talla}, ${l.variante.color.toLowerCase()}', style: const TextStyle(fontSize: 14, color: Tinte.tenue)),
            if (promos[n].$2 != null) Text('${promos[n].$2}: −${soles(promos[n].$1)}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Tinte.bien)),
            InkWell(onTap: () => _precio(l), child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(l.cambiada ? '${soles(l.precio)}${l.descuento > 0 ? ' menos ${numero2(l.descuento)}' : ''}' : 'Cambiar precio', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Tinte.cochinilla)))),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(soles(l.total), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: cifras)),
            _Pasos(l.cantidad, menos: () => _cambio(() { if (l.cantidad > 1) { l.cantidad--; if (l.total <= 0) l.descuento = 0; } else { v.lineas.remove(l); } }),
              mas: s.tienda!['vender_sin_stock'] == true || l.variante.disponible > v.llevadas(l.variante.id) ? () => _cambio(() => l.cantidad++) : null),
          ]),
        ])),
        const Divider(height: 22),
        if (!s.personal) Row(children: [Expanded(child: Dos('Bolsa plástica', '${soles(bolsa + .5)} con el impuesto (ICBPER)')), _Pasos(v.bolsas, menos: v.bolsas == 0 ? null : () => _cambio(() => v.bolsas--), mas: () => _cambio(() => v.bolsas++))]),
        if (v.lineas.isNotEmpty) Align(alignment: Alignment.centerLeft, child: PopupMenuButton<int>(tooltip: 'Descuento a toda la cuenta', itemBuilder: (_) => [for (final x in const [0, 5, 10, 15, 20, 30, 50]) PopupMenuItem(value: x, child: Text(x == 0 ? 'Sin descuento' : '$x % a todo'))], onSelected: (x) => _cambio(() => v.descontar(x.toDouble())),
          child: const Padding(padding: EdgeInsets.symmetric(vertical: 11), child: Text('Descuento a toda la cuenta', style: TextStyle(fontWeight: FontWeight.w600, color: Tinte.cochinilla))))),
        const Divider(height: 22),
        if (s.personal) const Text('Nota de venta', style: TextStyle(fontWeight: FontWeight.w600)) else Opciones(v.tipo, const {'03': 'Boleta', '01': 'Factura', 'NV': 'Nota de venta'}, (t) => _cambio(() => v.tipo = t)), const SizedBox(height: 14),
        CamposCliente(key: ObjectKey(v), inicial: v.cliente, soloRuc: tipo == '01', alCambiar: (c) => v.cliente = c),
      ])),
      if (!v.vacia) Container(padding: const EdgeInsets.fromLTRB(20, 14, 20, 18), decoration: const BoxDecoration(border: Border(top: BorderSide(color: Tinte.linea))), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (desc > 0) Renglon('Descuento', '−${soles(desc)}'),
        for (final k in {for (final x in promos) ?x.$2}) Renglon(k, '−${soles(redondear(promos.where((x) => x.$2 == k).fold(0.0, (a, x) => a + x.$1)))}', color: Tinte.bien),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [const Expanded(child: Text('Total', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600))), Text(soles(total), style: titular(32).copyWith(fontFeatures: cifras))]), const SizedBox(height: 12),
        BotonEspera('Cobrar', grande: true, alTocar: _cobrar), const SizedBox(height: 8),
        TextButton.icon(onPressed: v.bolsas > 0 ? null : _separar, icon: const Icon(Icons.bookmark_add_outlined, size: 20), label: Text(v.bolsas > 0 ? 'Quita las bolsas para separar' : 'Separar con adelanto')),
      ])),
    ]));
  }
}

class _Pasos extends StatelessWidget {
  const _Pasos(this.n, {required this.menos, required this.mas});
  final int n;
  final VoidCallback? menos, mas;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    IconButton(tooltip: 'Quitar una', onPressed: menos, icon: const Icon(Icons.remove, size: 19)), SizedBox(width: 24, child: Text('$n', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))), IconButton(tooltip: 'Agregar una', onPressed: mas, icon: const Icon(Icons.add, size: 19)),
  ]);
}

/// Cobro con uno o varios medios. Devuelve lo que respondió [alCobrar] y el vuelto.
Future<(Mapa, double)?> cobrar(BuildContext c, {required double total, required String si, required Future<Mapa> Function(List<Mapa> pagos) alCobrar, String? medio, bool credito = false}) => abrirPanel<(Mapa, double)>(c, titulo: 'Cobrar ${soles(total)}', ancho: 500, cuerpo: (_) => _Cobro(total, si, alCobrar, medio, credito));

class _Pago {
  _Pago(this.medio, double monto) : monto = TextEditingController(text: numero2(monto)), ref = TextEditingController();
  String medio;
  final TextEditingController monto, ref;

  /// Solo para el crédito: en cuántas partes, cada cuántos días y desde cuándo.
  int partes = 1, cada = 30;
  DateTime primera = hoyLima().add(const Duration(days: 30));
  DateTime vence(int i) => cada == 30 ? _mesDespues(primera, i) : primera.add(Duration(days: cada * i));
  static DateTime _mesDespues(DateTime d, int n) { final fin = DateTime.utc(d.year, d.month + n + 1, 0).day; return DateTime.utc(d.year, d.month + n, d.day > fin ? fin : d.day); }

  /// La última cuota se lleva el redondeo.
  List<Mapa> cuotas(double total) { final una = (total * 100 / partes).floor() / 100; return [for (var i = 0; i < partes; i++) {'monto': i == partes - 1 ? redondear(total - una * (partes - 1)) : redondear(una), 'vence': fechaIso(vence(i))}]; }
}

class _Cobro extends StatefulWidget {
  const _Cobro(this.total, this.si, this.alCobrar, this.medio, this.credito);
  final double total;
  final String si;
  final Future<Mapa> Function(List<Mapa>) alCobrar;
  final String? medio;
  final bool credito;
  @override
  State<_Cobro> createState() => _CobroState();
}

class _CobroState extends State<_Cobro> {
  static const medios = ['efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale'];
  late final pagos = [_Pago(widget.medio ?? 'efectivo', widget.total)];
  final recibido = TextEditingController();
  String? error, pista;

  double _de(_Pago p) => redondear(leerMonto(p.monto.text) ?? 0);
  double get suma => redondear(pagos.fold(0.0, (a, p) => a + _de(p)));
  double get falta => redondear(widget.total - suma);
  double get efectivo => redondear(pagos.where((p) => p.medio == 'efectivo').fold(0.0, (a, p) => a + _de(p)));
  double get vuelto { final r = leerMonto(recibido.text); return r == null || r <= efectivo ? 0 : redondear(r - efectivo); }

  Future<void> _vale(_Pago p) async {
    final s = Alcance.leer(context), k = p.ref.text.trim().toUpperCase();
    if (k.length < 4) return;
    try {
      final v = (await s.s.leer('vales', iguales: {'tienda_id': s.id, 'codigo': k})).firstOrNull;
      if (!mounted) return;
      final saldo = decimal(v?['saldo']);
      if (v == null || saldo <= 0) return setState(() => error = v == null ? 'El vale $k no existe.' : 'Al vale $k no le queda saldo.');
      setState(() { error = null; final otros = redondear(suma - _de(p)); final toca = redondear(widget.total - otros); p.monto.text = numero2(saldo < toca ? saldo : toca); });
    } on ErrorServidor catch (e) {
      if (mounted) setState(() => error = e.mensaje);
    }
  }

  Future<void> _cobrar() async {
    setState(() => error = pista = null);
    final r = leerMonto(recibido.text);
    if (r != null && r < efectivo) return setState(() => error = 'El efectivo recibido no alcanza.');
    try {
      final x = await widget.alCobrar([for (final p in pagos) if (_de(p) > 0) {'medio': p.medio, 'monto': _de(p), 'referencia': p.ref.text.trim(), if (p.medio == 'credito') 'cuotas': p.cuotas(_de(p))}]);
      if (mounted) Navigator.pop(context, (x, vuelto));
    } on ErrorServidor catch (e) {
      if (mounted) setState(() { error = e.mensaje; pista = e.pista; });
    }
  }

  /// Muestra el QR. Si el celular de la tienda ve el pago, la venta se cobra sola.
  Future<void> _qr(_Pago p) async {
    final r = await cobrarConQr(context, p.medio, _de(p));
    if (r == null || !mounted) return;
    setState(() {
      if (r['app'] != null) p.medio = '${r['app']}';
      final t = [if ('${r['nombre'] ?? ''}'.isNotEmpty) '${r['nombre']}', if (r['codigo'] != null) 'cód. ${r['codigo']}', if (r['app'] == 'transferencia' && r['banco'] != null) '${r['banco']}'].join(', ');
      if (t.isNotEmpty) p.ref.text = t.length > 60 ? t.substring(0, 60) : t;
    });
    if (falta == 0) await _cobrar();
  }

  Widget _credito(_Pago p) => Padding(padding: const EdgeInsets.only(top: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const Text('¿En cuántas partes paga?', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8),
    Opciones(p.partes, {for (final n in const [1, 2, 3, 4, 6, 12]) n: '$n'}, (n) => setState(() => p.partes = n)), const SizedBox(height: 12),
    if (p.partes > 1) ...[Opciones(p.cada, const {7: 'Cada semana', 15: 'Cada 15 días', 30: 'Cada mes'}, (n) => setState(() => p.cada = n)), const SizedBox(height: 14)],
    CampoFecha(p.partes == 1 ? 'Paga el' : 'Primera cuota', p.primera, (d) => setState(() => p.primera = d == null || !d.isAfter(hoyLima()) ? hoyLima().add(const Duration(days: 1)) : d), desde: hoyLima().add(const Duration(days: 1))), const SizedBox(height: 8),
    for (final (i, q) in p.cuotas(_de(p)).indexed) Renglon('${p.partes == 1 ? 'Vence' : 'Cuota ${i + 1},'} ${fecha(DateTime.parse('${q['vence']}T00:00:00Z'))}', soles(decimal(q['monto']))),
  ]));

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), sinCaja = s.caja == null && efectivo > 0 && !s.sinConexion;
    return CallbackShortcuts(bindings: {const SingleActivator(LogicalKeyboardKey.enter): () { if (falta == 0 && !sinCaja) _cobrar(); }}, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, p) in pagos.indexed) ...[
        if (i > 0) const Divider(height: 26),
        Row(children: [Expanded(child: Opciones(p.medio, {for (final m in medios) m: nombresMedio[m]!, if (widget.credito && (p.medio == 'credito' || !pagos.any((x) => x.medio == 'credito'))) 'credito': 'Al crédito'}, (m) => setState(() { p.medio = m; p.ref.clear(); }))), if (pagos.length > 1) IconButton(tooltip: 'Quitar este pago', onPressed: () => setState(() { pagos.removeAt(i); if (pagos.length == 1) pagos.first.monto.text = numero2(widget.total); }), icon: const Icon(Icons.close))]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (pagos.length > 1 || p.medio == 'vale') Expanded(child: CampoMonto('Monto', p.monto, alCambiar: (_) => setState(() {}))),
          if (p.medio != 'efectivo' && p.medio != 'credito') ...[if (pagos.length > 1 || p.medio == 'vale') const SizedBox(width: 10), Expanded(child: CampoTexto(p.medio == 'vale' ? 'Código del vale' : 'N.° de operación (opcional)', p.ref, max: 60, alEnviar: p.medio == 'vale' ? (_) => _vale(p) : null, sufijo: p.medio == 'vale' ? IconButton(tooltip: 'Consultar el saldo', onPressed: () => _vale(p), icon: const Icon(Icons.search)) : null))],
        ]),
      ],
      for (final p in pagos) if (const ['yape', 'plin', 'transferencia'].contains(p.medio) && _de(p) > 0) Padding(padding: const EdgeInsets.only(top: 12), child: OutlinedButton.icon(onPressed: () => _qr(p), icon: Icon(p.medio == 'transferencia' ? Icons.account_balance_outlined : Icons.qr_code_2, size: 21), label: Text(p.medio == 'transferencia' ? 'Mostrar mis cuentas' : 'Mostrar QR de ${soles(_de(p))}'))),
      for (final p in pagos) if (p.medio == 'credito') _credito(p),
      if (efectivo > 0) ...[
        const SizedBox(height: 14),
        CampoMonto('Con cuánto paga', recibido, foco: pagos.length == 1, ayuda: 'Para calcular el vuelto', alCambiar: (_) => setState(() {})), const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final b in {efectivo, for (final x in const [10, 20, 50, 100, 200]) if (x > efectivo) x.toDouble(), (efectivo / 10).ceil() * 10.0}.toList()..sort()) ActionChip(label: Text(b == efectivo ? 'Justo' : soles(b)), onPressed: () => setState(() => recibido.text = numero2(b)))].take(6).toList()),
      ],
      const SizedBox(height: 6),
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => setState(() { final f = falta > 0 ? falta : 0.0; if (pagos.length == 1 && f == 0) pagos.first.monto.text = ''; pagos.add(_Pago(pagos.any((p) => p.medio == 'yape') ? 'efectivo' : 'yape', f)); }), icon: const Icon(Icons.add, size: 19), label: const Text('Pagar con otro medio más'))),
      const Divider(height: 22),
      if (falta != 0) Renglon(falta > 0 ? 'Falta' : 'Sobra', soles(falta.abs()), fuerte: true, color: Tinte.mal) else Renglon('Vuelto', soles(vuelto), fuerte: true),
      if (s.sinConexion && s.caja == null && efectivo > 0) const Padding(padding: EdgeInsets.only(top: 12), child: Aviso('Tu caja está cerrada. Cobra igual: la venta se envía cuando vuelva el internet y abras tu caja.')),
      if (sinCaja) Padding(padding: const EdgeInsets.only(top: 12), child: Aviso('Para cobrar en efectivo abre tu caja.', accion: TextButton(onPressed: () => abrirCaja(context), child: const Text('Abrir caja')))),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Semantics(liveRegion: true, child: Aviso(error!, clase: 'mal', accion: pista == 'caja' && !sinCaja ? TextButton(onPressed: () => abrirCaja(context), child: const Text('Abrir caja')) : null))),
      const SizedBox(height: 16),
      BotonEspera(widget.si, grande: true, alTocar: falta != 0 || sinCaja ? null : _cobrar),
    ]));
  }
}
