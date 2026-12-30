import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

import '../control.dart';
import '../marco_web.dart';

class _Texto extends StatelessWidget {
  const _Texto(this.titulo, this.parrafos, {this.pie});
  final String titulo;
  final List<String> parrafos;
  final Widget? pie;
  @override
  Widget build(BuildContext context) {
    final s = Alcance.de(context).estilo;
    return MarcoWeb(titulo: titulo, hijo: Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(titulo, style: s.titulo('L', disponible: 680)), for (final p in parrafos) Padding(padding: const EdgeInsets.only(top: 16), child: Text(p, style: s.cuerpo(t: 17, altura: 1.6))), if (pie != null) Padding(padding: const EdgeInsets.only(top: 26), child: pie),
    ]))));
  }
}

class PaginaCambios extends StatelessWidget {
  const PaginaCambios({super.key});
  @override
  Widget build(BuildContext context) {
    final c = Alcance.de(context), d = c.datos, t = '${d?.web['cambios'] ?? ''}'.trim();
    return _Texto('Cambios y devoluciones', t.isNotEmpty ? t.split(RegExp(r'\n+')) : ['Para cambiar una prenda, tráela con su comprobante y la etiqueta puesta.', 'Escríbenos y coordinamos el cambio.'],
      pie: d?.whatsapp == null ? null : FilledButton.icon(onPressed: () => c.escribir(redactar('cambio', {'tienda': d!.nombre}, propios: d.mensajes)), style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0B7A5B), foregroundColor: Colors.white), icon: const IconoWhatsapp(t: 20), label: const Text('Pedir un cambio')));
  }
}

class PaginaPrivacidad extends StatelessWidget {
  const PaginaPrivacidad({super.key});
  @override
  Widget build(BuildContext context) {
    final d = Alcance.de(context).datos, quien = d == null ? '' : '${d.tienda['razon_social'] ?? d.nombre}', correo = '${d?.tienda['correo'] ?? ''}';
    return _Texto('Cómo cuidamos tus datos', [
      '$quien usa tu nombre, celular, correo, documento y dirección solo para atender tu pedido, emitir tu comprobante y responder tus consultas.',
      'No vendemos tus datos. Los comprobantes se envían a SUNAT porque la ley lo exige, y se conservan durante el plazo que esta fija.',
      'Si escribes tu DNI o tu RUC en un pedido, lo consultamos en datos.org.pe o en el padrón de SUNAT para llenar tu nombre. No guardamos esa consulta. Si prefieres, deja el DNI vacío y escribe tus datos.',
      'Si pides tu envío por Shalom, le damos el nombre, el documento y el celular de quien recoge: los necesita para entregar el paquete. Para mostrarte por dónde va, leemos los avisos que Shalom manda a nuestro celular o consultamos su número de orden en 17TRACK, sin darle tus datos.',
      'El mapa lo muestra Google Maps, y WhatsApp se abre en su propia aplicación: cada uno aplica su política de privacidad.',
      'Contamos cuántas visitas tiene esta página, sin guardar quién entra, su ubicación ni su equipo. Si pides que te avisemos de una talla, borramos tu celular 30 días después de escribirte, o a los 6 meses si no llega.',
      'Puedes pedir ver, corregir o borrar tus datos ${correo.isNotEmpty ? 'escribiendo a $correo' : 'escribiéndonos por WhatsApp'}, según la Ley 29733 de Protección de Datos Personales.',
    ]);
  }
}

/// Siempre está cuando la tienda permite el mapa, aunque no haya puesto el cuadro «Dónde estamos» en su página.
class PaginaUbicacion extends StatelessWidget {
  const PaginaUbicacion({super.key});
  @override
  Widget build(BuildContext context) {
    final cuadro = [for (final p in Alcance.de(context).diseno?.paginas ?? const <Pagina>[]) ...p.bloques].where((b) => b.tipo == 'ubicacion').firstOrNull;
    return MarcoWeb(titulo: 'Dónde estamos', ancho: false, hijo: LienzoPagina(bloques: [Bloque(id: 'ubicacion', tipo: 'ubicacion', p: {...?cuadro?.p, 'titulo': 'Dónde estamos', 'talla': 'L', 'alto': 'L', 'fondo': ''})]));
  }
}
