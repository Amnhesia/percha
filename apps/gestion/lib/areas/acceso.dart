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
      if (!widget.demo) const Text('¿Olvidaste tu contraseña? Pide una nueva a quien administra tu tienda.', style: TextStyle(color: Tinte.tenue, fontSize: 14))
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
