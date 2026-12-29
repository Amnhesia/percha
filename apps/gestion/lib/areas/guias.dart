/// Guías de remisión: el documento que acompaña a las prendas cuando van de un local a otro o a la casa del cliente.
library;

import 'dart:math';
import 'dart:typed_data';

import 'package:comun/comun.dart';
import 'package:comun/descarga.dart';
import 'package:comun/guia_pdf.dart';
import 'package:material_ui/material_ui.dart';

import '../piezas/cliente.dart';
import '../piezas/comunes.dart';
import '../piezas/emision.dart' show enlaceArchivo, letrasPdf;
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import 'ajustes.dart' show CampoDistrito;

const _estados = {'prueba': ('Práctica', 'info'), 'emitido': ('Por enviar', 'alerta'), 'enviado': ('En SUNAT', 'alerta'), 'aceptado': ('Aceptada', 'bien'), 'rechazado': ('Rechazada', 'mal')};
Estado _estado(Mapa g) { final (t, c) = _estados['${g['estado']}']!; return Estado(t, c); }

class PantallaGuias extends StatefulWidget {
  const PantallaGuias({super.key});
  @override
  State<PantallaGuias> createState() => _PantallaGuiasState();
}

class _PantallaGuiasState extends State<PantallaGuias> {
  int vuelta = 0;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Pantalla(titulo: 'Guías de remisión', nota: 'Acompañan a las prendas en la calle. Se hacen desde una boleta o factura, o desde un traslado.', hijos: [
      if (s.personal) const Hoja(hijo: Vacio(texto: 'Las guías son para tiendas con RUC.')) else ...[
        if (s.beta) const Padding(padding: EdgeInsets.only(bottom: 14), child: Aviso('Estás en pruebas. SUNAT no tiene servidor de pruebas para guías: puedes practicar, pero no se envían ni sirven para trasladar.', clase: 'info')),
        Leer<List<Mapa>>(vuelta: vuelta, que: (s) => s.s.leer('guias', iguales: {'tienda_id': s.id, 'entorno': s.tienda!['sunat_entorno']}, orden: 'created_at', desc: true, limite: 200), ver: (_, l, _) => Hoja(relleno: 0, hijo: l.isEmpty
          ? const Vacio(silueta: 'casaca', texto: 'Todavía no hay guías. Abre una boleta o factura en Ventas, o un traslado en Prendas, y toca «Guía de remisión».')
          : Column(children: [for (final g in l) Fila(alTocar: () async { await verGuia(context, g['id'] as String); if (mounted) setState(() => vuelta++); }, celdas: [
              Dos(numeroComprobante(g['serie'], g['numero']), momento(g['created_at'])), Dos(g['motivo'] == '04' ? '${(g['partida'] as Map)['local']} a ${(g['llegada'] as Map)['local']}' : '${(g['destinatario'] as Map)['nombre']}', g['motivo'] == '04' ? 'Entre locales' : 'Venta'), Text('${g['unidades']} ${g['unidades'] == 1 ? 'prenda' : 'prendas'}'), Align(alignment: Alignment.centerLeft, child: _estado(g)),
            ], despues: const Icon(Icons.chevron_right, color: Tinte.tenue))]))),
      ],
    ]);
  }
}

String _nuevaClave() {
  final r = Random.secure(), b = [for (var i = 0; i < 16; i++) r.nextInt(256)];
  b[6] = b[6] & 0x0f | 0x40; b[8] = b[8] & 0x3f | 0x80;
  final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// Si ya hay una guía de esa venta o de ese traslado, la abre. Si no, la prepara.
Future<void> guiaDe(BuildContext c, {Mapa? comprobante, Mapa? traslado}) async {
  final s = Alcance.leer(c);
  List<Mapa> hay = const [];
  if (!await intentar(c, () async => hay = await s.s.leer('guias', campos: 'id,estado', iguales: {if (comprobante != null) 'comprobante_id': comprobante['id'] else 'traslado_id': traslado!['id'], 'entorno': s.tienda!['sunat_entorno']}, orden: 'created_at', desc: true)) || !c.mounted) return;
  final vale = hay.where((g) => g['estado'] != 'rechazado').firstOrNull;
  if (vale != null) return verGuia(c, vale['id'] as String);
  final id = await abrirPanel<String>(c, titulo: 'Guía de remisión', ancho: 560, cuerpo: (_) => _Nueva(comprobante, traslado));
  if (id != null && c.mounted) await verGuia(c, id, enviar: true);
}

class _Nueva extends StatefulWidget {
  const _Nueva(this.comprobante, this.traslado);
  final Mapa? comprobante, traslado;
  @override
  State<_Nueva> createState() => _NuevaState();
}

class _NuevaState extends State<_Nueva> {
  late final direccion = TextEditingController(text: '${widget.comprobante?['cliente_direccion'] ?? ''}'), clave = _nuevaClave();
  final peso = TextEditingController(), bultos = TextEditingController(text: '1'), nota = TextEditingController(), placa = TextEditingController(), dni = TextEditingController(), nombres = TextEditingController(), apellidos = TextEditingController(), licencia = TextEditingController(), mtc = TextEditingController();
  String modo = 'auto', distrito = '', tipoDoc = '1';
  String? ubigeo;
  DateTime dia = hoyLima();
  Mapa empresa = {};

  Future<void> _emitir() async {
    final s = Alcance.leer(context), kilos = double.tryParse(peso.text.trim().replaceAll(',', '.'));
    if (widget.comprobante != null && direccion.text.trim().isEmpty) throw ErrorServidor('Escribe la dirección donde llegan las prendas.');
    if (widget.comprobante != null && ubigeo == null) throw ErrorServidor('Elige el distrito donde llegan.');
    if (kilos == null || kilos <= 0) throw ErrorServidor('Escribe el peso total en kilos. Puede ser aproximado.');
    final g = Mapa.from(await s.s.rpc('emitir_guia', {'p_tienda': s.id, 'p_datos': {
      'clave': clave, if (widget.comprobante != null) ...{'comprobante_id': widget.comprobante!['id'], 'direccion': direccion.text.trim(), 'ubigeo': ubigeo} else 'traslado_id': widget.traslado!['id'],
      'transporte': modo, 'placa': placa.text, 'fecha': fechaIso(dia), 'peso': kilos, 'bultos': int.tryParse(bultos.text) ?? 1, 'nota': nota.text,
      if (modo == 'camion') 'conductor': {'tipo_doc': tipoDoc, 'num_doc': dni.text.trim(), 'nombres': nombres.text.trim(), 'apellidos': apellidos.text.trim(), 'licencia': licencia.text},
      if (modo == 'empresa') 'transportista': {'ruc': empresa['num_doc'], 'nombre': empresa['nombre'], 'mtc': mtc.text},
    }}) as Map);
    if (mounted) Navigator.pop(context, g['id'] as String);
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), c = widget.comprobante, t = widget.traslado;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(c != null ? '${nombresTipo['${c['tipo']}']} ${numeroComprobante(c['serie'], c['numero'])}, para ${c['cliente_nombre']}' : 'De ${s.nombreLocal(t!['desde_id'])} a ${s.nombreLocal(t['hacia_id'])}, ${t['unidades']} prendas', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 18),
      if (c != null) ...[CampoTexto('Dirección donde llegan', direccion, max: 200), const SizedBox(height: 14), CampoDistrito(distrito, (cod, d) => setState(() { ubigeo = cod; distrito = d; })), const SizedBox(height: 18)],
      const Text('¿Cómo las llevas?', style: TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 8),
      Opciones(modo, nombresTransporte, (v) => setState(() => modo = v)), const SizedBox(height: 14),
      if (modo == 'auto') CampoTexto('Placa (opcional)', placa, max: 10),
      if (modo == 'camion') ...[
        Campos([CampoTexto('Placa', placa, max: 10), CampoTexto('Licencia de conducir', licencia, max: 12)], minimo: 180), const SizedBox(height: 14),
        Campos([Elegir('Documento del conductor', tipoDoc, const {'1': 'DNI', '4': 'Carné ext.', '7': 'Pasaporte'}, (v) => setState(() => tipoDoc = v!)), CampoTexto('Número', dni, max: 15)], minimo: 180), const SizedBox(height: 14),
        Campos([CampoTexto('Nombres', nombres, max: 100), CampoTexto('Apellidos', apellidos, max: 100)], minimo: 180),
      ],
      if (modo == 'empresa') ...[CamposCliente(key: const ValueKey('empresa'), inicial: const {}, soloRuc: true, empresa: true, opcional: false, alCambiar: (m) => empresa = m), const SizedBox(height: 14), CampoTexto('Registro MTC (opcional)', mtc, max: 20)],
      const SizedBox(height: 18),
      Campos([CampoFecha(modo == 'empresa' ? 'Las recoge el' : 'Salen el', dia, (d) => setState(() => dia = d ?? hoyLima()), desde: hoyLima()), CampoTexto('Peso en kilos', peso, teclado: const TextInputType.numberWithOptions(decimal: true), formatos: soloMonto, max: 9, ayuda: 'Aproximado'), CampoTexto('Bultos', bultos, teclado: TextInputType.number, max: 4, formatos: soloDigitos)], minimo: 150), const SizedBox(height: 14),
      CampoTexto('Nota (opcional)', nota, max: 250), const SizedBox(height: 20),
      BotonEspera(s.beta ? 'Hacer guía de práctica' : 'Emitir guía', alTocar: _emitir),
    ]);
  }
}

Future<void> verGuia(BuildContext c, String id, {bool enviar = false}) => abrirPanel(c, titulo: 'Guía de remisión', ancho: 560, cuerpo: (_) => _Guia(id, enviar));

class _Guia extends StatefulWidget {
  const _Guia(this.id, this.enviar);
  final String id;
  final bool enviar;
  @override
  State<_Guia> createState() => _GuiaState();
}

class _GuiaState extends State<_Guia> {
  int vuelta = 0;
  late bool enviando = widget.enviar;
  @override
  void initState() { super.initState(); if (enviando) _enviar(); }

  Future<void> _enviar() async {
    final s = Alcance.leer(context);
    try { await s.s.funcion('sunat', {'accion': 'guia', 'guia_id': widget.id}); } on ErrorServidor {/* queda en la cola: se envía sola */}
    if (mounted) setState(() { enviando = false; vuelta++; });
  }

  Future<void> _pdf(Mapa g, bool bajar) async {
    final s = Alcance.leer(context), u = [for (final l in ['partida', 'llegada']) '${(g[l] as Map)['ubigeo']}'], c = g['comprobantes'] as Map?;
    final d = await s.s.leer('ubigeos', filtros: [('codigo', 'in', '(${u.toSet().join(',')})')]);
    final Uint8List pdf;
    try {
      pdf = await guiaPdf(g, tienda: s.tienda!, comprobante: c == null ? null : '${nombresTipo['${c['tipo']}']} ${numeroComprobante(c['serie'], c['numero'])}', distritos: {for (final x in d) '${x['codigo']}': enTitulo('${x['distrito']}, ${x['provincia']}, ${x['departamento']}')}, letras: await letrasPdf());
    } catch (_) { throw ErrorServidor('No se pudo armar el PDF. Intenta de nuevo.'); }
    bajar ? descargar(pdf, '${numeroComprobante(g['serie'], g['numero'])}.pdf', 'application/pdf') : imprimirPdf(pdf);
  }

  @override
  Widget build(BuildContext context) => Leer<Mapa>(vuelta: vuelta, que: (s) async => (await s.s.leer('guias', campos: '*,comprobantes(tipo,serie,numero)', iguales: {'id': widget.id})).first, ver: (_, g, _) {
    final s = Alcance.leer(context), e = '${g['estado']}', de = g['partida'] as Map, a = g['llegada'] as Map, emp = g['transportista'] as Map?, cond = g['conductor'] as Map?, falla = '${g['sunat_error'] ?? ''}', credencial = falla.contains('credencial');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: Text(numeroComprobante(g['serie'], g['numero']), style: titular(26))), if (!enviando) _estado(g)]), const SizedBox(height: 14),
      if (enviando) Row(children: [const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4)), const SizedBox(width: 10), Text(s.beta ? 'Armando la guía' : 'Enviando a SUNAT')])
      else Aviso(switch (e) {
        'prueba' => 'Es una práctica: SUNAT no tiene servidor de pruebas para guías. No la uses para trasladar.', 'aceptado' => 'Aceptada por SUNAT. Imprímela o llévala en el celular: el código QR la muestra.',
        'rechazado' => 'SUNAT la rechazó (${g['sunat_codigo'] ?? ''}): ${g['sunat_descripcion'] ?? ''}. Corrige el dato y haz otra.', 'enviado' => 'SUNAT la recibió y todavía no responde. No traslades hasta que figure aceptada.', _ => falla.isEmpty ? 'Todavía no se envía. Se intenta sola cada pocos minutos.' : falla},
        clase: switch (e) { 'aceptado' => 'bien', 'rechazado' => 'mal', 'prueba' => 'info', _ => credencial ? 'mal' : 'alerta' },
        accion: e == 'emitido' || e == 'enviado' ? TextButton(onPressed: () { setState(() => enviando = true); _enviar(); }, child: Text(e == 'enviado' ? 'Consultar' : 'Enviar ahora')) : null),
      const SizedBox(height: 14),
      Renglon('Sale de', '${de['direccion']}'), Renglon('Llega a', '${a['direccion']}'), Renglon('Destinatario', '${(g['destinatario'] as Map)['nombre']}'), Renglon(emp == null ? 'Sale el' : 'Se entrega el', fecha(DateTime.parse('${g['fecha_traslado']}T00:00:00Z'))),
      Renglon('Se lleva en', emp != null ? '${emp['nombre']}' : [nombresTransporte['${g['transporte']}'], if (g['placa'] != null) 'placa ${g['placa']}'].join(', ')), if (cond != null) Renglon('Conductor', '${cond['nombres']} ${cond['apellidos']}'), Renglon('Peso', '${numero2(decimal(g['peso']))} kg'),
      const Divider(height: 26), for (final i in listaDe(g['items'])) Renglon('${i['descripcion']}', '${i['cantidad']}'), const SizedBox(height: 18),
      Wrap(spacing: 10, runSpacing: 10, children: [
        BotonEspera('Imprimir', tenue: true, icono: Icons.print_outlined, alTocar: () => _pdf(g, false)), BotonEspera('PDF', tenue: true, icono: Icons.download_outlined, alTocar: () => _pdf(g, true)),
        if (g['xml_path'] != null) OutlinedButton(onPressed: () => s.abrir(Uri.parse(enlaceArchivo(g, 'xml'))), child: const Text('XML')), if (g['cdr_path'] != null) OutlinedButton(onPressed: () => s.abrir(Uri.parse(enlaceArchivo(g, 'cdr'))), child: const Text('CDR de SUNAT')),
      ]),
      if (e == 'aceptado') const Padding(padding: EdgeInsets.only(top: 16), child: Text('¿No se hizo el traslado? La baja de una guía se hace en SUNAT Operaciones en Línea, antes de que empiece.', style: TextStyle(fontSize: 14, color: Tinte.tenue))),
    ]);
  });
}

/// Credencial de la API de guías: es distinta de la clave SOL y del certificado.
class CredencialGuias extends StatelessWidget {
  const CredencialGuias(this.credencial, this.alCambiar, {super.key});
  final Mapa? credencial;
  final VoidCallback alCambiar;

  Future<void> _cargar(BuildContext context) async {
    final s = Alcance.leer(context), id = TextEditingController(), clave = TextEditingController();
    final ok = await abrirPanel<bool>(context, titulo: 'Credencial para guías', ancho: 520, cuerpo: (_) => Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('En SUNAT Operaciones en Línea, con el usuario principal, busca «Credenciales de API SUNAT» y crea una. Marca «Guías de Remisión Electrónica». SUNAT te da un id y una clave.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 16),
      CampoTexto('Id', id, max: 36), const SizedBox(height: 14), CampoClave('Clave', clave), const SizedBox(height: 14),
      const Text('Se prueba con SUNAT antes de guardarla. Queda cifrada y nadie la vuelve a ver.', style: TextStyle(fontSize: 14, color: Tinte.tenue)), const SizedBox(height: 16),
      BotonEspera('Comprobar y guardar', alTocar: () async { await s.s.funcion('sunat', {'accion': 'gre', 'tienda_id': s.id, 'id': id.text.trim(), 'clave': clave.text.trim()}); if (c.mounted) Navigator.pop(c, true); }),
    ])));
    if (ok == true && context.mounted) { avisar(context, 'Ya puedes emitir guías'); alCambiar(); }
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), hay = credencial?['gre_id'] != null;
    return Hoja(titulo: 'Guías de remisión', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(hay ? 'La credencial está cargada.' : 'Para emitir guías de verdad, SUNAT pide una credencial aparte. En pruebas no hace falta.', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
      Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: !s.activa ? null : credencial == null ? () => avisar(context, 'Primero carga el certificado digital y la clave SOL.', mal: true) : () => _cargar(context), child: Text(hay ? 'Cambiar credencial' : 'Cargar credencial'))),
    ]));
  }
}
