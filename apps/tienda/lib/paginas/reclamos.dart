import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../control.dart';
import '../marco_web.dart';

/// Libro de reclamaciones virtual (Ley 29571).
class PaginaReclamos extends StatefulWidget {
  const PaginaReclamos({super.key});
  @override
  State<PaginaReclamos> createState() => _PaginaReclamosState();
}

class _PaginaReclamosState extends State<PaginaReclamos> {
  final t = {for (final k in ['nombre', 'num_doc', 'direccion', 'telefono', 'correo', 'apoderado', 'bien_detalle', 'monto', 'detalle', 'pedido']) k: TextEditingController()};
  String tipo = 'reclamo', doc = '1', bien = 'producto';
  Map<String, String> errores = {};
  String? general;
  bool enviando = false;
  @override
  void dispose() { for (final c in t.values) { c.dispose(); } super.dispose(); }

  Future<void> enviar(Control c) async {
    String v(String k) => t[k]!.text.trim();
    final e = <String, String>{
      for (final k in ['nombre', 'direccion', 'bien_detalle', 'detalle', 'pedido']) if (v(k).length < 3) k: 'Completa este dato',
      if (!documentoValido(doc, v('num_doc'))) 'num_doc': 'Revisa el número',
      if (v('telefono').replaceAll(RegExp(r'\D'), '').length < 6) 'telefono': 'Escribe tu teléfono',
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v('correo'))) 'correo': 'Escribe un correo para responderte',
    };
    setState(() { errores = e; general = e.isEmpty ? null : 'Faltan datos: revisa los campos marcados.'; });
    if (e.isNotEmpty) return;
    setState(() => enviando = true);
    try {
      final m = leerMonto(v('monto'));
      final r = await c.rpc('registrar_reclamo', {'p_clave': c.datos!.slug, 'p_datos': {for (final k in t.keys) k: v(k), 'monto': m == null ? '' : '$m', 'tipo': tipo, 'tipo_doc': doc, 'bien': bien}});
      if (mounted) irA(context, c, 'reclamo/$r');
    } on ErrorServidor catch (x) {
      if (mounted) setState(() { enviando = false; general = x.mensaje; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), d = c.datos, s = c.estilo;
    if (d == null) return MarcoWeb(titulo: 'Libro de reclamaciones', hijo: const SizedBox());
    Widget campo(String k, String n, {int l = 1, TextInputType? tipo}) => Padding(padding: const EdgeInsets.only(top: 14), child: TextField(controller: t[k], minLines: l, maxLines: l == 1 ? 1 : 8, keyboardType: tipo, decoration: InputDecoration(labelText: n, errorText: errores[k], alignLabelWithHint: true)));
    Widget sec(String n) => Padding(padding: const EdgeInsets.only(top: 32, bottom: 2), child: Text(n, style: s.titulo('S')));
    return MarcoWeb(titulo: 'Libro de reclamaciones', hijo: Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Libro de reclamaciones', style: s.titulo('L', disponible: 680)), const SizedBox(height: 10),
      Text('${d.tienda['razon_social'] ?? d.nombre}${d.tienda['ruc'] == null ? '' : ', RUC ${d.tienda['ruc']}'}. ${d.direccionCompleta}', style: s.cuerpo(color: s.tenue)),
      sec('Qué quieres registrar'), const SizedBox(height: 8),
      RadioGroup<String>(groupValue: tipo, onChanged: (v) => setState(() => tipo = v!), child: const Column(children: [
        RadioListTile(value: 'reclamo', contentPadding: EdgeInsets.zero, title: Text('Reclamo'), subtitle: Text('No estás conforme con la prenda o el servicio que compraste')),
        RadioListTile(value: 'queja', contentPadding: EdgeInsets.zero, title: Text('Queja'), subtitle: Text('No te atendieron bien'))])),
      sec('Tus datos'), campo('nombre', 'Nombre y apellidos'), const SizedBox(height: 14),
      SegmentedButton<String>(segments: const [ButtonSegment(value: '1', label: Text('DNI')), ButtonSegment(value: '4', label: Text('CE')), ButtonSegment(value: '7', label: Text('Pasaporte')), ButtonSegment(value: '6', label: Text('RUC'))], selected: {doc}, showSelectedIcon: false, onSelectionChanged: (v) => setState(() => doc = v.first)),
      campo('num_doc', 'Número de documento'), campo('direccion', 'Domicilio'), campo('telefono', 'Teléfono', tipo: TextInputType.phone), campo('correo', 'Correo', tipo: TextInputType.emailAddress), campo('apoderado', 'Padre, madre o apoderado (si eres menor de edad)'),
      sec('Sobre la compra'), const SizedBox(height: 8),
      SegmentedButton<String>(segments: const [ButtonSegment(value: 'producto', label: Text('Producto')), ButtonSegment(value: 'servicio', label: Text('Servicio'))], selected: {bien}, showSelectedIcon: false, onSelectionChanged: (v) => setState(() => bien = v.first)),
      campo('bien_detalle', 'Qué compraste'), campo('monto', 'Monto en soles (opcional)', tipo: TextInputType.number),
      sec('Detalle'), campo('detalle', 'Qué pasó', l: 4), campo('pedido', 'Qué solución pides', l: 2),
      Padding(padding: const EdgeInsets.only(top: 20), child: Text('Te responderemos en un plazo máximo de 15 días hábiles. Registrar un reclamo no impide acudir a otras vías de solución ni es requisito previo para denunciar ante INDECOPI.', style: s.cuerpo(t: 15, color: s.tenue))),
      if (general != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(general!, style: s.cuerpo(color: Theme.of(context).colorScheme.error, peso: 600))), const SizedBox(height: 20),
      FilledButton(onPressed: enviando ? null : () => enviar(c), child: Text(enviando ? 'Registrando' : 'Registrar')),
    ]))));
  }
}

class PaginaReclamo extends StatefulWidget {
  const PaginaReclamo(this.token, {super.key});
  final String token;
  @override
  State<PaginaReclamo> createState() => _PaginaReclamoState();
}

class _PaginaReclamoState extends State<PaginaReclamo> {
  Future<Object?>? f;
  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), s = c.estilo;
    f ??= c.rpc('reclamo_publico', {'p_token': widget.token});
    return MarcoWeb(titulo: 'Hoja de reclamación', hijo: FutureBuilder(future: f, builder: (_, r) {
      if (r.connectionState != ConnectionState.done) return Text('Buscando la hoja', style: s.cuerpo(t: 18));
      if (r.data == null) return Text(r.hasError ? '${r.error}' : 'No encontramos esta hoja. Revisa que el enlace esté completo.', style: s.cuerpo(t: 18));
      final x = r.data! as Map;
      Widget dato(String n, Object? v) => v == null || '$v'.isEmpty ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(n, style: s.cuerpo(t: 15, peso: 700)), Text('$v', style: s.cuerpo())]));
      return Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Hoja N.° ${'${x['numero']}'.padLeft(6, '0')}-${x['anio']}', style: s.titulo('L', disponible: 680)), const SizedBox(height: 10),
        Text(x['respuesta'] == null ? 'Registrada el ${momento(x['created_at'])}. Te responderemos hasta el ${fecha(DateTime.parse('${x['vence']}T00:00:00Z'))}. Guarda este enlace como constancia.' : 'Respondida el ${momento(x['respondido_at'])}.', style: s.cuerpo(t: 17)),
        if (x['respuesta'] != null) Container(margin: const EdgeInsets.only(top: 20), padding: const EdgeInsets.all(20), width: double.infinity, decoration: BoxDecoration(color: s.suave, borderRadius: s.radio), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Respuesta de la tienda', style: s.cuerpo(peso: 700)), Text('${x['respuesta']}', style: s.cuerpo(t: 17))])),
        dato('Tipo', x['tipo'] == 'reclamo' ? 'Reclamo' : 'Queja'), dato('Consumidor', '${x['nombre']}, ${nombresDocumento['${x['tipo_doc']}']} ${x['num_doc']}'), dato('Apoderado', x['apoderado']), dato('Compra', x['bien_detalle']), dato('Monto', x['monto'] == null ? null : soles(decimal(x['monto']))), dato('Detalle', x['detalle']), dato('Solución pedida', x['pedido']),
      ])));
    }));
  }
}
