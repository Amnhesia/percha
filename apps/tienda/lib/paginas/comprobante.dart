import 'package:comun/comprobante_pdf.dart' deferred as pdf;
import 'package:comun/comun.dart';
import 'package:comun/descarga.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../control.dart';
import '../marco_web.dart';

/// El comprobante que recibe el cliente por WhatsApp o correo. Funciona aunque la web de la tienda no esté publicada.
class PaginaComprobante extends StatefulWidget {
  const PaginaComprobante(this.token, {super.key});
  final String token;
  @override
  State<PaginaComprobante> createState() => _PaginaComprobanteState();
}

class _PaginaComprobanteState extends State<PaginaComprobante> {
  late Future<Object?> f;
  bool listo = false, armando = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (listo) return;
    listo = true;
    f = Alcance.de(context).rpc('comprobante_publico', {'p_token': widget.token});
  }

  Future<void> _pdf(Mapa d, bool ticket) async {
    setState(() => armando = true);
    try {
      await pdf.loadLibrary();
      final l = [await rootBundle.load('packages/comun/letras/Archivo-Regular.ttf'), await rootBundle.load('packages/comun/letras/Archivo-Bold.ttf')];
      Uint8List? logo;
      final ruta = (d['emisor'] as Map)['logo_path'] as String?;
      if (ruta != null) {
        final r = await http.get(Uri.parse(Archivos.url(ruta)));
        if (r.statusCode == 200 && !ruta.endsWith('.webp')) logo = r.bodyBytes;
      }
      final b = await pdf.comprobantePdf(d, ticket: ticket, letras: pdf.LetrasPdf(l[0], l[1]), logo: logo);
      final c = d['comprobante'] as Map;
      descargar(b, '${numeroComprobante(c['serie'], c['numero'])}.pdf', 'application/pdf');
    } catch (_) {
      if (mounted) avisar(context, 'No se pudo armar el PDF. Intenta de nuevo.');
    }
    if (mounted) setState(() => armando = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), s = Estilo(const Tema());
    return Theme(data: s.material, child: Scaffold(body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: FutureBuilder(future: f, builder: (context, r) {
      if (r.connectionState != ConnectionState.done) return Text('Buscando tu comprobante', style: s.cuerpo(t: 18));
      if (r.data == null) return Text(r.hasError ? '${r.error}' : 'No encontramos este comprobante. Revisa que el enlace esté completo.', style: s.cuerpo(t: 18));
      final d = Mapa.from(r.data! as Map), x = d['comprobante'] as Map, e = d['emisor'] as Map, sunat = x['tipo'] != 'NV';
      tituloPagina('${nombresTipo[x['tipo']]} ${numeroComprobante(x['serie'], x['numero'])}');
      final estado = switch ('${x['estado']}') { 'aceptado' => Config.demo ? 'Aceptación simulada, no se envió a SUNAT' : 'Aceptado por SUNAT', 'anulado' => 'Anulado', 'rechazado' => 'No válido', 'anulando' => 'En anulación', 'registrado' => 'Nota de venta', _ => 'En envío a SUNAT' };
      return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('${e['nombre']}', style: s.titulo('S')), if (sunat) Text('${e['razon_social']}, RUC ${e['ruc']}', style: s.cuerpo(t: 15, color: s.tenue)), const SizedBox(height: 26),
        Text('${nombresTipo[x['tipo']]}', style: s.cuerpo(t: 17)), Text(numeroComprobante(x['serie'], x['numero']), style: s.titulo('M')), const SizedBox(height: 8),
        Text(soles(decimal(x['total'])), style: s.titulo('L')), const SizedBox(height: 8),
        Text('${fecha(DateTime.parse('${x['fecha_emision']}T00:00:00Z'))}, ${x['cliente_nombre']}', style: s.cuerpo()), Text(estado, style: s.cuerpo(peso: 700)),
        if (x['entorno'] == 'beta' && sunat) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Comprobante de prueba, sin valor tributario.', style: s.cuerpo(t: 15, color: s.primario))),
        const SizedBox(height: 24),
        Wrap(spacing: 10, runSpacing: 10, children: [
          FilledButton.icon(onPressed: armando ? null : () => _pdf(d, false), icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(armando ? 'Preparando' : 'Descargar PDF')),
          OutlinedButton(onPressed: armando ? null : () => _pdf(d, true), child: const Text('Ticket')),
          if (sunat && x['xml_path'] != null) OutlinedButton(onPressed: () => c.abrir(Uri.parse('${Config.url}/functions/v1/percha-archivo-cpe?token=${widget.token}&tipo=xml')), child: const Text('XML')),
          if (sunat && x['cdr_path'] != null) OutlinedButton(onPressed: () => c.abrir(Uri.parse('${Config.url}/functions/v1/percha-archivo-cpe?token=${widget.token}&tipo=cdr')), child: const Text('Constancia SUNAT')),
        ]),
        const SizedBox(height: 28),
        for (final i in listaDe(d['items'])) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Text('${i['cantidad']} × ${i['descripcion']}', style: s.cuerpo(t: 15))), Text(soles(decimal(i['total'])), style: s.cuerpo(t: 15, peso: 600))])),
        const SizedBox(height: 24), if (!c.unica || c.datos != null) TextButton(onPressed: () => context.go(c.unica ? '/' : '/${e['slug']}'), child: Text('Ir a la tienda ${e['nombre']}')),
      ]);
    }))))));
  }
}

class PaginaBuscarComprobante extends StatefulWidget {
  const PaginaBuscarComprobante({super.key});
  @override
  State<PaginaBuscarComprobante> createState() => _PaginaBuscarComprobanteState();
}

class _PaginaBuscarComprobanteState extends State<PaginaBuscarComprobante> {
  String tipo = '03';
  final numero = TextEditingController(), total = TextEditingController();
  DateTime? dia;
  String? error;
  bool buscando = false;
  @override
  void dispose() { numero.dispose(); total.dispose(); super.dispose(); }

  Future<void> buscar(Control c) async {
    final m = RegExp(r'^([A-Za-z]\w{3})\s*-\s*0*(\d{1,8})$').firstMatch(numero.text.trim()), t = leerMonto(total.text);
    if (m == null) return setState(() => error = 'Escribe la serie y el número como aparecen: B001-123');
    if (dia == null || t == null) return setState(() => error = 'Completa la fecha y el total');
    setState(() { error = null; buscando = true; });
    try {
      final r = await c.rpc('buscar_comprobante', {'p_clave': c.datos!.slug, 'p_tipo': tipo, 'p_serie': m.group(1), 'p_numero': int.parse(m.group(2)!), 'p_fecha': fechaIso(dia!), 'p_total': t});
      if (!mounted) return;
      r == null ? setState(() => error = 'No hay un comprobante con esos datos. Revísalos en tu ticket.') : context.go('/cpe/$r');
    } on ErrorServidor catch (e) { if (mounted) setState(() => error = e.mensaje); }
    if (mounted) setState(() => buscando = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), s = c.estilo;
    return MarcoWeb(titulo: 'Busca tu comprobante', hijo: Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Busca tu comprobante', style: s.titulo('L', disponible: 520)), const SizedBox(height: 10), Text('Escribe los datos tal como salen en tu ticket.', style: s.cuerpo(t: 17)), const SizedBox(height: 22),
      SegmentedButton<String>(segments: const [ButtonSegment(value: '03', label: Text('Boleta')), ButtonSegment(value: '01', label: Text('Factura')), ButtonSegment(value: '07', label: Text('Nota'))], selected: {tipo}, showSelectedIcon: false, onSelectionChanged: (v) => setState(() => tipo = v.first)), const SizedBox(height: 16),
      TextField(controller: numero, decoration: const InputDecoration(labelText: 'Serie y número', hintText: 'B001-123')), const SizedBox(height: 14),
      OutlinedButton.icon(onPressed: () async { final h = DateTime.now(); final x = await showDatePicker(context: context, firstDate: DateTime(2020), lastDate: h, initialDate: dia ?? h); if (x != null) setState(() => dia = x); }, icon: const Icon(Icons.event_outlined), label: Text(dia == null ? 'Fecha de emisión' : fecha(dia!))), const SizedBox(height: 14),
      TextField(controller: total, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Total', prefixText: 'S/ '), onSubmitted: (_) => buscar(c)),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(error!, style: s.cuerpo(color: Theme.of(context).colorScheme.error))), const SizedBox(height: 20),
      FilledButton(onPressed: buscando ? null : () => buscar(c), child: const Text('Buscar')),
    ]))));
  }
}
