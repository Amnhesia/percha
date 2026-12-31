import 'package:comun/comun.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../control.dart';
import '../marco_web.dart';
import 'prenda.dart' show Contador;
import 'shalom.dart';

/// Bolsa y datos del pedido en una sola página.
class PaginaBolsa extends StatefulWidget {
  const PaginaBolsa({super.key});
  @override
  State<PaginaBolsa> createState() => _PaginaBolsaState();
}

class _PaginaBolsaState extends State<PaginaBolsa> {
  final t = {for (final k in ['nombre', 'telefono', 'correo', 'num_doc', 'direccion', 'distrito', 'referencia', 'nota', 'paga', 'cupon', 'agencia', 'recibe_doc', 'recibe_nombre']) k: TextEditingController()};
  final claves = <String, GlobalKey>{for (final k in ['nombre', 'telefono', 'correo', 'num_doc', 'direccion', 'distrito', 'zona', 'metodo_pago', 'acepta', 'cupon', 'recibe_doc', 'recibe_nombre']) k: GlobalKey()};
  String? entrega, zona, pago;
  String tipoDoc = '1';
  bool acepta = false, enviando = false;
  Map<String, String> errores = {};

  // ---------- Envío por Shalom ----------
  Agencia? agencia;
  List<Agencia>? agencias;          // null: todavía no se piden. Vacía: el comprador escribe la suya.
  bool otro = false;                // recoge una persona distinta de quien compra
  Future<void> _pedirAgencias(Control c) async {
    List<Agencia> l;
    try { l = await c.agencias(); } catch (_) { l = const []; }
    if (mounted) setState(() => agencias = l);
  }
  Future<void> _elegirAgencia() async {
    final a = await elegirAgencia(context, agencias!);
    if (a != null && mounted) setState(() { agencia = a; errores = {...errores}..remove('zona'); });
  }

  /// Quien recoge también se busca por su DNI.
  int _nr = 0;
  Future<void> _quienRecoge(Control c, String v) async {
    final yo = ++_nr;
    if (!RegExp(r'^\d{8}$').hasMatch(v) || t['recibe_nombre']!.text.trim().isNotEmpty) return;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted || yo != _nr) return;
    try {
      final r = Mapa.from(await c.funcion('percha-consulta-documento', {'web': c.clave, 'tipo': 'dni', 'numero': v}).timeout(const Duration(seconds: 12)) as Map), n = '${r['nombre'] ?? ''}'.trim();
      if (mounted && yo == _nr && n.isNotEmpty && t['recibe_nombre']!.text.trim().isEmpty) setState(() { t['recibe_nombre']!.text = enTitulo(n); errores = {...errores}..remove('recibe_nombre'); });
    } catch (_) {/* se escribe a mano */}
  }

  // ---------- DNI o RUC: llena lo demás ----------
  String nota = '';
  bool buscando = false;
  int _n = 0;

  /// Lo que se llenó solo: (lo puesto, lo que había). Si cambia el documento y nadie lo corrigió, se retira: es de otra persona.
  final _puesto = <String, (String, String)>{};
  void _poner(String k, String v) { _puesto[k] = (v, t[k]!.text); t[k]!.text = v; errores = {...errores}..remove(k); }
  void _retirar() { _puesto.forEach((k, v) { if (t[k]!.text == v.$1) t[k]!.text = v.$2; }); _puesto.clear(); }

  void _tipo(String v) => setState(() { tipoDoc = v; _n++; _retirar(); t['num_doc']!.clear(); buscando = false; nota = ''; errores = {...errores}..remove('num_doc')..remove('nombre'); });

  /// La dirección de SUNAT solo sirve si hay envío, y nunca reemplaza lo que ya se escribió.
  Mapa? _ficha;
  void _direccion(String ent) {
    if (ent != 'envio' || _ficha?['calle'] == null || t['direccion']!.text.trim().isNotEmpty) return;
    _poner('direccion', '${_ficha!['calle']}');
    if (_ficha!['distrito'] != null && t['distrito']!.text.trim().isEmpty) _poner('distrito', '${_ficha!['distrito']}');
    nota = '$nota Pusimos su dirección en el envío: cámbiala si va a otro lugar.';
  }

  Future<void> _documento(Control c, String v, String ent) async {
    if (tipoDoc == '1' && v.length == 11 && rucValido(v)) tipoDoc = '6';          // un RUC escrito donde va el DNI
    final yo = ++_n, ruc = tipoDoc == '6', largo = ruc ? 11 : 8;
    setState(() { _retirar(); _ficha = null; buscando = false; nota = v.length > largo ? 'El DNI tiene 8 dígitos y el RUC, 11' : faltanDigitos(v, largo); });
    if (v.length != largo) return;
    if (ruc && !rucValido(v)) return setState(() => nota = 'Ese RUC no existe: revisa los números');
    if (!ruc && t['nombre']!.text.trim().isNotEmpty) return;          // ya dijo cómo se llama
    setState(() { buscando = true; nota = 'Buscando'; });
    // Quien escribe un RUC en este campo pasa por 8 dígitos: se espera un momento para no buscar el DNI de otra persona.
    if (!ruc) { await Future<void>.delayed(const Duration(milliseconds: 500)); if (!mounted || yo != _n) return; }
    var r = <String, dynamic>{};
    try {
      Future<Mapa> pedir() async => Mapa.from(await c.funcion('percha-consulta-documento', {'web': c.clave, 'tipo': ruc ? 'ruc' : 'dni', 'numero': v}).timeout(const Duration(seconds: 12)) as Map);
      r = await pedir();
      if (r['ocupado'] == true) {          // otro comprador consultó hace un instante: se insiste una vez, salvo que ya esté escribiendo su nombre
        await Future<void>.delayed(const Duration(seconds: 10));
        if (mounted && yo == _n && t['nombre']!.text.trim().isEmpty) r = await pedir();
      }
    } catch (_) {/* se escribe a mano: una consulta caída no detiene la compra */}
    if (!mounted || yo != _n) return;
    if (!ruc && t['nombre']!.text.trim().isNotEmpty) return setState(() { buscando = false; nota = ''; });          // lo escribió mientras se buscaba
    setState(() {
      buscando = false;
      final n = '${r['nombre'] ?? ''}'.trim();
      if (n.isEmpty) { nota = ruc ? 'No encontramos ese RUC. Escribe la razón social.' : 'No encontramos ese DNI. Escribe tu nombre.'; return; }
      _poner('nombre', ruc ? (n.length > 120 ? n.substring(0, 120).trim() : n) : enTitulo(n));
      if (!ruc) { nota = 'Encontramos tu nombre. Revisa que esté bien.'; return; }
      final activo = r['estado'] == null || r['estado'] == 'ACTIVO' && r['condicion'] == 'HABIDO';
      nota = activo ? 'Encontrado en SUNAT.' : 'En SUNAT figura ${r['estado']} y ${r['condicion']}: consulta con la tienda si puede darte factura.';
      _ficha = r;
      _direccion(ent);
    });
  }

  @override
  void dispose() { for (final c in t.values) { c.dispose(); } super.dispose(); }

  void _error(String campo, String m) {
    setState(() => errores = {...errores, campo: m});
    final x = claves[campo]?.currentContext;
    if (x != null) Scrollable.ensureVisible(x, alignment: .3, duration: const Duration(milliseconds: 250));
  }

  Future<void> _cupon(Control c) async {
    final k = t['cupon']!.text.trim();
    if (k.isEmpty) return;
    setState(() => errores = {...errores}..remove('cupon'));
    try {
      final r = await c.rpc('probar_cupon', {'p_clave': c.clave, 'p_codigo': k, 'p_subtotal': c.subtotal});
      if (mounted) setState(() => c.cupon = Mapa.from(r as Map));
    } on ErrorServidor catch (e) {
      if (mounted) setState(() { c.cupon = null; errores = {...errores, 'cupon': e.mensaje}; });
    }
  }

  Future<void> _pedir(Control c, String ent, String? met) async {
    String v(String k) => t[k]!.text.trim();
    final shalom = ent == 'shalom', aparte = shalom && (otro || tipoDoc == '6'), rDoc = aparte ? 'recibe_doc' : 'num_doc', rNombre = aparte ? 'recibe_nombre' : 'nombre';
    final e = <String, String>{
      if (tipoDoc == '6' && v('num_doc').isEmpty) 'num_doc': 'Escribe el RUC para tu factura',
      if (v('num_doc').isNotEmpty && !documentoValido(tipoDoc, v('num_doc'))) 'num_doc': tipoDoc == '1' ? 'El DNI tiene 8 dígitos' : 'Revisa el número de RUC',
      if (v('nombre').length < 3) 'nombre': tipoDoc == '6' ? 'Escribe la razón social' : 'Escribe tu nombre completo',
      if (!RegExp(r'^(51)?9\d{8}$').hasMatch(v('telefono').replaceAll(RegExp(r'\D'), ''))) 'telefono': 'Escribe un celular de 9 dígitos',
      if (v('correo').isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v('correo'))) 'correo': 'Revisa tu correo',
      if (ent == 'envio' && zona == null) 'zona': 'Elige la zona de envío',
      if (ent == 'envio' && v('direccion').isEmpty) 'direccion': 'Escribe la dirección',
      if (ent == 'envio' && v('distrito').isEmpty) 'distrito': 'Escribe el distrito',
      if (shalom && agencia == null && ((agencias ?? const []).isNotEmpty || v('agencia').length < 5)) 'zona': (agencias ?? const []).isEmpty ? 'Escribe la agencia de Shalom donde recogerás' : 'Elige la agencia de Shalom donde recogerás',
      if (shalom && !(aparte ? RegExp(r'^(\d{8}|[A-Za-z0-9]{9,12})$') : RegExp(r'^\d{8}$')).hasMatch(v(rDoc))) rDoc: aparte ? 'Escribe el DNI de quien recoge' : 'Escribe tu DNI: Shalom lo pide para entregarte',
      if (shalom && !v(rNombre).contains(' ')) rNombre: aparte ? 'Escribe el nombre y los apellidos de quien recoge' : 'Escribe tu nombre y apellidos, como en tu DNI',
      if (met == 'en_linea' && v('correo').isEmpty) 'correo': 'Escríbelo: ahí te llega la constancia del pago',
      if (met == null) 'metodo_pago': 'Elige cómo vas a pagar',
      if (!acepta) 'acepta': 'Marca esta casilla para continuar',
    };
    setState(() => errores = e);
    // Se lleva a la persona al primero que falta, en el orden de la página.
    if (e.isNotEmpty) { final k = claves.keys.where((k) => k == 'zona').followedBy(['direccion', 'distrito', 'num_doc', 'nombre', 'telefono', 'correo', 'recibe_doc', 'recibe_nombre', 'metodo_pago', 'acepta']).firstWhere(e.containsKey); return _error(k, e[k]!); }
    setState(() => enviando = true);
    try {
      final r = Mapa.from(await c.rpc('crear_pedido', {'p_clave': c.clave, 'p_datos': {
        for (final k in ['nombre', 'telefono', 'correo', if (!shalom) ...['direccion', 'distrito', 'referencia'], 'nota', 'paga']) k: v(k),
        'tipo_doc': v('num_doc').isEmpty ? '0' : tipoDoc, 'num_doc': v('num_doc'), 'entrega': shalom ? 'envio' : ent, if (!shalom) 'zona': zona, if (shalom) ...{'courier': 'shalom', if (agencia != null) 'agencia_id': agencia!.id else 'agencia': v('agencia'), 'recibe_doc': v(rDoc), 'recibe_nombre': v(rNombre)}, 'metodo_pago': met, 'acepta': acepta, 'cupon': c.cupon?['codigo'],
      }, 'p_items': [for (final l in c.lineas) {'variante_id': l.variante.id, 'cantidad': l.cantidad}]}) as Map);
      await c.vaciar();
      if (mounted) irA(context, c, 'pedido/${r['token']}');
    } on ErrorServidor catch (x) {
      if (!mounted) return;
      setState(() => enviando = false);
      final campo = aparte ? x.campo : const {'recibe_doc': 'num_doc', 'recibe_nombre': 'nombre'}[x.campo] ?? x.campo;
      claves.containsKey(campo) ? _error(campo!, x.mensaje) : avisar(context, x.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), d = c.datos;
    if (d == null) return MarcoWeb(titulo: 'Mi bolsa', hijo: const SizedBox());
    final s = c.estilo, l = c.lineas;
    if (l.isEmpty) {
      return MarcoWeb(titulo: 'Mi bolsa', hijo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Tu bolsa está vacía', style: s.titulo('L', disponible: 700)), const SizedBox(height: 10), Text('Agrega las prendas que te gusten y vuelve aquí para pedirlas.', style: s.cuerpo(t: 17)), const SizedBox(height: 22), FilledButton(onPressed: () => irA(context, c, 'catalogo'), child: const Text('Ver catálogo'))]));
    }
    final zonas = d.zonas, recojo = d.web['recojo'] != false, porShalom = d.shalom != null && (d.web['pagos'] as List? ?? const []).any((x) => x != 'contraentrega') ? d.shalom : null,
        formas = [if (recojo) 'recojo', if (zonas.isNotEmpty) 'envio', if (porShalom != null) 'shalom'], ent = entrega ?? formas.firstOrNull ?? 'envio', shalom = ent == 'shalom' && porShalom != null;
    final pagos = [for (final x in (d.web['pagos'] as List? ?? const [])) if (!shalom || x != 'contraentrega') '$x'], met = pagos.contains(pago) ? pago : pagos.length == 1 ? pagos.first : null;
    final z = zonas.where((x) => x.nombre == zona).firstOrNull, gratis = d.web['envio_gratis_desde'] == null ? null : decimal(d.web['envio_gratis_desde']);
    final promos = c.promociones, neto = redondear(c.subtotal - c.descuentoPromo - c.descuento), libre = gratis != null && neto >= gratis, envio = shalom ? (libre ? 0.0 : porShalom.costo ?? 0.0) : ent == 'envio' && z != null ? (libre ? 0.0 : z.costo) : 0.0, total = redondear(neto + envio);
    String detalle() => [for (final x in l) '- ${x.cantidad} × ${x.prenda.nombre}, talla ${x.variante.talla}, ${x.variante.color.toLowerCase()}: ${soles(x.total)}'].join('\n');
    String mensaje() => redactar('bolsa', {'tienda': d.nombre, 'detalle': detalle(), 'total': soles(neto)}, propios: d.mensajes);

    Widget campo(String k, String n, {TextInputType? tipo, int lineas = 1, String? auto}) => Padding(key: claves[k], padding: const EdgeInsets.only(top: 14), child: TextField(controller: t[k], keyboardType: tipo, maxLines: lineas, autofillHints: auto == null ? null : [auto],
      onChanged: (_) { if (errores.containsKey(k)) setState(() => errores = {...errores}..remove(k)); }, decoration: InputDecoration(labelText: n, errorText: errores[k])));
    Widget error(String k) => SizedBox(key: claves[k], width: double.infinity, child: errores[k] == null ? null : Padding(padding: const EdgeInsets.only(top: 6), child: Text(errores[k]!, style: s.cuerpo(t: 14, color: Theme.of(context).colorScheme.error))));
    Widget seccion(String n) => Padding(padding: const EdgeInsets.only(top: 34, bottom: 4), child: Semantics(header: true, child: Text(n, style: s.titulo('S'))));

    final formulario = AutofillGroup(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(header: true, child: Text('Mi bolsa', style: s.titulo('L', disponible: 700))), const SizedBox(height: 14),
      for (final (i, x) in l.indexed) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(borderRadius: BorderRadius.circular(s.tema.esquinas.clamp(0, 12).toDouble()), child: SizedBox(width: 84, height: 100, child: ImagenPrenda(x.prenda, color: x.variante.color, fondo: s.suave))), const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(x.prenda.nombre, style: s.cuerpo(peso: 600, altura: 1.3)), Text('Talla ${x.variante.talla}, ${x.variante.color.toLowerCase()}', style: s.cuerpo(t: 15, color: s.tenue)), if (promos[i].$2 != null) Text(promos[i].$2!, style: s.cuerpo(t: 15, peso: 600, color: s.primario)), const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [Contador(x.cantidad, max: x.variante.stock, alCambiar: (n) => c.poner(x.variante.id, n)), TextButton(onPressed: () => c.poner(x.variante.id, 0), child: const Text('Quitar'))]),
        ])),
        if (d.conPrecios) Text(soles(x.total), style: s.cuerpo(peso: 700)),
      ])),
      if (d.conPrecios) ...[
        seccion('Entrega'), error('zona'),
        if (porShalom != null) RadioGroup<String>(groupValue: ent, onChanged: (v) { setState(() { entrega = v; errores = {...errores}..remove('zona'); _direccion(v ?? ''); }); if (v == 'shalom' && agencias == null) _pedirAgencias(c); }, child: Column(children: [
          for (final (k, n, x, precio) in [
            ('recojo', 'Recojo en tienda', d.direccionCompleta, 'Gratis'), ('envio', 'Envío a domicilio', 'Según tu zona', ''),
            ('shalom', 'Agencia Shalom, a todo el Perú', [if (porShalom.costo == null) 'El envío se lo pagas a Shalom al recoger', if (porShalom.plazo.isNotEmpty) 'Demora ${porShalom.plazo}'].join('. '), porShalom.costo == null ? '' : libre || porShalom.costo == 0 ? 'Gratis' : soles(porShalom.costo!)),
          ]) if (formas.contains(k)) RadioListTile<String>(value: k, contentPadding: EdgeInsets.zero, title: Text(n, style: s.cuerpo(peso: 600)), subtitle: x.isEmpty ? null : Text(x), secondary: precio.isEmpty ? null : Text(precio, style: s.cuerpo(peso: 600))),
        ]))
        else if (recojo && zonas.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: SegmentedButton<String>(segments: const [ButtonSegment(value: 'recojo', label: Text('Recojo en tienda')), ButtonSegment(value: 'envio', label: Text('Envío'))], selected: {ent}, showSelectedIcon: false, onSelectionChanged: (v) => setState(() { entrega = v.first; _direccion(v.first); }))),
        if (shalom) Padding(padding: const EdgeInsets.only(top: 10), child: agencias == null ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)))
            : agencias!.isEmpty ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [campo('agencia', 'Agencia de Shalom y ciudad'), TextButton.icon(onPressed: () => c.abrir(Uri.parse('https://shalom.com.pe/agencias')), icon: const Icon(Icons.open_in_new, size: 18), label: const Text('Ver las agencias en la web de Shalom'))])
            : agencia == null ? OutlinedButton.icon(onPressed: _elegirAgencia, icon: const Icon(Icons.search, size: 20), label: const Text('Elegir agencia'))
            : FichaAgencia.de(agencia!, alCambiar: _elegirAgencia))
        else if (ent == 'recojo') Padding(padding: const EdgeInsets.only(top: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${d.direccionCompleta}\n${d.web['horario'] ?? ''}'.trim(), style: s.cuerpo()),
          if (d.permiteMapa) TextButton.icon(onPressed: () => c.abrir(Uri.parse(enlaceMapa(d))), icon: const Icon(Icons.place_outlined, size: 19), label: const Text('Cómo llegar')),
        ]))
        else ...[
          RadioGroup<String>(groupValue: zona, onChanged: (v) => setState(() { zona = v; errores = {...errores}..remove('zona'); }), child: Column(children: [for (final x in zonas) RadioListTile<String>(value: x.nombre, contentPadding: EdgeInsets.zero, title: Text(x.nombre, style: s.cuerpo(peso: 600)), subtitle: x.plazo.isEmpty ? null : Text(x.plazo), secondary: Text(libre || x.costo == 0 ? 'Gratis' : soles(x.costo), style: s.cuerpo(peso: 600)))])),
          campo('direccion', 'Dirección y número', auto: AutofillHints.fullStreetAddress), campo('distrito', 'Distrito'), campo('referencia', 'Referencia (opcional)'),
        ],
        seccion('Tus datos'),
        if (!d.personal) Padding(padding: const EdgeInsets.only(top: 14), child: SegmentedButton<String>(segments: const [ButtonSegment(value: '1', label: Text('Boleta')), ButtonSegment(value: '6', label: Text('Factura'))], selected: {tipoDoc}, showSelectedIcon: false, onSelectionChanged: (v) => _tipo(v.first))),
        Padding(key: claves['num_doc'], padding: const EdgeInsets.only(top: 14), child: TextField(controller: t['num_doc'], keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(d.personal ? 8 : 11)],
          onChanged: (v) { errores = {...errores}..remove('num_doc'); _documento(c, v, ent); },
          decoration: InputDecoration(labelText: tipoDoc == '6' ? 'RUC' : shalom && !otro ? 'DNI' : 'DNI (opcional)', errorText: errores['num_doc'], suffixIcon: buscando ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))) : null,
            helper: Semantics(liveRegion: true, child: Text(nota.isNotEmpty ? nota : tipoDoc == '6' ? 'Al escribirlo se llenan los datos de tu empresa.' : shalom && !otro ? 'Shalom te lo pedirá para entregarte el paquete. Al escribirlo se llena tu nombre.' : 'Al escribirlo se llena tu nombre.${d.personal ? '' : ' Es obligatorio si tu compra pasa de S/ 700.'}'))))),
        campo('nombre', tipoDoc == '6' ? 'Razón social' : 'Nombre y apellidos', auto: tipoDoc == '6' ? AutofillHints.organizationName : AutofillHints.name), campo('telefono', 'Celular con WhatsApp', tipo: TextInputType.phone, auto: AutofillHints.telephoneNumber), campo('correo', 'Correo (opcional)', tipo: TextInputType.emailAddress, auto: AutofillHints.email),
        if (shalom) ...[
          if (tipoDoc == '1') CheckboxListTile(value: otro, onChanged: (v) => setState(() { otro = v ?? false; errores = {...errores}..remove('num_doc')..remove('nombre'); }), controlAffinity: ListTileControlAffinity.leading, contentPadding: const EdgeInsets.only(top: 6), title: Text('Recoge otra persona', style: s.cuerpo()))
          else Padding(padding: const EdgeInsets.only(top: 20), child: Text('¿Quién recoge en la agencia?', style: s.cuerpo(peso: 700))),
          if (otro || tipoDoc == '6') ...[
            Padding(key: claves['recibe_doc'], padding: const EdgeInsets.only(top: 14), child: TextField(controller: t['recibe_doc'], inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9A-Za-z]')), LengthLimitingTextInputFormatter(12)], onChanged: (v) { if (errores.containsKey('recibe_doc')) setState(() => errores = {...errores}..remove('recibe_doc')); _quienRecoge(c, v); },
              decoration: InputDecoration(labelText: 'DNI o carné de quien recoge', errorText: errores['recibe_doc'], helperText: 'Debe llevarlo a la agencia.'))),
            campo('recibe_nombre', 'Nombre y apellidos de quien recoge'),
          ],
        ],
        seccion('Pago'), error('metodo_pago'),
        RadioGroup<String>(groupValue: met, onChanged: (v) => setState(() { pago = v; errores = {...errores}..remove('metodo_pago'); }), child: Column(children: [for (final x in pagos) RadioListTile<String>(value: x, contentPadding: EdgeInsets.zero, title: Text(x == 'contraentrega' ? 'Pago al recibir' : nombresMedio[x] ?? x, style: s.cuerpo(peso: 600)), subtitle: x == 'contraentrega' ? null : const Text('Verás los datos para pagar en el siguiente paso'))])),
        if (const ['yape', 'plin', 'transferencia'].contains(met)) campo('paga', 'Si va a pagar otra persona, su nombre (opcional)'),
        campo('nota', 'Nota para la tienda (opcional)', lineas: 2),
        const SizedBox(height: 14),
        CheckboxListTile(key: claves['acepta'], value: acepta, onChanged: (v) => setState(() { acepta = v ?? false; errores = {...errores}..remove('acepta'); }), controlAffinity: ListTileControlAffinity.leading, contentPadding: EdgeInsets.zero, isError: errores['acepta'] != null,
          title: Text('Acepto que ${d.nombre} use mis datos para atender este pedido', style: s.cuerpo(t: 15)), subtitle: errores['acepta'] == null ? null : Text(errores['acepta']!, style: s.cuerpo(t: 14, color: Theme.of(context).colorScheme.error))),
        TextButton(onPressed: () => irA(context, c, 'privacidad'), child: const Text('Cómo cuidamos tus datos')),
      ],
    ]));

    Widget fila(String a, String b, {bool fuerte = false}) => Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [Expanded(child: Text(a, style: s.cuerpo(t: fuerte ? 19 : 16, peso: fuerte ? 700 : 400))), Text(b, style: s.cuerpo(t: fuerte ? 21 : 16, peso: fuerte ? 700 : 500))]));
    final resumen = Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(color: s.suave, borderRadius: s.radio), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (d.conPrecios) ...[
        fila(c.enBolsa == 1 ? '1 prenda' : '${c.enBolsa} prendas', soles(c.subtotal)),
        for (final k in {for (final x in promos) ?x.$2}) fila(k, '-${soles(redondear(promos.where((x) => x.$2 == k).fold(0.0, (a, x) => a + x.$1)))}'),
        if (c.cupon != null && c.descuento == 0 && c.descuentoPromo > 0) Text('El cupón no se suma a las promociones.', style: s.cuerpo(t: 14, color: s.tenue)),
        if (c.descuento > 0) fila('Cupón ${c.cupon!['codigo']}', '-${soles(c.descuento)}'),
        if (shalom) fila('Envío por Shalom', porShalom.costo == null ? 'Al recoger' : envio == 0 ? 'Gratis' : soles(envio)),
        if (ent == 'envio') fila('Envío', z == null ? 'Elige tu zona' : (envio == 0 ? 'Gratis' : soles(envio))),
        if (gratis != null && !libre && (ent == 'envio' || shalom && (porShalom.costo ?? 0) > 0)) Text('Te faltan ${soles(redondear(gratis - neto))} para el envío gratis', style: s.cuerpo(t: 14, peso: 600)),
        const Divider(height: 24), fila('Total', soles(total), fuerte: true), const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: TextField(key: claves['cupon'], controller: t['cupon'], textCapitalization: TextCapitalization.characters, onSubmitted: (_) => _cupon(c), decoration: InputDecoration(labelText: 'Cupón', isDense: true, errorText: errores['cupon'], errorMaxLines: 3))), const SizedBox(width: 8), TextButton(onPressed: () => _cupon(c), child: const Text('Aplicar'))]),
        const SizedBox(height: 16),
        FilledButton(onPressed: enviando ? null : () => _pedir(c, ent, met), child: Text(enviando ? 'Enviando tu pedido' : 'Hacer pedido')), const SizedBox(height: 10),
      ],
      if (d.whatsapp != null) OutlinedButton.icon(onPressed: () => c.escribir(mensaje()), icon: IconoWhatsapp(t: 20, color: s.texto), label: const Text('Pedir por WhatsApp')),
    ]));
    return MarcoWeb(titulo: 'Mi bolsa', mensaje: mensaje, hijo: LayoutBuilder(builder: (_, m) => m.maxWidth > 880
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: formulario), const SizedBox(width: 48), SizedBox(width: 360, child: resumen)])
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [formulario, const SizedBox(height: 28), resumen])));
  }
}
