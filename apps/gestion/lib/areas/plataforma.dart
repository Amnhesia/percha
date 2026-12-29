/// Panel de la plataforma: crear tiendas con su acceso, acompañar su avance y suspender.
library;

import 'dart:math';

import 'package:comun/comun.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../marco.dart' show cambiarMiClave;
import '../piezas/comunes.dart';
import '../piezas/emision.dart' show mandarWhatsapp;
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import '../version.dart';

/// Contraseña fácil de dictar: palabra-palabra-número.
String claveSugerida() {
  const p = ['jean', 'polo', 'falda', 'botas', 'tela', 'hilo', 'boton', 'lana', 'seda', 'lino', 'aguja', 'cinta', 'bolsa', 'manga', 'cuello', 'denim', 'pinza', 'forro', 'ojal', 'tijera', 'dedal', 'perla', 'bordado', 'volado', 'encaje', 'punto', 'chal', 'gorro', 'medias', 'abrigo', 'chaleco', 'pana'];
  final r = Random.secure();
  return '${p[r.nextInt(p.length)]}-${p[r.nextInt(p.length)]}-${1000 + r.nextInt(9000)}';
}

String enlaceGestion() => Uri.base.removeFragment().replace(queryParameters: const {}).toString().replaceAll(RegExp(r'\?$'), '');

/// Correo y contraseña recién creados: se muestran una sola vez para entregarlos.
Future<void> entregarAcceso(BuildContext c, {required String tienda, required String nombre, required String correo, required String clave, String? contacto, bool nueva = true}) {
  final mensaje = 'Hola${nombre.isEmpty ? '' : ', $nombre'}. ${nueva ? 'Tu tienda $tienda ya está creada.' : 'Tienes una contraseña nueva para $tienda.'}\n\nEntra aquí: ${enlaceGestion()}\nCorreo: $correo\nContraseña: $clave\n\n'
      '${nueva ? 'Al entrar verás los pasos: primero completa tu gestión (datos, prendas y stock) y después arma tu web.\n' : ''}Cambia tu contraseña desde el ícono de tu cuenta.';
  return abrirPanel(c, titulo: nueva ? 'Entrega este acceso' : 'Contraseña nueva', ancho: 480, cerrable: false, cuerpo: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: Tinte.fondo, borderRadius: BorderRadius.circular(8)), child: SelectionArea(child: Column(children: [Renglon('Tienda', tienda), Renglon('Correo', correo), Renglon('Contraseña', clave, fuerte: true)]))),
    const SizedBox(height: 12), const Text('La contraseña no se vuelve a mostrar. Si se pierde, puedes crear otra.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 18),
    FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B7F4B)), icon: const IconoWhatsapp(t: 20), label: const Text('Enviar por WhatsApp'),
      onPressed: () => mandarWhatsapp(c, titulo: 'Enviar el acceso', mensaje: mensaje, celular: RegExp(r'9\d{8}').stringMatch((contacto ?? '').replaceAll(' ', '')))), const SizedBox(height: 10),
    OutlinedButton.icon(onPressed: () => copiar(c, mensaje, 'Mensaje copiado'), icon: const Icon(Icons.copy, size: 19), label: const Text('Copiar el mensaje')), const SizedBox(height: 10),
    TextButton(onPressed: () => Navigator.pop(c), child: const Text('Ya lo entregué')),
  ]));
}

class PantallaPlataforma extends StatefulWidget {
  const PantallaPlataforma({super.key});
  @override
  State<PantallaPlataforma> createState() => _PantallaPlataformaState();
}

class _PantallaPlataformaState extends State<PantallaPlataforma> {
  int vuelta = 0;
  String busca = '';
  void _otra() => setState(() => vuelta++);

  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context), angosto = MediaQuery.sizeOf(context).width < 640;
    return Scaffold(body: SafeArea(child: Column(children: [
      Container(color: Tinte.chilca, height: 64, padding: const EdgeInsets.symmetric(horizontal: 20), child: Row(children: [
        Expanded(child: Text(angosto ? 'Percha' : 'Percha, administración', style: titular(21, color: Colors.white))),
        TextButton(style: TextButton.styleFrom(foregroundColor: Colors.white), onPressed: () => cambiarMiClave(context), child: Text(angosto ? 'Clave' : 'Cambiar mi contraseña')),
        TextButton(style: TextButton.styleFrom(foregroundColor: Colors.white), onPressed: s.salir, child: const Text('Salir')),
      ])),
      const AvisoVersion(),
      Expanded(child: Pantalla(titulo: 'Tiendas', nota: 'Crea la tienda cuando el cliente acepte el contrato y entrégale su correo y contraseña.', acciones: [
        FilledButton.icon(onPressed: () async { if (await crearTienda(context)) _otra(); }, icon: const Icon(Icons.add, size: 20), label: const Text('Crear tienda')),
      ], hijos: [
        Leer<List<Mapa>>(vuelta: vuelta, que: (s) async => listaDe(await s.s.rpc('plataforma_tiendas')), ver: (_, l, _) {
          if (l.isEmpty) return const Hoja(hijo: Vacio(silueta: 'casaca', texto: 'Aún no hay tiendas. Crea la primera y entrega su acceso.'));
          final v = [for (final t in l) if (coincide('${t['nombre']} ${t['ruc'] ?? t['dni']} ${t['contacto']} ${t['slug']}', busca)) t];
          final hoy = hoyLima(), limite = fechaIso(hoy.add(const Duration(days: 15)));
          final vencen = [for (final t in l) if (t['activa'] == true && t['contrato_hasta'] != null && '${t['contrato_hasta']}'.compareTo(limite) <= 0) t];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (vencen.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 16), child: Aviso('Contratos que vencen pronto o ya vencieron: ${vencen.map((t) => '${t['nombre']} (${fecha(DateTime.parse('${t['contrato_hasta']}'))})').join(', ')}.')),
            Row(children: [Expanded(child: Align(alignment: Alignment.centerLeft, child: Buscador('Buscar tienda', (x) => setState(() => busca = x)))), const SizedBox(width: 12), Text('${l.where((t) => t['activa'] == true).length} activas de ${l.length}', style: const TextStyle(color: Tinte.tenue))]),
            const SizedBox(height: 14),
            Hoja(relleno: 0, hijo: Column(children: [for (final t in v) _FilaTienda(t, _otra)])),
          ]);
        }),
      ])),
    ])));
  }
}

class _FilaTienda extends StatelessWidget {
  const _FilaTienda(this.t, this.otra);
  final Mapa t;
  final VoidCallback otra;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.leer(context), m = Mapa.from(t['marcha'] as Map), pasos = [...listaDe(m['gestion']), ...listaDe(m['web'])], hechos = pasos.where((x) => x['hecho'] == true).length;
    final etapa = t['activa'] != true ? ('Suspendida', 'mal') : t['en_linea'] == true ? ('Web en línea', 'bien') : m['gestion_lista'] == true ? ('Armando la web', 'info') : ('Armando la gestión', 'alerta');
    final equipo = listaDe(t['equipo']), dueno = equipo.where((x) => x['rol'] == 'dueno').firstOrNull;
    return Fila(celdas: [
      Dos('${t['nombre']}', [if (t['ruc'] != null) 'RUC ${t['ruc']}' else if (t['dni'] != null) 'Personal, DNI ${t['dni']}', '${dueno?['correo'] ?? ''}'].join('\n')),
      Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [Estado(etapa.$1, etapa.$2), if (t['en_linea'] != true && t['activa'] == true) Text('$hechos de ${pasos.length} pasos', style: const TextStyle(fontSize: 14, color: Tinte.tenue))]),
      Dos('${t['ventas_30d']} ${entero(t['ventas_30d']) == 1 ? 'venta' : 'ventas'} en 30 días', '${t['prendas']} prendas, ${t['ruc'] == null && t['dni'] != null ? 'notas de venta' : 'SUNAT ${t['entorno'] == 'produccion' ? 'en producción' : 'en pruebas'}'}'),
      Dos(t['contrato_hasta'] == null ? 'Sin fecha de contrato' : 'Contrato hasta el ${fecha(DateTime.parse('${t['contrato_hasta']}'))}', t['contacto'] as String?),
    ], despues: PopupMenuButton<String>(tooltip: 'Acciones para ${t['nombre']}', itemBuilder: (_) => [
      const PopupMenuItem(value: 'entrar', child: Text('Entrar a ayudar')),
      if (t['en_linea'] == true) const PopupMenuItem(value: 'web', child: Text('Ver su web')),
      const PopupMenuItem(value: 'editar', child: Text('Contrato y dominio')),
      const PopupMenuItem(value: 'clave', child: Text('Nueva contraseña del dueño')),
      PopupMenuItem(value: 'activa', child: Text(t['activa'] == true ? 'Suspender' : 'Reactivar')),
    ], onSelected: (v) async {
      switch (v) {
        case 'entrar':
          if (await intentar(context, () => s.abrirTienda(t['id'] as String)) && context.mounted) context.go('/hoy');
        case 'web': await s.abrir(Uri.parse(s.enlaceWebDe('${t['slug']}', t['dominio'] as String?)));
        case 'editar': if (await _editar(context)) otra();
        case 'clave':
          if (dueno == null) return avisar(context, 'La tienda no tiene dueño registrado.', mal: true);
          final clave = claveSugerida();
          if (!await confirmar(context, titulo: '¿Crear otra contraseña?', texto: 'La actual de ${dueno['correo']} dejará de funcionar.', si: 'Crear contraseña') || !context.mounted) return;
          if (await intentar(context, () => s.s.funcion('equipo', {'accion': 'cambiar_clave', 'tienda_id': t['id'], 'user_id': dueno['user_id'], 'clave': clave})) && context.mounted) {
            await entregarAcceso(context, tienda: '${t['nombre']}', nombre: '${dueno['nombre']}', correo: '${dueno['correo']}', clave: clave, contacto: t['contacto'] as String?, nueva: false);
          }
        case 'activa':
          final activa = t['activa'] == true;
          if (activa && !await confirmar(context, titulo: '¿Suspender ${t['nombre']}?', texto: 'Su web sale de línea y no podrá vender ni emitir. Podrá entrar, consultar y descargar sus datos.', si: 'Suspender', peligro: true) || !context.mounted) return;
          if (await intentar(context, () => s.s.rpc('plataforma_editar_tienda', {'p_tienda': t['id'], 'p_datos': {'activa': !activa}}), listo: activa ? 'Tienda suspendida' : 'Tienda activa otra vez')) otra();
      }
    }));
  }

  Future<bool> _editar(BuildContext context) async {
    DateTime? hasta = t['contrato_hasta'] == null ? null : DateTime.parse('${t['contrato_hasta']}T00:00:00Z');
    final contacto = TextEditingController(text: t['contacto'] as String? ?? ''), dominio = TextEditingController(text: t['dominio'] as String? ?? '');
    return await abrirPanel<bool>(context, titulo: '${t['nombre']}', ancho: 460, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CampoFecha('Contrato hasta', hasta, (d) => pintar(() => hasta = d), quitar: true), const SizedBox(height: 14),
      CampoTexto('Contacto', contacto, max: 200, ayuda: 'Nombre y celular de con quién hablas'), const SizedBox(height: 14),
      CampoTexto('Dominio propio', dominio, max: 100, pista: 'tienda.com', ayuda: 'Solo si el dominio ya apunta a la web de tiendas'), const SizedBox(height: 18),
      BotonEspera('Guardar', alTocar: () async {
        await Alcance.leer(c).s.rpc('plataforma_editar_tienda', {'p_tienda': t['id'], 'p_datos': {'contrato_hasta': hasta == null ? '' : fechaIso(hasta!), 'contacto': contacto.text, 'dominio': dominio.text.trim().replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceAll('/', '')}});
        if (c.mounted) Navigator.pop(c, true);
      }),
    ]))) ?? false;
  }
}

Future<bool> crearTienda(BuildContext c) async {
  final nombre = TextEditingController(), slug = TextEditingController(), ruc = TextEditingController(), razon = TextEditingController(), dueno = TextEditingController(), correo = TextEditingController(), clave = TextEditingController(text: claveSugerida()), contacto = TextEditingController();
  final dni = TextEditingController();
  var personal = false, ejemplo = false, slugPropio = false, buscandoRuc = false, buscandoDni = false;
  const sinRuc = 'Se puede poner después', sinDni = 'Trae su nombre. No se guarda.';
  var notaRuc = sinRuc, notaDni = sinDni, razonPuesta = '', duenoPuesto = '';
  Future<Mapa> consultar(BuildContext c, String tipo, String numero) async {
    try { return await Alcance.leer(c).s.funcion('consulta-documento', {'tipo': tipo, 'numero': numero}); } on ErrorServidor catch (e) { return {'mensaje': e.mensaje}; }
  }
  // Lo que se llenó solo se retira si cambia el documento; lo escrito a mano se respeta.
  void ponerDueno(String n) { if (dueno.text.isEmpty) dueno.text = duenoPuesto = enTitulo(n); }
  void quitarDueno() { if (dueno.text == duenoPuesto) dueno.clear(); duenoPuesto = ''; }

  /// Con el RUC completo trae la razón social del padrón de SUNAT. Si es de una persona, también es el nombre del dueño.
  Future<void> porRuc(BuildContext c, StateSetter pintar, String v) async {
    if (razon.text == razonPuesta) razon.clear();
    razonPuesta = '';
    if (dni.text.length != 8) quitarDueno();
    final completo = v.length == 11 && rucValido(v);
    pintar(() { buscandoRuc = completo; notaRuc = completo ? 'Buscando en SUNAT' : v.isEmpty ? sinRuc : rucPorCompletar(v) != null ? 'Falta el último dígito' : faltanDigitos(v, 11); });
    if (!completo) return;
    final r = await consultar(c, 'ruc', v);
    if (!c.mounted || ruc.text != v) return;
    pintar(() {
      buscandoRuc = false;
      if (r['nombre'] == null) { notaRuc = '${r['mensaje'] ?? 'Escribe la razón social a mano'}'; return; }
      if (razon.text.isEmpty) razon.text = razonPuesta = '${r['nombre']}';
      if (v.startsWith('10')) ponerDueno('${r['nombre']}');
      notaRuc = r['estado'] == 'ACTIVO' && r['condicion'] == 'HABIDO' ? 'Encontrado en SUNAT' : 'En SUNAT figura ${r['estado']} y ${r['condicion']}';
    });
  }
  /// Con el DNI completo trae el nombre del dueño, que en una tienda personal es también el de quien vende.
  Future<void> porDni(BuildContext c, StateSetter pintar, String v) async {
    quitarDueno();
    if (personal) { if (razon.text == razonPuesta) razon.clear(); razonPuesta = ''; }
    pintar(() { buscandoDni = v.length == 8; notaDni = v.length == 8 ? 'Buscando' : v.isEmpty ? sinDni : faltanDigitos(v, 8); });
    if (v.length != 8) return;
    final r = await consultar(c, 'dni', v);
    if (!c.mounted || dni.text != v) return;
    pintar(() {
      buscandoDni = false;
      if (r['nombre'] == null) { notaDni = '${r['mensaje'] ?? 'Escribe el nombre a mano'}'; return; }
      ponerDueno('${r['nombre']}');
      if (personal && razon.text.isEmpty) razon.text = razonPuesta = enTitulo('${r['nombre']}');
      notaDni = r['fuente'] == 'sunat' ? 'Encontrado en SUNAT' : 'Encontrado. Confírmalo con tu cliente.';
    });
  }
  CampoTexto campoDni(String etiqueta, BuildContext c, StateSetter pintar) => CampoTexto(etiqueta, dni, key: ValueKey(etiqueta), teclado: TextInputType.number, max: 8, formatos: soloDigitos, ayuda: notaDni, alCambiar: (v) => porDni(c, pintar, v), sufijo: buscandoDni ? const Esperando() : null);
  final campoCorreo = CampoTexto('Correo', correo, teclado: TextInputType.emailAddress, max: 120);
  DateTime? hasta;
  final creada = await abrirPanel<bool>(c, titulo: 'Crear tienda', ancho: 640, cuerpo: (_) => StatefulBuilder(builder: (c, pintar) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Opciones(personal, const {false: 'Con RUC', true: 'Personal, con DNI'}, (v) {
      if (v == personal) return;
      if (razon.text == razonPuesta) razon.clear();
      razonPuesta = '';
      quitarDueno();
      ruc.clear(); dni.clear();
      pintar(() { personal = v; buscandoRuc = buscandoDni = false; notaRuc = sinRuc; notaDni = v ? 'Trae su nombre' : sinDni; });
    }), const SizedBox(height: 10),
    Text(personal ? 'Para quien vende sin RUC. Solo dará notas de venta, sin boletas ni facturas. Podrá registrar su RUC después.' : 'Para negocios que darán boletas y facturas electrónicas.', style: const TextStyle(color: Tinte.tenue)), const SizedBox(height: 16),
    Campos([
      CampoTexto('Nombre de la tienda', nombre, foco: true, max: 80, alCambiar: (v) { if (!slugPropio) slug.text = direccionWeb(v); }),
      CampoTexto('Dirección web', slug, max: 40, ayuda: 'Letras, números y guiones', alCambiar: (_) => slugPropio = true),
      if (personal) campoDni('DNI del dueño', c, pintar) else
      CampoTexto('RUC (opcional por ahora)', ruc, teclado: TextInputType.number, max: 11, formatos: soloDigitos, error: ruc.text.length == 11 && !rucValido(ruc.text) ? 'Ese RUC no existe' : null, ayuda: notaRuc, alCambiar: (v) => porRuc(c, pintar, v), sufijo: buscandoRuc ? const Esperando() : completarRuc(ruc, (v) => porRuc(c, pintar, v))),
      CampoTexto(personal ? 'Nombre completo' : 'Razón social', razon, max: 200),
      CampoFecha('Contrato hasta', hasta, (d) => pintar(() => hasta = d), quitar: true),
      CampoTexto('Contacto', contacto, max: 200, ayuda: 'Celular del cliente, para enviarle el acceso'),
    ]),
    const SizedBox(height: 22), Text('Su acceso', style: titular(18)), const SizedBox(height: 12),
    Campos([
      if (!personal) campoDni('DNI del dueño (opcional)', c, pintar),
      CampoTexto('Nombre del dueño', dueno, max: 80), personal ? campoCorreo : Ancho(campoCorreo),
      Ancho(CampoTexto('Contraseña', clave, ayuda: 'Al menos 8 caracteres. Se la entregas y luego puede cambiarla.', sufijo: IconButton(tooltip: 'Sugerir otra', onPressed: () => clave.text = claveSugerida(), icon: const Icon(Icons.refresh)))),
    ]),
    const SizedBox(height: 10),
    Interruptor('Cargar 12 prendas de ejemplo', ejemplo, (v) => pintar(() => ejemplo = v), nota: 'Para que vea cómo queda. Se borran con un botón.'), const SizedBox(height: 14),
    BotonEspera('Crear tienda y acceso', grande: true, alTocar: () async {
      if (nombre.text.trim().length < 2 || !correo.text.contains('@') || clave.text.length < 8) return avisar(c, 'Completa el nombre, el correo y una contraseña de al menos 8 caracteres.', mal: true);
      if (personal && dni.text.length != 8) return avisar(c, 'Escribe los 8 dígitos del DNI del dueño.', mal: true);
      if (!personal && ruc.text.isNotEmpty && !rucValido(ruc.text)) return avisar(c, 'Revisa el RUC: tiene 11 dígitos. También puedes dejarlo vacío.', mal: true);
      await Alcance.leer(c).s.funcion('equipo', {'accion': 'crear_tienda', 'nombre': nombre.text.trim(), 'slug': slug.text.trim(), 'ruc': personal ? '' : ruc.text, 'dni': personal ? dni.text : '', 'razon_social': razon.text, 'nombre_dueno': dueno.text.trim(), 'correo': correo.text.trim(), 'clave': clave.text,
        'contacto': contacto.text.trim(), 'contrato_hasta': hasta == null ? '' : fechaIso(hasta!), 'ejemplo': ejemplo});
      if (c.mounted) Navigator.pop(c, true);
    }),
  ])));
  if (creada != true) return false;
  if (c.mounted) await entregarAcceso(c, tienda: nombre.text.trim(), nombre: dueno.text.trim(), correo: correo.text.trim().toLowerCase(), clave: clave.text, contacto: contacto.text);
  return true;
}
