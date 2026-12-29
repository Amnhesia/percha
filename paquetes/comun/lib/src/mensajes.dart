/// Mensajes de WhatsApp ya escritos, según el momento. Cada tienda puede cambiar el texto;
/// si lo borra, vuelve el predeterminado.
library;

import 'formato.dart';
import 'modelos.dart';

class MensajeWa {
  const MensajeWa(this.clave, this.titulo, this.cuando, this.texto, this.variables, {required this.delCliente});
  final String clave, titulo, cuando, texto;
  final List<String> variables;

  /// true: lo envía el cliente desde la web. false: lo envía la tienda desde la gestión.
  final bool delCliente;
}

const mensajesWa = <MensajeWa>[
  MensajeWa('general', 'Consulta general', 'Botón flotante y contacto', 'Hola, {tienda}. Vi su página web y quisiera hacer una consulta.', ['tienda'], delCliente: true),
  MensajeWa('prenda', 'Consulta por una prenda', 'Botón en la ficha de cada prenda',
      'Hola, {tienda}. Me interesa esta prenda:\n*{prenda}*\nTalla: {talla}\nColor: {color}\nPrecio: {precio}\n{enlace}\n\n¿La tienen disponible?', ['tienda', 'prenda', 'talla', 'color', 'precio', 'enlace'], delCliente: true),
  MensajeWa('bolsa', 'Pedir la bolsa por WhatsApp', 'Botón en la bolsa', 'Hola, {tienda}. Quisiera pedir:\n{detalle}\n\nTotal: {total}\n\n¿Me ayudan a completar la compra?', ['tienda', 'detalle', 'total'], delCliente: true),
  MensajeWa('pago', 'Aviso de pago', 'Después de hacer un pedido', 'Hola, {tienda}. Soy {cliente}. Ya pagué {total} por mi pedido N.° {pedido}. Aquí va la captura.\n{enlace}', ['tienda', 'cliente', 'total', 'pedido', 'enlace'], delCliente: true),
  MensajeWa('ubicacion', 'Cómo llegar', 'Cuadro de ubicación', 'Hola, {tienda}. Quisiera confirmar la dirección y el horario para ir a la tienda.', ['tienda'], delCliente: true),
  MensajeWa('cambio', 'Cambio de prenda', 'Página de cambios', 'Hola, {tienda}. Quisiera cambiar una prenda. Mi comprobante es: ', ['tienda'], delCliente: true),
  MensajeWa('compartir', 'Compartir una prenda', 'Botón Compartir de la ficha', 'Mira esta prenda de {tienda}:\n*{prenda}* {precio}\n{enlace}', ['tienda', 'prenda', 'precio', 'enlace'], delCliente: true),
  MensajeWa('pedido_confirmado', 'Pago confirmado', 'Al cobrar un pedido', 'Hola, {cliente}. Confirmamos tu pago del pedido N.° {pedido} en {tienda}. Ya lo estamos preparando.\nSigue tu pedido aquí: {enlace}', ['tienda', 'cliente', 'pedido', 'enlace'], delCliente: false),
  MensajeWa('pedido_listo', 'Listo para recoger', 'Pedido con recojo en tienda', 'Hola, {cliente}. Tu pedido N.° {pedido} ya está listo. Te esperamos en {direccion}.\nHorario: {horario}', ['tienda', 'cliente', 'pedido', 'direccion', 'horario'], delCliente: false),
  MensajeWa('pedido_enviado', 'Pedido en camino', 'Al despachar', 'Hola, {cliente}. Tu pedido N.° {pedido} de {tienda} ya va en camino.\nSíguelo aquí: {enlace}', ['tienda', 'cliente', 'pedido', 'enlace'], delCliente: false),
  MensajeWa('shalom_enviado', 'Enviado por Shalom', 'Al anotar el envío', 'Hola, {cliente}. Tu pedido N.° {pedido} de {tienda} ya salió por Shalom hacia la agencia {agencia}.\nN.° de orden: {orden}\nCódigo: {codigo}\nMira aquí tu envío, tu pago y tu clave de recojo: {enlace}', ['tienda', 'cliente', 'pedido', 'agencia', 'orden', 'codigo', 'enlace'], delCliente: false),
  MensajeWa('shalom_llego', 'Llegó a la agencia Shalom', 'Pedido por recoger en la agencia', 'Hola, {cliente}. Tu pedido N.° {pedido} de {tienda} ya está en la agencia {agencia}.\n{direccion}\nQuien recoge debe llevar su DNI original.\nTu clave de recojo es *{clave}*. Dila solo en la agencia.\nTe faltan {saldo}. Al completar el pago verás tu clave de recojo.\nRecógelo dentro de 48 horas: después Shalom cobra por guardarlo.\n{enlace}', ['tienda', 'cliente', 'pedido', 'agencia', 'direccion', 'clave', 'saldo', 'enlace'], delCliente: false),
  MensajeWa('pedido_entregado', 'Gracias por la compra', 'Al entregar', 'Hola, {cliente}. Gracias por comprar en {tienda}. Si la talla no te quedó, escríbenos y la cambiamos.', ['tienda', 'cliente'], delCliente: false),
  MensajeWa('pedido_pendiente', 'Recordatorio de pago', 'Pedido sin pagar', 'Hola, {cliente}. Tu pedido N.° {pedido} en {tienda} está reservado por {total}. Puedes ver los datos de pago aquí: {enlace}', ['tienda', 'cliente', 'pedido', 'total', 'enlace'], delCliente: false),
  MensajeWa('pedido_parte', 'Pago por partes', 'Pedido con una parte pagada', 'Hola, {cliente}. Recibimos {pagado} de tu pedido N.° {pedido} en {tienda}. Te faltan {saldo}.\nAquí ves tus pagos y cómo completar el resto: {enlace}', ['tienda', 'cliente', 'pedido', 'total', 'pagado', 'saldo', 'enlace'], delCliente: false),
  MensajeWa('separacion', 'Prenda separada', 'Al recibir un adelanto', 'Hola, {cliente}. Separamos en {tienda}:\n{detalle}\n\nTotal: {total}\nDejaste: {pagado}\nTe falta: {saldo}\nTe lo guardamos hasta el {fecha}.', ['tienda', 'cliente', 'detalle', 'total', 'pagado', 'saldo', 'fecha'], delCliente: false),
  MensajeWa('separacion_vence', 'Recordatorio de separación', 'Antes de que venza', 'Hola, {cliente}. Tu separación en {tienda} vence el {fecha}. Te falta {saldo} para llevártela. Te esperamos.', ['tienda', 'cliente', 'saldo', 'fecha'], delCliente: false),
  MensajeWa('cobranza', 'Cobrar una deuda', 'Venta al crédito por cobrar', 'Hola, {cliente}. Te escribimos de {tienda}. Tienes {saldo} por pagar de tu compra {documento}.\nTu próxima cuota vence el {fecha}.\nPuedes pagar por Yape o Plin al {yape}.', ['tienda', 'cliente', 'saldo', 'documento', 'fecha', 'yape'], delCliente: false),
  MensajeWa('llego_talla', 'Llegó su talla', 'Cliente que pidió que le avisen', 'Hola, {cliente}. Ya llegó la talla que esperabas en {tienda}:\n*{prenda}*, talla {talla}, {color}\n{enlace}\n\n¿Te la guardamos?', ['tienda', 'cliente', 'prenda', 'talla', 'color', 'enlace'], delCliente: false),
  MensajeWa('comprobante', 'Enviar comprobante', 'Después de vender', 'Hola, {cliente}. Gracias por tu compra en {tienda}. Aquí está tu {documento} por {total}:\n{enlace}', ['tienda', 'cliente', 'documento', 'total', 'enlace'], delCliente: false),
  MensajeWa('vale', 'Enviar vale', 'Después de una devolución', 'Hola, {cliente}. Tienes un vale de {total} para usar en {tienda}. Código: *{codigo}*', ['tienda', 'cliente', 'total', 'codigo'], delCliente: false),
];

/// Completa el mensaje. Si a una línea le faltan todos sus datos, esa línea no sale.
String redactar(String clave, Map<String, String?> datos, {Map<String, String> propios = const {}}) {
  final m = mensajesWa.firstWhere((x) => x.clave == clave);
  final base = (propios[clave]?.trim().isNotEmpty ?? false) ? propios[clave]! : m.texto;
  final v = RegExp(r'\{(\w+)\}');
  final lineas = <String>[];
  for (final l in base.split('\n')) {
    final usadas = v.allMatches(l).map((x) => x.group(1)!).toList();
    if (usadas.isNotEmpty && usadas.every((k) => (datos[k] ?? '').trim().isEmpty)) continue;
    lineas.add(l.replaceAllMapped(v, (x) => datos[x.group(1)] ?? '').replaceAll(RegExp(r' {2,}'), ' ').trimRight());
  }
  return lineas.join('\n').trim();
}

/// Con [celular] abre el chat con ese número; sin él, deja elegir a quién enviar.
Uri enlaceWhatsapp(String mensaje, {String? celular}) {
  final n = (celular ?? '').replaceAll(RegExp(r'\D'), '');
  final destino = n.length == 9 ? '51$n' : n;
  return Uri.parse('https://wa.me/$destino?text=${Uri.encodeComponent(mensaje)}');
}

/// Mensaje de consulta por una prenda, con lo que el cliente ya eligió.
String mensajePrenda(DatosTienda d, Prenda p, {String? talla, String? color, String? enlace}) => redactar('prenda', {
  'tienda': d.nombre, 'prenda': p.nombre, 'talla': talla, 'color': color, 'precio': d.conPrecios && p.precio != null ? soles(p.precioFinal) : null, 'enlace': enlace,
}, propios: d.mensajes);
