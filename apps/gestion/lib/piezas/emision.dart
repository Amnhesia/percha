/// Lo que pasa con un comprobante después de crearlo: SUNAT, impresión y envío por WhatsApp.
library;

import 'package:comun/comun.dart';
import 'package:comun/comprobante_pdf.dart';
import 'package:comun/descarga.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import 'comunes.dart';

Impresion disenoCpe(Sesion s) => Impresion.de(s.tienda?['impresion']);
Future<LetrasPdf> letrasPdf([Impresion diseno = const Impresion()]) => LetrasPdf.cargar(diseno, rootBundle.load);

/// El logo para imprimir. El PDF no acepta WebP; sin logo igual sale el comprobante.
Future<Uint8List?> bajarLogo(String? ruta) async {
  if (ruta == null || ruta.endsWith('.webp')) return null;
  try {
    final f = await http.get(Uri.parse(Archivos.url(ruta))).timeout(const Duration(seconds: 8));
    return f.statusCode == 200 ? f.bodyBytes : null;
  } catch (_) { return null; }
}

/// Lo que necesita un ticket interno (separación, constancia) para salir con el diseño de la tienda.
Future<({Impresion diseno, LetrasPdf letras, Uint8List? logo})> disenoTicket(Sesion s) async {
  final d = disenoCpe(s);
  return (diseno: d, letras: await letrasPdf(d), logo: d.conLogo ? await bajarLogo(d.logo ?? s.web['logo_path'] as String?) : null);
}

/// Pone en [emisor] la dirección de la web de la tienda, sin «https://».
Mapa conWeb(Sesion s, Mapa emisor) => {...emisor, 'web': s.enlaceWeb().replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'/$'), '')};

Future<Uint8List> pdfDe(Sesion s, String token, {required bool ticket}) async {
  final r = await s.s.rpc('comprobante_publico', {'p_token': token});
  if (r == null) throw ErrorServidor('El comprobante no existe.');
  final d = Mapa.from(r as Map), e = d['emisor'] = conWeb(s, Mapa.from(d['emisor'] as Map)), i = Impresion.de(e['impresion']);
  return comprobantePdf(d, ticket: ticket, letras: await letrasPdf(i), logo: i.conLogo ? await bajarLogo(i.logo ?? e['logo_path'] as String?) : null);
}

Future<void> imprimir(BuildContext c, Mapa comp, {required bool ticket}) => intentar(c, () async {
  final s = Alcance.leer(c);
  try {
    imprimirPdf(await pdfDe(s, comp['token'] as String, ticket: ticket), nombre: '${numeroComprobante(comp['serie'], comp['numero'])}.pdf');
  } on ErrorServidor {
    rethrow;
  } catch (_) {
    throw ErrorServidor('No se pudo armar el PDF. Intenta de nuevo.');
  }
});

Future<void> bajarPdf(BuildContext c, Mapa comp) => intentar(c, () async =>
    descargar(await pdfDe(Alcance.leer(c), comp['token'] as String, ticket: false), '${numeroComprobante(comp['serie'], comp['numero'])}.pdf', 'application/pdf'));

String enlaceArchivo(Mapa comp, String tipo) => '${Config.url}/functions/v1/percha-archivo-cpe?token=${comp['token']}&tipo=$tipo';

String nombreDocumento(Mapa c) => '${nombresTipo['${c['tipo']}']!.toLowerCase()} ${numeroComprobante(c['serie'], c['numero'])}';

/// Abre WhatsApp con el mensaje ya escrito. Si no hay celular del cliente, lo pide.
Future<void> enviarComprobante(BuildContext c, Mapa comp, {String? celular}) async {
  final s = Alcance.leer(c);
  var n = celular;
  if (n == null && comp['cliente_id'] != null) {
    try {
      n = (await s.s.leer('clientes', campos: 'telefono', iguales: {'id': comp['cliente_id']})).firstOrNull?['telefono'] as String?;
    } on ErrorServidor {/* se pide a mano */}
  }
  if (!c.mounted) return;
  final anonimo = '${comp['cliente_tipo_doc']}' == '0' && comp['cliente_nombre'] == 'Cliente varios';
  await mandarWhatsapp(c, titulo: 'Enviar ${nombresTipo['${comp['tipo']}']!.toLowerCase()}', celular: n,
    mensaje: s.redactarWa('comprobante', {'cliente': anonimo ? null : _primerNombre('${comp['cliente_nombre']}', '${comp['cliente_tipo_doc']}'), 'documento': nombreDocumento(comp), 'total': soles(decimal(comp['total'])), 'enlace': s.enlaceWeb('cpe/${comp['token']}')}));
}

/// En el padrón las personas van "APELLIDOS NOMBRES": para saludar no se recorta, solo se ordena la mayúscula.
String _primerNombre(String n, String tipo) => tipo == '6' ? n : n.toLowerCase().split(' ').map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1)).join(' ');

/// Muestra el mensaje antes de abrir WhatsApp: se puede ajustar y poner el celular.
Future<void> mandarWhatsapp(BuildContext c, {required String titulo, required String mensaje, String? celular}) {
  final s = Alcance.leer(c);
  final limpio = (celular ?? '').replaceAll(RegExp(r'\D'), '');
  final n = TextEditingController(text: limpio.length > 9 && limpio.startsWith('51') ? limpio.substring(2) : limpio), t = TextEditingController(text: mensaje.replaceAll('Hola, .', 'Hola.'));
  String? error;
  return abrirPanel(c, titulo: titulo, ancho: 480, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    CampoTexto('Celular del cliente', n, teclado: TextInputType.phone, max: 9, formatos: soloDigitos, error: error, ayuda: 'Si lo dejas vacío, eliges el chat en WhatsApp', foco: n.text.isEmpty),
    const SizedBox(height: 14),
    CampoTexto('Mensaje', t, lineas: 6),
    const SizedBox(height: 18),
    FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B7F4B)), icon: const IconoWhatsapp(t: 20), label: const Text('Abrir WhatsApp'), onPressed: () {
      if (n.text.isNotEmpty && !RegExp(r'^9\d{8}$').hasMatch(n.text)) return pintar(() => error = 'El celular tiene 9 dígitos y empieza en 9');
      Navigator.pop(c);
      s.abrir(enlaceWhatsapp(t.text, celular: n.text));
    }),
  ])));
}

/// Envía a SUNAT. Nunca lanza: si algo falla, el comprobante queda en la cola y se reintenta solo.
Future<Mapa> enviarSunat(Sesion s, String id) async {
  try {
    return await s.s.funcion('sunat', {'accion': 'enviar', 'comprobante_id': id});
  } on ErrorServidor catch (e) {
    return {'estado': 'emitido', 'mensaje': e.mensaje};
  }
}

/// Resultado de una venta o devolución, con el estado de SUNAT en vivo.
Future<void> mostrarEmitido(BuildContext c, Mapa comp, {double vuelto = 0, String? vale, String? celular, String titulo = 'Venta registrada'}) => abrirPanel(c, titulo: titulo, ancho: 460, cuerpo: (_) => _Emitido(comp, vuelto, vale, celular));

class _Emitido extends StatefulWidget {
  const _Emitido(this.comp, this.vuelto, this.vale, this.celular);
  final Mapa comp;
  final double vuelto;
  final String? vale, celular;
  @override
  State<_Emitido> createState() => _EmitidoState();
}

class _EmitidoState extends State<_Emitido> {
  Mapa? sunat;
  bool get interno => widget.comp['tipo'] == 'NV';
  @override
  void initState() {
    super.initState();
    final s = Alcance.leer(context);
    if (!interno && s.tienda!['sunat_envio_automatico'] != false && widget.comp['estado'] == 'emitido') {
      enviarSunat(s, widget.comp['id'] as String).then((r) { if (mounted) setState(() => sunat = r); });
    } else {
      sunat = {'estado': widget.comp['estado'], 'mensaje': interno ? null : 'Envíalo desde Ventas cuando quieras.'};
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.comp, s = Alcance.leer(context), e = sunat?['estado'];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(numeroComprobante(c['serie'], c['numero']), style: titular(26)),
      Text('${nombresTipo['${c['tipo']}']} por ${soles(decimal(c['total']))}', style: const TextStyle(fontSize: 17, color: Tinte.tenue, fontFeatures: cifras)),
      const SizedBox(height: 14),
      if (widget.vuelto > 0) Padding(padding: const EdgeInsets.only(bottom: 14), child: Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Tinte.qolle, borderRadius: BorderRadius.circular(8)),
        child: Row(children: [const Expanded(child: Text('Da de vuelto', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600))), Text(soles(widget.vuelto), style: titular(26))]))),
      if (widget.vale != null) Padding(padding: const EdgeInsets.only(bottom: 14), child: Aviso('Vale ${widget.vale} por ${soles(decimal(c['total']))}. Sirve para pagar en Vender.', clase: 'bien', icono: Icons.confirmation_number_outlined, accion: TextButton(onPressed: () => mandarWhatsapp(context, titulo: 'Enviar el vale', celular: widget.celular,
        mensaje: s.redactarWa('vale', {'cliente': c['cliente_tipo_doc'] == '0' ? null : '${c['cliente_nombre']}', 'total': soles(decimal(c['total'])), 'codigo': widget.vale})), child: const Text('Enviar por WhatsApp')))),
      if (interno) const Aviso('Nota de venta interna: no va a SUNAT.', clase: 'info')
      else if (sunat == null) const Row(children: [SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4)), SizedBox(width: 10), Text('Enviando a SUNAT')])
      else if (e == 'aceptado') Aviso(Config.demo ? 'Aceptación simulada: en la demostración nada se envía a SUNAT.' : 'Aceptado por SUNAT${s.beta ? ' en el entorno de pruebas' : ''}.', clase: 'bien')
      else if (e == 'rechazado') Aviso('SUNAT lo rechazó: ${sunat!['mensaje'] ?? ''} Corrígelo desde Ventas.', clase: 'mal')
      else Aviso('Queda por enviar. ${sunat!['mensaje'] ?? 'Se intentará de nuevo en unos minutos.'}'),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(child: BotonEspera('Ticket', tenue: true, icono: Icons.receipt_long_outlined, alTocar: () => imprimir(context, c, ticket: true))), const SizedBox(width: 10),
        Expanded(child: BotonEspera('Hoja ${disenoCpe(s).hoja}', tenue: true, icono: Icons.print_outlined, alTocar: () => imprimir(context, c, ticket: false))),
      ]),
      const SizedBox(height: 10),
      OutlinedButton.icon(onPressed: () => enviarComprobante(context, c, celular: widget.celular), icon: const IconoWhatsapp(t: 20, color: Color(0xFF1B7F4B)), label: const Text('Enviar por WhatsApp')),
      const SizedBox(height: 10),
      FilledButton(autofocus: true, onPressed: () => Navigator.pop(context), child: const Text('Listo')),
    ]);
  }
}
