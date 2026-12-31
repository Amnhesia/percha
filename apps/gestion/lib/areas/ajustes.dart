/// Ajustes: datos de la tienda, facturación SUNAT, reglas de venta y equipo.
library;

import 'dart:convert';

import 'package:comun/comun.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../piezas/comunes.dart';
import '../piezas/ubicar.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import 'guias.dart' show CredencialGuias;
import 'cambios.dart';
import 'locales.dart';
import 'plataforma.dart' show claveSugerida, entregarAcceso;

class PantallaAjustes extends StatefulWidget {
  const PantallaAjustes({super.key, this.ver});
  final String? ver;
  @override
  State<PantallaAjustes> createState() => _PantallaAjustesState();
}

class _PantallaAjustesState extends State<PantallaAjustes> {
  late String ver = widget.ver ?? 'tienda';
  @override
  Widget build(BuildContext context) => Pantalla(titulo: 'Ajustes', ancho: 940, hijos: [
    Opciones(ver, const {'tienda': 'Datos de la tienda', 'sunat': 'Facturación SUNAT', 'mapa': 'Mapa', 'locales': 'Locales', 'venta': 'Reglas de venta', 'impresos': 'Diseño de comprobantes', 'equipo': 'Equipo', 'cambios': 'Registro de cambios'}, (v) => v == 'impresos' ? context.go('/ajustes/comprobantes') : setState(() => ver = v)), const SizedBox(height: 18),
    switch (ver) { 'sunat' => const _Sunat(), 'mapa' => const AjustesMapa(), 'locales' => const AjustesLocales(), 'venta' => const _Reglas(), 'cambios' => const RegistroCambios(), 'equipo' => const _Equipo(), _ => const _Datos() },
  ]);
}

String? _n(TextEditingController t) => t.text.trim().isEmpty ? null : t.text.trim();

// ---------- Datos ----------
class _Datos extends StatefulWidget {
  const _Datos();
  @override
  State<_Datos> createState() => _DatosState();
}

class _DatosState extends State<_Datos> {
  late final Sesion s = Alcance.leer(context);
  late final t = s.tienda!;
  late final nombre = TextEditingController(text: '${t['nombre']}'), ruc = TextEditingController(text: '${t['ruc'] ?? ''}'), razon = TextEditingController(text: '${t['razon_social'] ?? ''}'), direccion = TextEditingController(text: '${t['direccion'] ?? ''}'), telefono = TextEditingController(text: '${t['telefono'] ?? ''}'), correo = TextEditingController(text: '${t['correo'] ?? ''}'), slug = TextEditingController(text: '${t['slug']}');
  late String? ubigeo = t['ubigeo'] as String?;
  late String distrito = () { final u = t['ubigeos'] as Map?; return u == null ? '' : enTitulo('${u['distrito']}, ${u['provincia']}, ${u['departamento']}'); }();
  String nota = '';
  bool get _editable => s.beta || s.personal;

  Future<void> _buscar() async {
    if (!rucValido(ruc.text)) throw ErrorServidor('Ese RUC no existe: revisa los números.');
    final n = ruc.text, r = await s.s.funcion('consulta-documento', {'tienda_id': s.id, 'tipo': 'ruc', 'numero': n});
    if (!mounted || ruc.text != n) return;          // cambió el número mientras se buscaba
    if (r['nombre'] == null) return setState(() => nota = '${r['mensaje'] ?? 'No se encontró. Escribe los datos a mano.'}');
    String? d;
    if (r['ubigeo'] != null) { final u = (await s.s.leer('ubigeos', iguales: {'codigo': r['ubigeo']})).firstOrNull; if (u != null) d = enTitulo('${u['distrito']}, ${u['provincia']}, ${u['departamento']}'); }
    if (!mounted) return;
    setState(() { razon.text = '${r['nombre']}'; if (r['calle'] != null) direccion.text = '${r['calle']}'; if (d != null) { ubigeo = '${r['ubigeo']}'; distrito = d; } nota = r['calle'] == null ? 'SUNAT no publica la dirección de este RUC: escríbela a mano.' : 'Datos traídos del padrón de SUNAT.'; if (r['estado'] != 'ACTIVO' || r['condicion'] != 'HABIDO') nota = 'En SUNAT figura ${r['estado']} y ${r['condicion']}: así no podrás emitir. $nota'; });
  }

  @override
  Widget build(BuildContext context) => Hoja(titulo: 'Datos de la tienda', nota: 'Salen en tus comprobantes y en tu web.', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Campos([
      CampoTexto('Nombre comercial', nombre, max: 80), CampoTexto('Dirección web', slug, max: 40, ayuda: 'Si la cambias, el enlace anterior deja de funcionar'),
      CampoTexto(s.personal ? 'RUC (cuando lo tengas)' : 'RUC', ruc, teclado: TextInputType.number, max: 11, formatos: soloDigitos, activo: _editable, ayuda: !_editable ? 'Ya emites con este RUC' : s.personal && ruc.text.isEmpty ? 'Vendes con tu DNI ${s.tienda!['dni']}. Con RUC podrás dar boletas y facturas.' : rucPorCompletar(ruc.text) != null ? 'Falta el último dígito' : faltanDigitos(ruc.text, 11).isEmpty ? null : faltanDigitos(ruc.text, 11), sufijo: _editable ? completarRuc(ruc, (_) { setState(() => nota = ''); intentar(context, _buscar); }) : null, error: ruc.text.length == 11 && !rucValido(ruc.text) ? 'Ese RUC no existe' : null, alCambiar: (v) { setState(() => nota = ''); if (v.length == 11 && rucValido(v)) intentar(context, _buscar); }), Align(alignment: Alignment.centerLeft, child: BotonEspera('Traer datos de SUNAT', tenue: true, icono: Icons.manage_search, alTocar: ruc.text.length == 11 && _editable ? _buscar : null)),
      if (nota.isNotEmpty) Ancho(Aviso(nota, clase: 'info')), Ancho(CampoTexto(s.personal && ruc.text.isEmpty ? 'Nombre completo' : 'Razón social', razon, max: 200)), Ancho(CampoTexto('Dirección', direccion, max: 200, pista: 'Jr. Gamarra 740, interior 12')),
      Ancho(CampoDistrito(distrito, (c, d) => setState(() { ubigeo = c; distrito = d; }))), CampoTexto('Teléfono', telefono, teclado: TextInputType.phone, max: 30), CampoTexto('Correo', correo, teclado: TextInputType.emailAddress, max: 120),
    ], minimo: 300), const SizedBox(height: 20),
    Align(alignment: Alignment.centerLeft, child: BotonEspera('Guardar datos', alTocar: () async {
      if (nombre.text.trim().length < 2) throw ErrorServidor('Escribe el nombre de la tienda.');
      if (ruc.text.isNotEmpty && !rucValido(ruc.text)) throw ErrorServidor('Ese RUC no existe: revisa los números.');
      if (!RegExp(r'^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$').hasMatch(slug.text.trim())) throw ErrorServidor('La dirección web usa minúsculas, números y guiones, de 3 a 40.');
      if (s.personal && ruc.text.isNotEmpty && !await confirmar(context, titulo: '¿Registrar el RUC?', si: 'Registrar RUC',
        texto: 'Empezarás en el entorno de pruebas de SUNAT, para practicar con boletas y facturas. Las ventas que ya hiciste vuelven a verse cuando pases a producción.')) { return; }
      try { await s.guardarTienda({'nombre': nombre.text.trim(), 'slug': slug.text.trim(), 'ruc': _n(ruc), 'razon_social': _n(razon), 'direccion': _n(direccion), 'ubigeo': ubigeo, 'telefono': _n(telefono), 'correo': _n(correo)}); }
      on ErrorServidor catch (e) { throw e.mensaje.startsWith('Ya existe') ? ErrorServidor('Esa dirección web ya la usa otra tienda.') : e; }
      if (context.mounted) avisar(context, 'Datos guardados');
    })),
  ]));
}

/// Distrito con búsqueda en los 1 892 del Perú. Se leen una sola vez.
class CampoDistrito extends StatelessWidget {
  const CampoDistrito(this.valor, this.alElegir, {super.key});
  final String valor;
  final void Function(String codigo, String nombre) alElegir;
  static List<Mapa>? _todos;
  @override
  Widget build(BuildContext context) => InkWell(borderRadius: BorderRadius.circular(8), onTap: () async {
    final s = Alcance.leer(context);
    if (!await intentar(context, () async => _todos ??= await s.s.leer('ubigeos', orden: 'codigo')) || !context.mounted) return;
    var busca = '';
    final r = await abrirPanel<Mapa>(context, titulo: '¿En qué distrito está?', ancho: 520, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) {
      final l = [if (busca.trim().length > 1) for (final u in _todos!) if (coincide('${u['distrito']} ${u['provincia']} ${u['departamento']}', busca)) u]
        ..sort((a, b) { bool e(Mapa u) => sinTildes('${u['distrito']}').toLowerCase().startsWith(sinTildes(busca).toLowerCase().trim()); return e(a) == e(b) ? '${a['distrito']}'.compareTo('${b['distrito']}') : (e(a) ? -1 : 1); });
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(autofocus: true, decoration: const InputDecoration(hintText: 'Escribe el distrito, por ejemplo La Victoria', prefixIcon: Icon(Icons.search)), onChanged: (v) => pintar(() => busca = v)), const SizedBox(height: 8),
        for (final u in l.take(12)) ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 6), title: Text(enTitulo('${u['distrito']}')), subtitle: Text(enTitulo('${u['provincia']}, ${u['departamento']}')), onTap: () => Navigator.pop(c, u)),
        if (busca.trim().length > 1 && l.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No hay un distrito con ese nombre.')),
      ]);
    }));
    if (r != null) alElegir('${r['codigo']}', enTitulo('${r['distrito']}, ${r['provincia']}, ${r['departamento']}'));
  }, child: InputDecorator(decoration: const InputDecoration(labelText: 'Distrito', suffixIcon: Icon(Icons.expand_more)), isEmpty: valor.isEmpty, child: Text(valor, style: const TextStyle(fontSize: 16))));
}

// ---------- SUNAT ----------
class _Sunat extends StatefulWidget {
  const _Sunat();
  @override
  State<_Sunat> createState() => _SunatState();
}

class _SunatState extends State<_Sunat> {
  int vuelta = 0;

  Future<void> _certificado(bool hay) async {
    final s = Alcance.leer(context), clave = TextEditingController(), usuario = TextEditingController(), sol = TextEditingController();
    PlatformFile? archivo;
    String? aviso;
    final ok = await abrirPanel<bool>(context, titulo: hay ? 'Cambiar certificado o clave SOL' : 'Cargar certificado digital', ancho: 540, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(hay ? 'Si solo cambió la clave SOL, deja el archivo sin elegir.' : 'Necesitas el certificado digital de la tienda (.pfx o .p12) y un usuario SOL secundario con permiso para enviar comprobantes.', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 16),
      OutlinedButton.icon(onPressed: () async { final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pfx', 'p12']); if (f != null) pintar(() => archivo = f); }, icon: const Icon(Icons.key_outlined, size: 20), label: Text(archivo?.name ?? 'Elegir el archivo .pfx o .p12')), const SizedBox(height: 14),
      if (archivo != null) ...[CampoClave('Contraseña del certificado', clave), const SizedBox(height: 14)],
      Campos([CampoTexto('Usuario SOL secundario', usuario, max: 20, ayuda: 'Sin el RUC delante'), CampoClave('Clave SOL', sol)], minimo: 200), const SizedBox(height: 14),
      const Text('Se guardan cifrados en el servidor. Nadie los puede volver a ver, ni siquiera desde esta pantalla.', style: TextStyle(fontSize: 14, color: Tinte.tenue)), const SizedBox(height: 16),
      BotonEspera('Guardar', alTocar: () async {
        final bytes = await archivo?.readAsBytes();
        if (bytes != null && bytes.length > 120 * 1024) throw ErrorServidor('El archivo es demasiado grande para ser un certificado.');
        final r = await s.s.funcion('sunat', {'accion': 'certificado', 'tienda_id': s.id, 'sol_usuario': usuario.text, if (sol.text.isNotEmpty) 'sol_clave': sol.text, if (bytes != null) ...{'pfx_base64': base64Encode(bytes), 'pfx_clave': clave.text}});
        aviso = r['aviso'] as String?;
        if (c.mounted) Navigator.pop(c, true);
      }),
    ])));
    if (ok != true || !mounted) return;
    setState(() => vuelta++);
    s.refrescarMarcha().ignore();
    if (aviso != null) { await showDialog<void>(context: context, builder: (c) => AlertDialog(title: const Text('Guardado, pero falta un paso en SUNAT'), content: SizedBox(width: 420, child: Text(aviso!)), actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendido'))])); }
    else { avisar(context, 'Certificado y clave SOL guardados'); }
  }

  Future<void> _entorno() async {
    final s = Alcance.leer(context), real = s.beta;
    final ok = await confirmar(context, titulo: real ? '¿Empezar a emitir de verdad?' : '¿Volver al entorno de pruebas?', si: real ? 'Emitir de verdad' : 'Volver a pruebas', peligro: !real,
      texto: real ? 'Desde ahora cada boleta y factura tendrá valor tributario ante SUNAT, con numeración nueva desde 1. Lo emitido en pruebas queda aparte y no se declara.' : 'Lo que emitas en pruebas no vale como comprobante de pago. Tus comprobantes reales se conservan.');
    if (!ok || !mounted) return;
    if (await intentar(context, () => s.s.rpc('fijar_entorno', {'p_tienda': s.id, 'p_entorno': real ? 'produccion' : 'beta'}), listo: real ? 'Ya emites comprobantes con valor tributario' : 'Estás en el entorno de pruebas')) { await s.refrescarTienda(); if (mounted) setState(() => vuelta++); }
  }

  Widget _series(List<Mapa> l, Sesion s) => Hoja(titulo: 'Series y numeración', relleno: 0, hijo: Padding(padding: const EdgeInsets.only(top: 10), child: Column(children: [
          for (final x in l) Fila(celdas: [Dos(x['tipo'] == '07' ? 'Nota de crédito de ${nombresTipo['${x['afecta']}']!.toLowerCase()}s' : nombresTipo['${x['tipo']}']!, null), Text('${x['serie']}', style: const TextStyle(fontWeight: FontWeight.w600)), Text(entero(x['correlativo']) == 0 ? 'Empieza en 1' : 'Último: ${x['correlativo']}', style: const TextStyle(color: Tinte.tenue))], despues: s.activa ? TextButton(onPressed: () => _serie(x), child: const Text('Cambiar')) : null),
        ])));

  Future<void> _serie(Mapa x) async {
    final s = Alcance.leer(context), serie = TextEditingController(text: '${x['serie']}'), n = TextEditingController(text: '${x['correlativo']}');
    final ok = await abrirPanel<bool>(context, titulo: 'Numeración', ancho: 420, cuerpo: (_) => Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Si vienes de otro sistema, pon la serie que usarás y el último número emitido. El siguiente comprobante sigue desde ahí.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
      Campos([CampoTexto('Serie', serie, max: 4), CampoTexto('Último número emitido', n, teclado: TextInputType.number, max: 8, formatos: soloDigitos)], minimo: 150), const SizedBox(height: 16),
      BotonEspera('Guardar', alTocar: () async { await s.s.rpc('fijar_serie', {'p_serie_id': x['id'], 'p_serie': serie.text, 'p_correlativo': int.tryParse(n.text) ?? 0}); if (c.mounted) Navigator.pop(c, true); }),
    ])));
    if (ok == true && mounted) setState(() => vuelta++);
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), t = s.tienda!;
    return Leer<(Mapa?, List<Mapa>)>(vuelta: vuelta, que: (s) async {
      final r = await Future.wait([s.s.leer('sunat_credenciales', iguales: {'tienda_id': s.id}), s.s.leer('series', iguales: {'tienda_id': s.id, 'entorno': s.tienda!['sunat_entorno']}, orden: 'tipo')]);
      return (r[0].firstOrNull, r[1]);
    }, ver: (_, d, _) {
      if (s.personal) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 18, children: [
          Hoja(titulo: 'Tienda personal, sin RUC', hijo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Vendes con notas de venta. Son un control interno: no van a SUNAT ni reemplazan a una boleta. Cuando tengas tu RUC, regístralo en Datos de la tienda para dar boletas y facturas.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
          ])),
          _series([for (final x in d.$2) if (x['tipo'] == 'NV') x], s),
        ]);
      }
      final c = d.$1, vence = c?['cert_vence'] == null ? null : DateTime.parse('${c!['cert_vence']}T00:00:00Z'), dias = vence?.difference(hoyLima()).inDays;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 18, children: [
        Hoja(titulo: s.beta ? 'Entorno de pruebas' : 'Emites comprobantes reales', accion: Estado(s.beta ? 'Pruebas' : 'Producción', s.beta ? 'alerta' : 'bien'), hijo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.beta ? '${Config.demo ? 'En esta demostración la respuesta de SUNAT es simulada.' : 'Tus comprobantes van al servidor de pruebas de SUNAT: puedes practicar sin riesgo.'} Para emitir de verdad necesitas RUC, razón social, dirección, certificado digital y clave SOL.' : 'Cada boleta y factura se envía a SUNAT con el RUC ${t['ruc']}.', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 14),
          if (s.esDueno) OutlinedButton(onPressed: _entorno, child: Text(s.beta ? 'Pasar a producción' : 'Volver a pruebas')),
        ])),
        Hoja(titulo: 'Certificado digital y clave SOL', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (c == null) const Text('Todavía no cargas el certificado. En pruebas no hace falta.', style: TextStyle(color: Tinte.tenue))
          else ...[Renglon('Titular', '${c['cert_titular'] ?? ''}'), Renglon('RUC del certificado', '${c['cert_ruc'] ?? 'No lo indica'}'), Renglon('Vence', vence == null ? '' : fecha(vence)), Renglon('Usuario SOL', '${c['sol_usuario']}'), if (dias != null && dias < 45) Padding(padding: const EdgeInsets.only(top: 8), child: Aviso(dias < 0 ? 'El certificado ya venció: SUNAT rechazará tus comprobantes.' : 'El certificado vence en $dias días. Renuévalo con tiempo.', clase: dias < 0 ? 'mal' : 'alerta'))],
          const SizedBox(height: 14), Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: !s.activa ? null : (t['ruc'] == null ? () => avisar(context, 'Primero registra el RUC en Datos de la tienda.', mal: true) : () => _certificado(c != null)), child: Text(c == null ? 'Cargar certificado' : 'Cambiar'))),
        ])),
        CredencialGuias(c, () => setState(() => vuelta++)),
        _series(d.$2, s),
        Hoja(titulo: 'Envío e impuestos', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Interruptor('Enviar a SUNAT apenas vendo', t['sunat_envio_automatico'] != false, (v) => intentar(context, () => s.guardarTienda({'sunat_envio_automatico': v})), nota: 'Si algo falla, se vuelve a intentar solo'), const SizedBox(height: 10),
          Elegir('Impuesto de tus prendas', '${t['afectacion_igv']}', const {'10': 'Gravadas con IGV de 18 %', '20': 'Exoneradas (zona de Amazonía)'}, (v) => intentar(context, () => s.guardarTienda({'afectacion_igv': v}), listo: 'Impuesto guardado'), ayuda: 'Consulta a tu contador antes de cambiarlo'),
        ])),
      ]);
    });
  }
}

// ---------- Reglas ----------
class _Reglas extends StatefulWidget {
  const _Reglas();
  @override
  State<_Reglas> createState() => _ReglasState();
}

class _ReglasState extends State<_Reglas> {
  late final Sesion s = Alcance.leer(context);
  late final bolsa = TextEditingController(text: numero2(decimal(s.tienda!['precio_bolsa']))), alerta = TextEditingController(text: '${s.tienda!['alerta_stock']}'), desc = TextEditingController(text: '${decimal(s.tienda!['descuento_max_vendedor']).round()}'), pie = TextEditingController(text: '${s.tienda!['pie_comprobante'] ?? ''}');
  late bool sinStock = s.tienda!['vender_sin_stock'] == true, credito = s.tienda!['credito_vendedor'] == true;
  late final dias = TextEditingController(text: '${s.tienda!['separa_dias'] ?? 15}'), minimo = TextEditingController(text: '${s.tienda!['separa_minimo'] ?? 0}');
  @override
  Widget build(BuildContext context) => Hoja(titulo: 'Reglas de venta', hijo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Campos([
      CampoTexto('Descuento máximo de un vendedor (%)', desc, teclado: TextInputType.number, max: 3, formatos: soloDigitos, ayuda: 'El dueño y los administradores no tienen tope'), CampoTexto('Avisar cuando queden', alerta, teclado: TextInputType.number, max: 3, formatos: soloDigitos, ayuda: 'Unidades por talla'), CampoMonto('Precio de la bolsa', bolsa, ayuda: 'Se suma S/ 0.50 de ICBPER'),
      CampoTexto('Días para guardar una separación', dias, teclado: TextInputType.number, max: 3, formatos: soloDigitos, ayuda: 'Se puede cambiar en cada una'), CampoTexto('Adelanto mínimo (%)', minimo, teclado: TextInputType.number, max: 3, formatos: soloDigitos, ayuda: 'Cero = el cliente deja lo que quiera'),
      Ancho(CampoTexto('Texto al pie del comprobante', pie, max: 300, pista: 'Cambios hasta 7 días con etiqueta puesta')),
    ]), const SizedBox(height: 8),
    Interruptor('Permitir vender sin stock', sinStock, (v) => setState(() => sinStock = v), nota: 'El stock queda en negativo hasta que registres el ingreso'),
    Interruptor('Los vendedores pueden vender al crédito', credito, (v) => setState(() => credito = v), nota: 'Apagado: solo el dueño y los administradores'), const SizedBox(height: 16),
    Align(alignment: Alignment.centerLeft, child: BotonEspera('Guardar reglas', alTocar: () async {
      final b = leerMonto(bolsa.text) ?? 0, d = int.tryParse(desc.text) ?? 0, a = int.tryParse(alerta.text) ?? 0;
      final g = int.tryParse(dias.text) ?? 0, m = int.tryParse(minimo.text) ?? 0;
      if (g < 1 || g > 180 || m > 100) throw ErrorServidor('Una separación se guarda de 1 a 180 días y el adelanto mínimo va hasta 100 %.');
      if (b <= 0 || d > 100 || a > 100) throw ErrorServidor('Revisa los números: la bolsa cuesta más de cero y los demás van hasta 100.');
      await s.guardarTienda({'precio_bolsa': b, 'descuento_max_vendedor': d, 'alerta_stock': a, 'vender_sin_stock': sinStock, 'credito_vendedor': credito, 'separa_dias': g, 'separa_minimo': m, 'pie_comprobante': _n(pie)});
      if (context.mounted) avisar(context, 'Reglas guardadas');
    })),
  ]));
}

// ---------- Equipo ----------
class _Equipo extends StatefulWidget {
  const _Equipo();
  @override
  State<_Equipo> createState() => _EquipoState();
}

class _EquipoState extends State<_Equipo> {
  int vuelta = 0;

  Future<void> _asignar(Mapa m) async {
    final s = Alcance.leer(context);
    var l = m['local_id'] as String?;
    final ok = await abrirPanel<bool>(context, titulo: 'Local de ${m['nombre']}', ancho: 440, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Opciones<String?>(l, {null: 'Cualquiera', for (final x in s.locales) if (x['activo'] != false) '${x['id']}': '${x['nombre']}'}, (v) => pintar(() => l = v)), const SizedBox(height: 10),
      Text(m['rol'] == 'vendedor' ? 'Un vendedor con local asignado solo vende y abre caja ahí.' : 'Será el local con el que empieza. Un administrador puede cambiar de local.', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 18),
      BotonEspera('Guardar', alTocar: () async { await s.s.rpc('asignar_local', {'p_tienda': s.id, 'p_user': m['user_id'], 'p_local': l}); if (c.mounted) Navigator.pop(c, true); }),
    ])));
    if (ok == true && mounted) setState(() => vuelta++);
  }

  Future<void> _nuevo() async {
    final s = Alcance.leer(context), nombre = TextEditingController(), correo = TextEditingController(), clave = TextEditingController(text: claveSugerida());
    var rol = 'vendedor';
    final ok = await abrirPanel<bool>(context, titulo: 'Agregar a una persona', ancho: 480, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CampoTexto('Nombre', nombre, foco: true, max: 80), const SizedBox(height: 14), CampoTexto('Correo', correo, teclado: TextInputType.emailAddress, max: 120), const SizedBox(height: 14), CampoTexto('Contraseña', clave, ayuda: 'Se la entregas; después puede cambiarla'), const SizedBox(height: 16),
      Opciones(rol, const {'vendedor': 'Vendedor', 'administrador': 'Administrador'}, (v) => pintar(() => rol = v)), const SizedBox(height: 8),
      Text(rol == 'vendedor' ? 'Vende, cobra, atiende pedidos y maneja su caja. No edita prendas ni ve reportes.' : 'Hace todo menos cambiar el entorno de SUNAT.', style: const TextStyle(fontSize: 14, color: Tinte.tenue)), const SizedBox(height: 18),
      BotonEspera('Crear acceso', alTocar: () async { await s.s.funcion('equipo', {'accion': 'crear_miembro', 'tienda_id': s.id, 'nombre': nombre.text.trim(), 'correo': correo.text.trim(), 'clave': clave.text, 'rol': rol}); if (c.mounted) Navigator.pop(c, true); }),
    ])));
    if (ok != true || !mounted) return;
    setState(() => vuelta++);
    await entregarAcceso(context, tienda: '${s.tienda!['nombre']}', nombre: nombre.text.trim(), correo: correo.text.trim().toLowerCase(), clave: clave.text, nueva: false);
  }

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Hoja(titulo: 'Equipo', nota: 'Cada persona entra con su propio correo.', relleno: 0, accion: s.activa ? Padding(padding: const EdgeInsets.only(right: 6), child: FilledButton.icon(onPressed: _nuevo, icon: const Icon(Icons.add, size: 20), label: const Text('Agregar'))) : null, hijo: Padding(padding: const EdgeInsets.only(top: 14), child: Leer<List<Mapa>>(vuelta: vuelta, que: (s) => s.s.leer('miembros', iguales: {'tienda_id': s.id}, orden: 'created_at'), ver: (_, l, otra) => Column(children: [
      for (final m in l) Fila(celdas: [Dos('${m['nombre']}', '${m['correo'] ?? ''}'), Text('${nombresRol[m['rol']]!}${m['local_id'] == null || !s.variosLocales ? '' : ' en ${s.nombreLocal(m['local_id'])}'}'), Align(alignment: Alignment.centerLeft, child: Estado(m['activo'] == true ? 'Activo' : 'Sin acceso', m['activo'] == true ? 'bien' : 'mal'))], despues: !s.activa ? null : PopupMenuButton<String>(tooltip: 'Acciones para ${m['nombre']}', itemBuilder: (_) => [
        const PopupMenuItem(value: 'nombre', child: Text('Cambiar el nombre')), if (s.variosLocales && m['rol'] != 'dueno') const PopupMenuItem(value: 'local', child: Text('Asignar local')), if (m['rol'] != 'dueno') PopupMenuItem(value: 'rol', child: Text(m['rol'] == 'vendedor' ? 'Hacer administrador' : 'Hacer vendedor')), if (m['rol'] != 'dueno') const PopupMenuItem(value: 'clave', child: Text('Nueva contraseña')), if (m['rol'] != 'dueno') PopupMenuItem(value: 'activo', child: Text(m['activo'] == true ? 'Quitar el acceso' : 'Devolver el acceso')),
      ], onSelected: (v) async {
        Future<void> editar({String? nombre, String? rol, bool? activo}) => s.s.rpc('editar_miembro', {'p_tienda': s.id, 'p_user': m['user_id'], 'p_nombre': nombre ?? m['nombre'], 'p_rol': rol ?? m['rol'], 'p_activo': activo ?? m['activo']});
        switch (v) {
          case 'nombre': final n = await pedirTexto(context, titulo: 'Cambiar el nombre', etiqueta: 'Nombre', si: 'Guardar', inicial: '${m['nombre']}', minimo: 2); if (n != null && context.mounted) await intentar(context, () => editar(nombre: n));
          case 'local': await _asignar(m);
          case 'rol': await intentar(context, () => editar(rol: m['rol'] == 'vendedor' ? 'administrador' : 'vendedor'), listo: 'Rol cambiado');
          case 'activo': if (m['activo'] != true || await confirmar(context, titulo: '¿Quitar el acceso a ${m['nombre']}?', texto: 'Ya no podrá entrar a la tienda. Sus ventas se conservan.', si: 'Quitar acceso', peligro: true)) { if (context.mounted) await intentar(context, () => editar(activo: m['activo'] != true)); }
          case 'clave':
            final clave = claveSugerida();
            if (!await confirmar(context, titulo: '¿Crear otra contraseña?', texto: 'La actual de ${m['correo']} dejará de funcionar.', si: 'Crear contraseña') || !context.mounted) return;
            if (await intentar(context, () => s.s.funcion('equipo', {'accion': 'cambiar_clave', 'tienda_id': s.id, 'user_id': m['user_id'], 'clave': clave})) && context.mounted) await entregarAcceso(context, tienda: '${s.tienda!['nombre']}', nombre: '${m['nombre']}', correo: '${m['correo']}', clave: clave, nueva: false);
        }
        if (mounted) otra();
      })),
    ]))));
  }
}
