/// WhatsApp con sus mensajes, entregas y pagos, y datos de la web.
library;

import 'package:comun/comun.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../piezas/comunes.dart';
import '../piezas/imagenes.dart';
import '../piezas/ubicar.dart';
import '../sesion.dart';
import '../tema.dart';
import 'constructor.dart' show FaltaGestion;
import 'constructor_estilo.dart' show cambiarLogo, proponerColores;
import 'pagos.dart' show columnasTelefono, enContacto, paginaApp, vincularCelular;

String? _n(TextEditingController t) => t.text.trim().isEmpty ? null : t.text.trim();
TextEditingController _c(Sesion s, String k) => TextEditingController(text: s.web[k] == null ? '' : '${s.web[k]}');
bool _celularMal(TextEditingController t) => t.text.isNotEmpty && !RegExp(r'^9\d{8}$').hasMatch(t.text);

// ---------- WhatsApp ----------
class WebWhatsapp extends StatefulWidget {
  const WebWhatsapp({super.key});
  @override
  State<WebWhatsapp> createState() => _WebWhatsappState();
}

class _WebWhatsappState extends State<WebWhatsapp> {
  late final Sesion s = Alcance.leer(context);
  late final numero = _c(s, 'whatsapp');
  late final textos = {for (final m in mensajesWa) m.clave: TextEditingController(text: (s.mensajesPropios[m.clave] ?? '').trim().isEmpty ? m.texto : s.mensajesPropios[m.clave])};
  String abierto = 'prenda';
  String? error;

  Map<String, String?> get _muestra {
    final p = s.prendas.firstOrNull, v = p?.variantes.firstOrNull;
    return {'tienda': '${s.tienda!['nombre']}', 'prenda': p?.nombre ?? 'Jean recto índigo', 'talla': v?.talla ?? '30', 'color': v?.color ?? 'Índigo', 'precio': soles(p?.precioFinal ?? 129.9), 'enlace': s.enlaceWeb('prenda/…'), 'detalle': '1 × ${p?.nombre ?? 'Jean recto índigo'}, talla ${v?.talla ?? '30'}', 'total': soles(p?.precioFinal ?? 129.9), 'cliente': 'Lucía', 'pedido': '24', 'direccion': s.datosWeb().direccionCompleta, 'horario': s.web['horario'] as String? ?? 'Lunes a sábado de 10 a 20 h', 'documento': 'boleta B001-00000024', 'codigo': 'V3F92AC1'};
  }

  Future<void> _guardar() async {
    setState(() => error = _celularMal(numero) ? 'El celular tiene 9 dígitos y empieza en 9' : (numero.text.isEmpty ? 'Escribe el número de la tienda' : null));
    if (error != null) return;
    // Solo se guarda lo que la tienda cambió; lo demás sigue con el texto predeterminado.
    await s.guardarWeb({'whatsapp': numero.text, 'mensajes': {for (final m in mensajesWa) if (textos[m.clave]!.text.trim().isNotEmpty && textos[m.clave]!.text.trim() != m.texto.trim()) m.clave: textos[m.clave]!.text.trim()}});
    if (mounted) avisar(context, 'WhatsApp guardado');
  }

  @override
  Widget build(BuildContext context) {
    final sesion = Alcance.de(context);
    if (!sesion.gestionLista) return const SingleChildScrollView(child: FaltaGestion());
    final m = mensajesWa.firstWhere((m) => m.clave == abierto), t = textos[abierto]!, vista = redactar(abierto, _muestra, propios: {abierto: t.text});
    Widget lista(bool cliente, String titulo) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 6), child: Text(titulo, style: titular(15))),
      for (final x in mensajesWa.where((x) => x.delCliente == cliente)) Material(color: x.clave == abierto ? const Color(0xFFE4EEE8) : Colors.transparent, child: InkWell(onTap: () => setState(() => abierto = x.clave), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9), child: Dos(x.titulo, '${x.cuando}${textos[x.clave]!.text.trim() == x.texto.trim() ? '' : ', cambiado por ti'}')))),
    ]);
    final editor = Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(m.titulo, style: titular(19)), Text(m.delCliente ? 'Lo envía el cliente desde tu web. ${m.cuando}.' : 'Lo envías tú desde la gestión. ${m.cuando}.', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
      CampoTexto('Mensaje', t, lineas: 5, max: 900, alCambiar: (_) => setState(() {})), const SizedBox(height: 10),
      const Text('Toca un dato para ponerlo en el mensaje; se completa solo:', style: TextStyle(fontSize: 14, color: Tinte.tenue)), const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [for (final v in m.variables) ActionChip(label: Text(v), onPressed: () { final sel = t.selection, i = sel.isValid ? sel.start : t.text.length; t.value = TextEditingValue(text: t.text.replaceRange(i, sel.isValid ? sel.end : i, '{$v}'), selection: TextSelection.collapsed(offset: i + v.length + 2)); setState(() {}); }),
        if (t.text.trim() != m.texto.trim()) TextButton(onPressed: () => setState(() => t.text = m.texto), child: const Text('Volver al original'))]),
      const SizedBox(height: 18), const Text('Así llega', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8),
      Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: const Color(0xFFE7DFD5), borderRadius: BorderRadius.circular(10)), child: Align(alignment: Alignment.centerRight, child: Container(constraints: const BoxConstraints(maxWidth: 360), padding: const EdgeInsets.fromLTRB(12, 9, 12, 10), decoration: const BoxDecoration(color: Color(0xFFD9FDD3), borderRadius: BorderRadius.only(topLeft: Radius.circular(10), bottomLeft: Radius.circular(10), bottomRight: Radius.circular(10))), child: Text.rich(_negritas(vista), style: const TextStyle(fontSize: 15, height: 1.4))))),
    ]));
    return Pantalla(titulo: 'WhatsApp', nota: 'Pon el número de la tienda. Los mensajes ya están escritos y puedes ajustarlos.', acciones: [BotonEspera('Guardar', alTocar: _guardar)], hijos: [
      Hoja(hijo: Wrap(spacing: 14, runSpacing: 14, crossAxisAlignment: WrapCrossAlignment.start, children: [
        SizedBox(width: 280, child: CampoTexto('WhatsApp de la tienda', numero, teclado: TextInputType.phone, max: 9, formatos: soloDigitos, error: error, ayuda: 'Los 9 dígitos, sin +51', alCambiar: (_) => setState(() => error = null))),
        Padding(padding: const EdgeInsets.only(top: 4), child: OutlinedButton.icon(onPressed: numero.text.length != 9 ? null : () => s.abrir(enlaceWhatsapp(redactar('general', _muestra, propios: {'general': textos['general']!.text}), celular: numero.text)), icon: const IconoWhatsapp(t: 20, color: Color(0xFF1B7F4B)), label: const Text('Probar'))),
      ])),
      const SizedBox(height: 18),
      Hoja(relleno: 0, hijo: LayoutBuilder(builder: (_, c) {
        final l = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [lista(true, 'Los que envía el cliente'), lista(false, 'Los que envías tú'), const SizedBox(height: 10)]);
        return c.maxWidth < 760
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 0), child: Elegir('Mensaje', abierto, {for (final x in mensajesWa) x.clave: x.titulo}, (v) => setState(() => abierto = v!))), editor])
          : IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SizedBox(width: 320, child: DecoratedBox(decoration: const BoxDecoration(border: Border(right: BorderSide(color: Tinte.linea))), child: l)), Expanded(child: editor)]));
      })),
    ]);
  }

  TextSpan _negritas(String x) { final p = x.split('*'); return TextSpan(children: [for (final (i, y) in p.indexed) TextSpan(text: y, style: i.isOdd && i < p.length - 1 ? const TextStyle(fontWeight: FontWeight.w700) : null)]); }
}

// ---------- Entregas y pagos ----------
class WebEntregas extends StatefulWidget {
  const WebEntregas({super.key});
  @override
  State<WebEntregas> createState() => _WebEntregasState();
}

class _WebEntregasState extends State<WebEntregas> {
  late final Sesion s = Alcance.leer(context);
  late final yape = _c(s, 'yape'), plin = _c(s, 'plin'), titular_ = _c(s, 'titular_pago');
  late final cuentas = [for (final c in leerCuentas(s.web['cuenta_bancaria'])) _Cuenta(c)];
  late final gratis = TextEditingController(text: s.web['envio_gratis_desde'] == null ? '' : numero2(decimal(s.web['envio_gratis_desde'])));
  late int horas = entero(s.web['horas_reserva'] ?? 24);
  late bool emitir = s.web['emision_automatica'] != false;
  late String? localWeb = s.web['local_id'] as String? ?? s.locales.where((l) => l['principal'] == true).firstOrNull?['id'] as String?;
  late bool recojo = s.web['recojo'] != false, contraentrega = s.web['contraentrega'] == true, shalom = s.web['shalom'] == true, shalomCobra = s.web['shalom_costo'] != null;
  late final shalomCosto = TextEditingController(text: s.web['shalom_costo'] == null ? '' : numero2(decimal(s.web['shalom_costo']))), shalomPlazo = _c(s, 'shalom_plazo');
  late final zonas = [for (final z in listaDe(s.web['zonas_envio'])) (TextEditingController(text: '${z['nombre']}'), TextEditingController(text: numero2(decimal(z['costo']))), TextEditingController(text: '${z['plazo'] ?? ''}'))];

  Future<void> _guardar() async {
    if (_celularMal(yape) || _celularMal(plin)) { avisar(context, 'Yape y Plin van con un celular de 9 dígitos.', mal: true); setState(() {}); return; }
    if (cuentas.any((c) => cciMal(c.cci.text))) { avisar(context, 'El CCI tiene 20 dígitos.', mal: true); setState(() {}); return; }
    final z = [for (final (n, c, p) in zonas) if (n.text.trim().isNotEmpty) {'nombre': n.text.trim(), 'costo': leerMonto(c.text) ?? 0, 'plazo': p.text.trim()}];
    if (z.map((x) => '${x['nombre']}'.toLowerCase()).toSet().length != z.length) return avisar(context, 'Hay dos zonas con el mismo nombre.', mal: true);
    if (!recojo && z.isEmpty && !shalom) return avisar(context, 'Deja al menos una forma de entrega: recojo, una zona de envío o Shalom.', mal: true);
    if (shalom && shalomCobra && leerMonto(shalomCosto.text) == null) return avisar(context, 'Escribe cuánto cobras por el envío de Shalom. Si es gratis, pon 0.', mal: true);
    await s.guardarWeb({if (s.web.containsKey('emision_automatica')) 'emision_automatica': emitir,
      'yape': _n(yape), 'plin': _n(plin), 'titular_pago': _n(titular_), 'cuenta_bancaria': escribirCuentas(cuentas.map((c) => c.leer)), 'recojo': recojo, 'contraentrega': contraentrega, 'horas_reserva': horas, 'local_id': localWeb, 'zonas_envio': z, 'shalom': shalom, 'shalom_costo': shalom && shalomCobra ? leerMonto(shalomCosto.text) : null, 'shalom_plazo': _n(shalomPlazo), 'envio_gratis_desde': (leerMonto(gratis.text) ?? 0) > 0 ? leerMonto(gratis.text) : null});
    if (shalom) s.s.funcion('agencias', const {}).ignore();          // trae la lista de agencias si todavía no está
    if (mounted) avisar(context, 'Entregas y pagos guardados');
  }

  @override
  Widget build(BuildContext context) {
    if (!Alcance.de(context).gestionLista) return const SingleChildScrollView(child: FaltaGestion());
    return Pantalla(titulo: 'Entregas y pagos', nota: 'Lo que el cliente podrá elegir al pedir.', ancho: 900, acciones: [BotonEspera('Guardar', alTocar: _guardar)], hijos: [
      Hoja(titulo: 'Cómo entregas', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Interruptor('Recojo en la tienda', recojo, (v) => setState(() => recojo = v), nota: 'Sin costo'), const Divider(height: 26),
        const Text('Zonas de envío', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 10),
        for (final (i, z) in zonas.indexed) Padding(key: ObjectKey(z), padding: const EdgeInsets.only(bottom: 14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Campos([CampoTexto('Zona', z.$1, max: 60, pista: 'Lima Metropolitana'), CampoMonto('Costo', z.$2), CampoTexto('Demora', z.$3, max: 60, pista: '24 a 48 horas')], minimo: 170)), IconButton(tooltip: 'Quitar la zona', onPressed: () => setState(() => zonas.removeAt(i)), icon: const Icon(Icons.close))])),
        Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () => setState(() => zonas.add((TextEditingController(), TextEditingController(), TextEditingController()))), icon: const Icon(Icons.add, size: 19), label: const Text('Agregar zona'))),
        const Divider(height: 34),
        Interruptor('Envío por Shalom a todo el Perú', shalom, (v) => setState(() => shalom = v), nota: 'El cliente busca su agencia y recoge con su documento'),
        if (shalom) ...[
          const SizedBox(height: 14), const Text('Quién paga el envío', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8),
          Opciones(shalomCobra ? 'tienda' : 'destino', const {'destino': 'El cliente a Shalom, al recoger', 'tienda': 'Lo cobro en el pedido'}, (v) => setState(() => shalomCobra = v == 'tienda')), const SizedBox(height: 14),
          Campos([if (shalomCobra) CampoMonto('Costo del envío', shalomCosto, ayuda: 'El mismo para todo el país. 0 = gratis'), CampoTexto('Demora por Shalom', shalomPlazo, max: 60, pista: '2 a 4 días')], minimo: 200), const SizedBox(height: 8),
          const Text('Tú registras el paquete en Shalom y anotas aquí el número de orden y la clave. El cliente ve la clave solo cuando su pago está completo.', style: TextStyle(fontSize: 14, color: Tinte.tenue)),
          if (_n(yape) == null && _n(plin) == null && escribirCuentas(cuentas.map((c) => c.leer)) == null) const Padding(padding: EdgeInsets.only(top: 12), child: Aviso('Estos pedidos se pagan antes de salir. Tu web ofrecerá Shalom cuando tengas Yape, Plin, una cuenta bancaria o Culqi.')),
        ],
        if (zonas.isNotEmpty || shalom && shalomCobra) Padding(padding: const EdgeInsets.only(top: 16), child: Align(alignment: Alignment.centerLeft, child: SizedBox(width: 280, child: CampoMonto('Envío gratis desde', gratis, ayuda: 'Vacío = siempre se cobra')))),
      ])),
      if (shalom) ...const [SizedBox(height: 18), _Rastreo()],
      const SizedBox(height: 18),
      Hoja(titulo: 'Reserva de prendas', nota: 'Cuando entra un pedido, sus prendas se guardan y nadie más las puede comprar.', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Se guardan mientras paga', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8),
        Opciones(horas, {2: '2 horas', 6: '6 horas', 12: '12 horas', 24: '1 día', 48: '2 días', 72: '3 días', if (!const [2, 6, 12, 24, 48, 72].contains(horas)) horas: '$horas horas'}, (v) => setState(() => horas = v)), const SizedBox(height: 8),
        const Text('Si no paga a tiempo, vuelven solas a la venta. Desde que empiezas a preparar el pedido se guardan sin límite.', style: TextStyle(fontSize: 14, color: Tinte.tenue)),
        if (s.variosLocales) ...[const SizedBox(height: 18), Elegir('Local que despacha los pedidos', localWeb, {for (final l in s.locales) if (l['activo'] != false) '${l['id']}': '${l['nombre']}'}, (v) => setState(() => localWeb = v), ayuda: 'La web muestra el stock de este local')],
      ])),
      const SizedBox(height: 18),
      Hoja(titulo: 'Cómo te pagan', nota: 'El cliente ve estos datos al terminar su pedido y tú confirmas cuando el dinero llega.', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Campos([
          CampoTexto('Yape', yape, teclado: TextInputType.phone, max: 9, formatos: soloDigitos, error: _celularMal(yape) ? 'Son 9 dígitos' : null), CampoTexto('Plin', plin, teclado: TextInputType.phone, max: 9, formatos: soloDigitos, error: _celularMal(plin) ? 'Son 9 dígitos' : null),
          CampoTexto('A nombre de', titular_, max: 120, ayuda: 'Para que el cliente confirme antes de pagar'),
        ]), const SizedBox(height: 8),
        Wrap(spacing: 18, runSpacing: 14, children: [for (final m in const ['yape', 'plin']) _Qr(m)]), const Divider(height: 34),
        const Text('Cuentas para transferencias', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 4),
        const Text('El cliente copia el número con un toque. El CCI sirve para transferir desde otro banco.', style: TextStyle(fontSize: 14, color: Tinte.tenue)), const SizedBox(height: 12),
        for (final c in cuentas) Padding(key: ObjectKey(c), padding: const EdgeInsets.only(bottom: 14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Campos([
            Elegir<String>('Banco', c.banco, {for (final b in bancosPeru) b: b, if (c.banco.isNotEmpty && !bancosPeru.contains(c.banco)) c.banco: c.banco, '': 'Otro'}, (v) => setState(() => c.banco = v ?? '')),
            CampoTexto(c.banco.isEmpty ? 'Banco y número de cuenta' : 'Número de cuenta en soles', c.numero, max: 90), CampoTexto('CCI', c.cci, max: 30, teclado: TextInputType.number, error: cciMal(c.cci.text) ? 'Son 20 dígitos' : null),
          ], minimo: 200)), IconButton(tooltip: 'Quitar la cuenta', onPressed: () => setState(() => cuentas.remove(c)), icon: const Icon(Icons.delete_outline, size: 20)),
        ])),
        if (cuentas.length < 6) Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () => setState(() => cuentas.add(_Cuenta((banco: bancosPeru.firstWhere((b) => !cuentas.any((c) => c.banco == b), orElse: () => ''), numero: '', cci: '')))), icon: const Icon(Icons.add, size: 19), label: const Text('Agregar cuenta'))),
        const SizedBox(height: 12),
        if (s.web['yape_qr'] != null || s.web['plin_qr'] != null || s.web['yape'] != null || s.web['cuenta_bancaria'] != null) Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => context.go('/ventas/pagos'), icon: const Icon(Icons.phonelink_ring_outlined, size: 20), label: const Text('Hacer que los pagos se confirmen solos'))),
        Interruptor('Pago al recibir', contraentrega, (v) => setState(() => contraentrega = v), nota: 'El cliente paga cuando recibe o recoge'),
        const Divider(height: 24),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: emitir,
          onChanged: s.esAdmin && s.activa && s.web.containsKey('emision_automatica') ? (v) => setState(() => emitir = v!) : null,
          title: Text(s.personal ? 'Emitir la nota de venta al completar el pago' : 'Emitir la boleta o factura al completar el pago'),
          subtitle: Text(!s.web.containsKey('emision_automatica') ? 'La emisión automática está activa. Actualiza el servidor para poder desmarcarla.'
            : emitir ? 'El comprobante aparece en el pedido al completar el pago. Tú decides cuándo enviarlo por WhatsApp.'
            : 'El pago queda registrado. En Pedidos, toca Emitir comprobante cuando hayas revisado los datos.'),
        ),
      ])),
      const SizedBox(height: 18), const _Culqi(),
    ]);
  }
}

class _Cuenta {
  _Cuenta(Cuenta c) : banco = c.banco, numero = TextEditingController(text: c.numero), cci = TextEditingController(text: c.cci);
  String banco;
  final TextEditingController numero, cci;
  Cuenta get leer => (banco: banco, numero: numero.text, cci: cci.text);
}

/// Pago con tarjeta: cada tienda conecta su propia cuenta de Culqi y el dinero le llega directo.
class _Culqi extends StatefulWidget {
  const _Culqi();
  @override
  State<_Culqi> createState() => _CulqiState();
}

class _CulqiState extends State<_Culqi> {
  int vuelta = 0;

  Future<void> _conectar() async {
    final s = Alcance.leer(context), publica = TextEditingController(), secreta = TextEditingController();
    final ok = await abrirPanel<bool>(context, titulo: 'Conectar Culqi', ancho: 500, cuerpo: (_) => Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('En CulqiPanel entra a Desarrollo, API Keys y copia tus dos llaves. Prueba primero con las de pruebas.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 16),
      CampoTexto('Llave pública', publica, max: 80, pista: 'pk_test_…'), const SizedBox(height: 14), CampoClave('Llave secreta', secreta), const SizedBox(height: 8),
      const Text('La llave secreta se guarda cifrada. Nadie la vuelve a ver, ni en Percha.', style: TextStyle(fontSize: 14, color: Tinte.tenue)), const SizedBox(height: 18),
      BotonEspera('Comprobar y conectar', alTocar: () async { await s.s.funcion('culqi', {'accion': 'conectar', 'tienda_id': s.id, 'llave_publica': publica.text.trim(), 'llave_secreta': secreta.text.trim()}); if (c.mounted) Navigator.pop(c, true); }),
    ])));
    if (ok == true && mounted) { setState(() => vuelta++); avisar(context, 'Culqi conectado'); }
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Hoja(titulo: 'Tarjeta y Yape en línea, con Culqi', nota: 'El cliente paga en tu web y el pedido se confirma al instante, sin celular de por medio. Culqi cobra una comisión por venta.', hijo: Leer<List<Mapa>>(vuelta: vuelta, alto: 60, que: (s) => s.s.leer('pasarelas', campos: 'tienda_id,llave_publica,activa', iguales: {'tienda_id': s.id}), ver: (_, l, _) {
      final g = l.firstOrNull, pruebas = '${g?['llave_publica']}'.startsWith('pk_test_');
      if (g == null) return Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: s.activa ? _conectar : null, icon: const Icon(Icons.credit_card, size: 20), label: const Text('Conectar mi cuenta de Culqi')));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Aviso(pruebas ? 'Conectado en modo de pruebas: se paga con tarjetas de prueba y no se mueve dinero.' : 'Conectado. Tus clientes ya pueden pagar con tarjeta o Yape.', clase: pruebas ? 'alerta' : 'bien'), const SizedBox(height: 14),
        Text('Para que ningún pago se pierda si se corta el internet, crea en CulqiPanel un webhook de «charge.creation.succeeded» con esta dirección:', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 4), SelectableText('${Config.url}/functions/v1/percha-culqi?accion=aviso', style: const TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, children: [OutlinedButton(onPressed: _conectar, child: Text(pruebas ? 'Pasar a producción' : 'Cambiar llaves')), TextButton(style: TextButton.styleFrom(foregroundColor: Tinte.mal), onPressed: () async { if (await confirmar(context, titulo: '¿Desconectar Culqi?', texto: 'Tu web dejará de ofrecer pago con tarjeta.', si: 'Desconectar', peligro: true) && context.mounted && await intentar(context, () => s.s.rpc('culqi_quitar', {'p_tienda': s.id})) && mounted) setState(() => vuelta++); }, child: const Text('Desconectar'))]),
      ]);
    }));
  }
}

/// Cómo se enteran los pedidos de lo que pasa en Shalom.
class _Rastreo extends StatefulWidget {
  const _Rastreo();
  @override
  State<_Rastreo> createState() => _RastreoState();
}

class _RastreoState extends State<_Rastreo> {
  int vuelta = 0;

  Future<void> _conectar() async {
    final s = Alcance.leer(context), llave = TextEditingController();
    final ok = await abrirPanel<bool>(context, titulo: 'Rastrear con 17TRACK', ancho: 500, cuerpo: (_) => Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Conecta tu cuenta de 17TRACK para verificar los envíos aunque falten avisos del celular. Revisa el cupo disponible antes de activar el servicio.'), const SizedBox(height: 10),
      Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () => s.abrir(Uri.parse('https://api.17track.net/')), icon: const Icon(Icons.open_in_new, size: 18), label: const Text('Abrir 17TRACK'))), const SizedBox(height: 14),
      const Text('Dentro de tu cuenta entra a Settings (Configuración), copia tu llave de seguridad y pégala aquí.'), const SizedBox(height: 14),
      CampoClave('Llave de 17TRACK', llave), const SizedBox(height: 8),
      const Text('Se guarda cifrada y nadie la vuelve a ver. A 17TRACK solo le llega el número de orden de Shalom, sin datos de tus clientes.', style: TextStyle(fontSize: 14, color: Tinte.tenue)), const SizedBox(height: 18),
      BotonEspera('Comprobar y activar', alTocar: () async { await s.s.funcion('rastreo', {'accion': 'conectar', 'tienda_id': s.id, 'llave': llave.text.trim()}); if (c.mounted) Navigator.pop(c, true); }),
    ])));
    if (ok == true && mounted) { setState(() => vuelta++); avisar(context, '17TRACK activado'); }
  }

  void _otra() { if (mounted) setState(() => vuelta++); }

  /// El camino gratuito: Percha Cobros abre Shalom con la cuenta de la tienda y mira el estado de cada envío.
  Widget _celular(Sesion s, List<Mapa> telefonos) {
    if (telefonos.isEmpty) { return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Con tu cuenta de Shalom Pro, Percha Cobros mira en tu celular el estado de cada envío y mueve los pedidos. No se paga.'), const SizedBox(height: 12),
      FilledButton.icon(onPressed: s.activa ? () async { await vincularCelular(context); _otra(); } : null, icon: const Icon(Icons.phonelink_ring_outlined, size: 20), label: const Text('Vincular celular')),
    ]); }
    final conCuenta = [for (final f in telefonos) if (f['shalom_cuenta_at'] != null) f], leen = [for (final f in telefonos) if (f['shalom_at'] != null) f];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
      if (conCuenta.isEmpty) Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Falta conectar tu cuenta en ${telefonos.length == 1 ? '${telefonos.first['nombre']}' : 'uno de tus celulares'}:', style: const TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8),
        for (final (i, t) in const ['Actualiza Percha Cobros a la versión 1.5.', 'Ábrela, toca «Conectar mi cuenta de Shalom» y entra con tu cuenta de Shalom Pro.', 'Desde ahí se revisan solos, varias veces al día y cada vez que abres la app.'].indexed) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 24, child: Text('${i + 1}.')), Expanded(child: Text(t))])),
        const SizedBox(height: 8), Wrap(spacing: 10, runSpacing: 10, children: [FilledButton.icon(onPressed: () => s.abrir(Uri.parse(paginaApp)), icon: const Icon(Icons.open_in_new, size: 18), label: const Text('Actualizar la app')), OutlinedButton(onPressed: _otra, child: const Text('Ya la conecté'))]),
      ]),
      for (final f in conCuenta) Aviso('Última revisión en Shalom con ${f['nombre']}: ${momento(f['shalom_cuenta_at'])}. Se revisa solo varias veces al día. Para hacerlo ya, abre Percha Cobros.', clase: 'bien'),
      for (final f in leen) enContacto(f['shalom_at']) ? Aviso('${f['nombre']} también lee los avisos de Shalom. Último contacto: ${momento(f['shalom_at'])}.', clase: 'bien') : Aviso('${f['nombre']} dejó de leer los avisos de Shalom el ${momento(f['shalom_at'])}. Revisa que esté encendido, con internet y con Percha Cobros sin ahorro de batería.'),
    ]);
  }

  /// 17TRACK, solo para quien ya lo tenía: Shalom ahora pide cuenta para rastrear y ya no se ofrece.
  Widget _con17track(BuildContext context, Sesion s, Mapa r) {
    final quedan = r['restantes'] == null ? null : entero(r['restantes']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Aviso(r['error'] != null ? '${r['error']}.' : '17TRACK activado. Se revisa cada media hora${r['leido_at'] == null ? '' : '; la última, el ${momento(r['leido_at'])}'}.', clase: r['error'] != null ? 'alerta' : 'bien'),
      if (quedan != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(quedan == 1 ? 'Te queda 1 envío en 17TRACK.' : 'Te quedan $quedan envíos en 17TRACK.', style: TextStyle(color: quedan < 10 ? Tinte.mal : Tinte.tenue))), const SizedBox(height: 14),
      Wrap(spacing: 10, runSpacing: 10, children: [OutlinedButton(onPressed: _conectar, child: const Text('Cambiar llave')), TextButton(style: TextButton.styleFrom(foregroundColor: Tinte.mal), onPressed: () async { if (await confirmar(context, titulo: '¿Apagar 17TRACK?', texto: 'Seguirás revisando tus envíos con Percha Cobros.', si: 'Apagar', peligro: true) && context.mounted && await intentar(context, () => s.s.rpc('rastreo_desconectar', {'p_tienda': s.id})) && mounted) setState(() => vuelta++); }, child: const Text('Apagar'))]),
    ]);
  }

  @override
  Widget build(BuildContext context) => Hoja(titulo: 'Rastreo de Shalom', nota: 'Al revisar tus envíos en Percha Cobros, tus pedidos y el ticket de cada cliente se actualizan. También puedes marcar la llegada en Pedidos.', hijo: Leer<(List<Mapa>, List<Mapa>)>(vuelta: vuelta, alto: 60, que: (s) async {
    final l = await Future.wait([s.s.leer('telefonos_pago', campos: columnasTelefono, iguales: {'tienda_id': s.id, 'activo': true}, orden: 'created_at'), s.s.leer('rastreos', campos: 'tienda_id,restantes,error,leido_at', iguales: {'tienda_id': s.id})]);
    return ([for (final f in l[0]) if (f['vinculado_at'] != null) f], l[1]);
  }, ver: (c, d, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_celular(Alcance.de(c), d.$1), if (d.$2.isNotEmpty) ...[const Divider(height: 30), _con17track(c, Alcance.de(c), d.$2.first)]])));
}

/// El QR que descargas de tu Yape o de tu banco.
class _Qr extends StatelessWidget {
  const _Qr(this.medio);
  final String medio;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), ruta = s.web['${medio}_qr'] as String?, n = nombresMedio[medio]!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('QR de $n', style: const TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8),
      Container(width: 168, height: 168, padding: const EdgeInsets.all(8), alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Tinte.linea), borderRadius: BorderRadius.circular(10)), child: ruta == null ? const Icon(Icons.qr_code_2, size: 60, color: Tinte.linea) : Image.network(Archivos.url(ruta), fit: BoxFit.contain, semanticLabel: 'Tu QR de $n', errorBuilder: (_, _, _) => const Text('No cargó', style: TextStyle(color: Tinte.tenue)))), const SizedBox(height: 6),
      Row(mainAxisSize: MainAxisSize.min, children: [
        OutlinedButton(onPressed: () => intentar(context, () async { final r = await subirImagenes(s, carpeta: 'web', lado: 900, varias: false, transparente: true); if (r.isNotEmpty) await s.guardarWeb({'${medio}_qr': r.first}); }), child: Text(ruta == null ? 'Subir QR' : 'Cambiar')),
        if (ruta != null) TextButton(onPressed: () => intentar(context, () => s.guardarWeb({'${medio}_qr': null})), child: const Text('Quitar')),
      ]),
    ]);
  }
}

// ---------- Datos y redes ----------
class WebDatos extends StatefulWidget {
  const WebDatos({super.key});
  @override
  State<WebDatos> createState() => _WebDatosState();
}

class _WebDatosState extends State<WebDatos> {
  late final Sesion s = Alcance.leer(context);
  late final ig = _c(s, 'instagram'), fb = _c(s, 'facebook'), tt = _c(s, 'tiktok'), horario = _c(s, 'horario'), cambios = _c(s, 'cambios');
  late bool precios = s.web['mostrar_precios'] != false;

  String? _red(TextEditingController t) { final x = t.text.trim().replaceFirst(RegExp(r'^https?://(www\.)?[^/]+/'), '').replaceAll(RegExp(r'^@|/+$'), '').split('?').first; return x.isEmpty ? null : x; }

  @override
  Widget build(BuildContext context) {
    final sesion = Alcance.de(context), logo = sesion.web['logo_path'] as String?;
    if (!sesion.gestionLista) return const SingleChildScrollView(child: FaltaGestion());
    return Pantalla(titulo: 'Datos y redes', ancho: 900, acciones: [BotonEspera('Guardar', alTocar: () async {
      await s.guardarWeb({'instagram': _red(ig), 'facebook': _red(fb), 'tiktok': _red(tt), 'horario': _n(horario), 'cambios': _n(cambios), 'mostrar_precios': precios});
      if (context.mounted) avisar(context, 'Datos guardados');
    })], hijos: [
      Hoja(titulo: 'Logo', nota: 'Sale en tu web y en los comprobantes impresos.', hijo: Wrap(spacing: 16, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Container(width: 210, height: 96, padding: const EdgeInsets.all(10), decoration: BoxDecoration(border: Border.all(color: Tinte.linea), borderRadius: BorderRadius.circular(8)), child: logo == null ? Center(child: Text('${sesion.tienda!['nombre']}', textAlign: TextAlign.center, style: titular(20))) : Image.network(Archivos.url(logo), fit: BoxFit.contain, semanticLabel: 'Logo de la tienda')),
        OutlinedButton.icon(onPressed: () => cambiarLogo(context), icon: const Icon(Icons.upload_outlined, size: 20), label: Text(logo == null ? 'Subir logo' : 'Cambiar logo')), if (logo != null) TextButton(onPressed: () => intentar(context, () => s.guardarWeb({'logo_path': null})), child: const Text('Quitar')),
        if (logo != null && sesion.web['borrador'] != null) BotonEspera('Usar sus colores en mi web', icono: Icons.palette_outlined, tenue: true, alTocar: () => proponerColores(context, logo)),
      ])), const SizedBox(height: 18),
      const AjustesMapa(), const SizedBox(height: 18),
      Hoja(titulo: 'La tienda', hijo: Campos([CampoTexto('Horario', horario, max: 200, pista: 'Lunes a sábado de 10 a 20 h'), Ancho(CampoTexto('Cambios y devoluciones', cambios, lineas: 4, max: 1500, ayuda: 'Vacío = se muestra un texto general según tu política de cambios')), Ancho(Interruptor('Mostrar precios en la web', precios, (v) => setState(() => precios = v), nota: 'Si lo apagas, el cliente consulta por WhatsApp y no puede pedir en línea'))])), const SizedBox(height: 18),
      Hoja(titulo: 'Redes', nota: 'Pega el enlace o escribe tu usuario.', hijo: Campos([CampoTexto('Instagram', ig, prefijo: '@'), CampoTexto('Facebook', fb), CampoTexto('TikTok', tt, prefijo: '@')])),
    ]);
  }
}
