/// Entrar. No hay registro: los accesos los crea la plataforma.
library;

import 'package:comun/comun.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../piezas/comunes.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';

/// Manda el enlace al correo. Dice lo mismo exista o no la cuenta, para no revelar quién la tiene.
Future<void> _olvide(BuildContext c, String escrito) async {
  final correo = TextEditingController(text: escrito.trim());
  final enviado = await abrirPanel<bool>(c, titulo: 'Crear otra contraseña', ancho: 420, cuerpo: (_) => Builder(builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const Text('Te mandamos un enlace a tu correo para que crees una nueva.', style: TextStyle(color: Tinte.tenue)), const SizedBox(height: 16),
    CampoTexto('Tu correo', correo, foco: true, teclado: TextInputType.emailAddress, max: 120), const SizedBox(height: 18),
    BotonEspera('Enviar enlace', alTocar: () async {
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(correo.text.trim())) throw ErrorServidor('Revisa el correo.');
      final r = await Alcance.leer(c).s.funcion('acceso', {'accion': 'pedir', 'correo': correo.text.trim()});
      if (c.mounted) Navigator.pop(c, r['enviado'] == true);
    }),
  ])));
  if (enviado == null || !c.mounted) return;
  await abrirPanel<void>(c, titulo: enviado ? 'Revisa tu correo' : 'Pídela a tu tienda', ancho: 420, cuerpo: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text(enviado ? 'Si ${correo.text.trim()} tiene acceso a Percha, en unos minutos te llegará un enlace. Vale 30 minutos. Mira también en Spam.' : 'Por ahora no enviamos correos. Pide una contraseña nueva a quien administra tu tienda.'), const SizedBox(height: 18), FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendido')),
  ]));
}

/// La abre el enlace del correo.
class PantallaClave extends StatefulWidget {
  const PantallaClave(this.token, {super.key});
  final String token;
  @override
  State<PantallaClave> createState() => _PantallaClaveState();
}

class _PantallaClaveState extends State<PantallaClave> {
  final una = TextEditingController(), otra = TextEditingController();
  bool lista = false;

  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: Colors.white, body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(28), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: AutofillGroup(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Semantics(header: true, child: Text(lista ? 'Contraseña cambiada' : 'Crea tu contraseña', style: titular(32))), const SizedBox(height: 10),
    if (lista) ...[const Text('Ya puedes entrar con ella. En los otros equipos se cerró la sesión.', style: TextStyle(color: Tinte.tenue, fontSize: 16)), const SizedBox(height: 22), FilledButton(onPressed: () => context.go('/entrar'), child: const Text('Entrar'))]
    else ...[
      const Text('Usa al menos 8 caracteres. Mejor si no la usas en otra página.', style: TextStyle(color: Tinte.tenue, fontSize: 16)), const SizedBox(height: 22),
      CampoClave('Contraseña nueva', una), const SizedBox(height: 14), CampoClave('Escríbela otra vez', otra), const SizedBox(height: 20),
      BotonEspera('Guardar contraseña', alTocar: () async {
        if (una.text.length < 8) throw ErrorServidor('La contraseña debe tener al menos 8 caracteres.');
        if (una.text != otra.text) throw ErrorServidor('Las dos contraseñas no son iguales.');
        await Alcance.leer(context).s.funcion('acceso', {'accion': 'cambiar', 'token': widget.token, 'clave': una.text});
        if (mounted) setState(() => lista = true);
      }),
      const SizedBox(height: 10), TextButton(onPressed: () => context.go('/entrar'), child: const Text('Volver')),
    ],
  ])))))));
}

class PantallaEntrar extends StatefulWidget {
  const PantallaEntrar({super.key, this.demo = Config.demo});

  /// En la demostración se entra con un toque: las cuentas son de muestra.
  final bool demo;
  @override
  State<PantallaEntrar> createState() => _PantallaEntrarState();
}

class _PantallaEntrarState extends State<PantallaEntrar> {
  final correo = TextEditingController(), clave = TextEditingController();
  String? error;
  bool entrando = false;

  Future<void> _entrar() async {
    if (entrando) return;
    if (!correo.text.contains('@') || clave.text.isEmpty) return setState(() => error = 'Escribe tu correo y tu contraseña.');
    setState(() { entrando = true; error = null; });
    try {
      await Alcance.leer(context).entrar(correo.text, clave.text);
    } on ErrorServidor catch (e) {
      if (mounted) setState(() { error = e.mensaje; entrando = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final angosto = MediaQuery.sizeOf(context).width < 900;
    final formulario = Center(child: SingleChildScrollView(padding: const EdgeInsets.all(28), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: AutofillGroup(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (angosto) const Padding(padding: EdgeInsets.only(bottom: 26), child: Align(alignment: Alignment.centerLeft, child: SizedBox(width: 78, height: 104, child: CustomPaint(painter: PintorPrenda('casaca', Tinte.cochinilla, percha: Tinte.chilca))))),
      Semantics(header: true, child: Text('Entra a tu tienda', style: titular(32))),
      const SizedBox(height: 8),
      const Text('Usa el correo y la contraseña que te entregaron.', style: TextStyle(color: Tinte.tenue, fontSize: 16)),
      const SizedBox(height: 26),
      TextField(controller: correo, autofocus: !angosto, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.username, AutofillHints.email], textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Correo')),
      const SizedBox(height: 14),
      CampoClave('Contraseña', clave, alEnviar: (_) => _entrar()),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 14), child: Semantics(liveRegion: true, child: Aviso(error!, clase: 'mal'))),
      const SizedBox(height: 20),
      FilledButton(onPressed: entrando ? null : _entrar, style: FilledButton.styleFrom(minimumSize: const Size(64, 54)), child: Text(entrando ? 'Entrando' : 'Entrar')),
      const SizedBox(height: 18),
      if (!widget.demo) Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => _olvide(context, correo.text), child: const Text('¿Olvidaste tu contraseña?')))
      else ...[
        const Aviso('Demostración: lo que hagas se guarda solo en este navegador y nada llega a SUNAT. No escribas datos reales.', clase: 'info'),
        const SizedBox(height: 14),
        for (final (icono, texto, cuenta) in const [(Icons.storefront_outlined, 'Entrar como dueña de Retama', 'retama@percha.demo'), (Icons.key_outlined, 'Entrar como administrador', 'plataforma@percha.demo')])
          Padding(padding: const EdgeInsets.only(bottom: 10), child: OutlinedButton.icon(onPressed: entrando ? null : () { correo.text = cuenta; clave.text = 'percha-demo'; _entrar(); }, icon: Icon(icono), label: Text(texto))),
      ],
    ])))));
    if (angosto) return Scaffold(backgroundColor: Colors.white, body: SafeArea(child: formulario));
    return Scaffold(backgroundColor: Colors.white, body: Row(children: [
      Expanded(flex: 11, child: ColoredBox(color: Tinte.chilca, child: ExcludeSemantics(child: LayoutBuilder(builder: (_, m) => Stack(children: [
        Positioned(left: 0, right: 0, top: m.maxHeight * .14, child: Container(height: 6, color: const Color(0xFF8FA99E))),
        for (final (i, (f, c)) in const [('jean', Color(0xFF4A6A9A)), ('polera', Tinte.qolle), ('casaca', Tinte.cochinilla), ('vestido', Color(0xFFE9E2D2)), ('camisa', Color(0xFF9DBBD6))].indexed)
          Positioned(left: m.maxWidth * (-.03 + i * .185), top: m.maxHeight * .14 - m.maxWidth * .024, width: m.maxWidth * .33, height: m.maxWidth * .45, child: CustomPaint(painter: PintorPrenda(f, c, percha: const Color(0xFFC5D3CB)))),
        Positioned(left: 44, right: 44, bottom: 48, child: Text('Cada talla en su lugar', style: titular((m.maxWidth / 13).clamp(30, 62), color: Colors.white))),
      ]))))),
      Expanded(flex: 9, child: formulario),
    ]));
  }
}

/// Para quien trabaja en más de una tienda.
class PantallaElegir extends StatelessWidget {
  const PantallaElegir({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context);
    return Scaffold(body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('¿A qué tienda entras?', style: titular(28)), const SizedBox(height: 18),
      for (final t in s.tiendas) Padding(padding: const EdgeInsets.only(bottom: 10), child: BotonEspera('${(t['tiendas'] as Map)['nombre']}', tenue: true, icono: Icons.storefront_outlined, alTocar: () async {
        await s.abrirTienda(t['tienda_id'] as String);
        if (context.mounted) context.go('/hoy');
      })),
      const SizedBox(height: 8), TextButton(onPressed: s.salir, child: const Text('Salir')),
    ])))));
  }
}
