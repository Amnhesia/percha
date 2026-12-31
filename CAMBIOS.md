# Historial de cambios

Lo más nuevo, primero.

## 31 de diciembre de 2026

- **Percha Cobros 1.4: tus envíos, con tu cuenta de Shalom Pro.** Entras una vez en la página de Shalom, tocas **Revisar mis envíos** y cada pedido se actualiza con el estado real. Percha no ve tu contraseña.
- El comprador ya no ve el botón que lo mandaba a la web de Shalom, porque ahora le pediría una cuenta.
- 17TRACK deja de ofrecerse: consulta la página pública de Shalom, que ahora pide iniciar sesión.

## 30 de diciembre de 2026

- **Percha Cobros 1.3.** Cada celular queda unido a una sola tienda y no se toman avisos anteriores a la vinculación. Los celulares con la 1.2 siguen vinculados al actualizarse.
- **Avisos de Shalom más estrictos.** Solo la app de Shalom, con el número de orden o el código, mueve un pedido sola. Los SMS, los WhatsApp y los avisos dudosos quedan por reconocer.
- El avance del envío también se ve en el comprobante y en su PDF.
- Cada tienda puede apagar la emisión automática del comprobante.
- **Documentación completa** en la carpeta `docs`, con capturas de cada parte.
- **Rastreo propio y gratuito de Shalom.** Percha Cobros 1.2 lee los avisos de Shalom y el pedido avanza solo. Avisos por reconocer, fecha estimada de llegada y botón «Ya lo recogí» para el comprador.
- **Rastreo con 17TRACK**, opcional, con la cuenta de cada tienda.
- Se quitaron de `package.json` los atajos `db:push` y `functions:deploy`, que podían afectar a ROM Systems. En su lugar están `npm run revisar` y `npm run instalar`.

## 29 de diciembre de 2026

- **Envío por Shalom a todo el Perú**, con la lista de agencias que publica su web.
- **Pagos por partes**, comprobante automático al completar el pago y estado detallado del pedido.
- La web llena los datos del comprador con su DNI o RUC.
- La gestión siempre carga lo último publicado y avisa cuando hay una versión nueva.
- **Percha Cobros 1.1:** vincular con un QR, inicio automático y reconexión.
- **Percha Cobros:** los Yapes y Plines se confirman solos.
- **Guías de remisión** electrónicas.
- **Vender sin internet.**
- Enlaces con foto y precio, contraseña por correo y pago en línea con Culqi.
- Promociones, guía de medidas, «avísame cuando llegue» y visitas de la web.
- Gastos y ganancia real, ventas al crédito y registro de cambios.
- Locales, reservas de pedidos y separaciones con adelanto.
- Ubicación de la tienda en el mapa.
- Tiendas personales, con DNI y sin RUC.

## 28 de diciembre de 2026

- Primera versión: gestión, web de la tienda con constructor, facturación electrónica SUNAT y pedidos.
- Completar datos por RUC y DNI.
- Demostración completa en GitHub Pages, sin servidor.
- Percha puede compartir un proyecto de Supabase con ROM Systems sin afectarlo.
