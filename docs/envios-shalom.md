# Envíos por Shalom

Tu cliente elige una agencia de Shalom de todo el Perú y recoge ahí. Percha rastrea el paquete gratis, con los avisos que Shalom ya le manda a tu celular.

- [Activar los envíos](#activar-los-envíos)
- [Despachar un pedido](#despachar-un-pedido)
- [Seguimiento en el ticket pagado](#seguimiento-en-el-ticket-pagado)
- [Rastreo automático y gratis](#rastreo-automático-y-gratis)
- [Avisos por reconocer](#avisos-por-reconocer)
- [Lo que no hace](#lo-que-no-hace)

## Activar los envíos

![Shalom en Entregas y pagos](imagenes/gestion-entregas.webp)

En **Mi web, Entregas y pagos**:

1. Enciende **Envío por Shalom a todo el Perú**.
2. Elige quién paga el envío: **el cliente a Shalom, al recoger**, o tú se lo cobras en el pedido con un precio fijo.
3. Escribe la **Demora por Shalom**, por ejemplo «2 a 4 días». Con eso el cliente ve una fecha estimada.
4. Toca **Guardar**.

Shalom se ofrece solo si tu tienda acepta algún pago por adelantado, como Yape, Plin o transferencia.

## Despachar un pedido

1. En el pedido toca **Copiar datos para Shalom**: agencia, nombre, documento y celular de quien recoge.
2. Registra el paquete en Shalom, como siempre.
3. Toca **Enviar por Shalom** y anota lo que dice tu ticket: número de orden, código y clave de recojo.
4. Envía el mensaje de WhatsApp que aparece listo.

El cliente ve la **clave de recojo solo cuando su pago está completo**. Sin ella, Shalom no entrega el paquete.

## Seguimiento en el ticket pagado

Al completar el pago, el cliente puede descargar el **Ticket de pago** y seguir el envío en su pedido. Si la tienda emite manualmente, verá **Comprobante pendiente de emisión** hasta que esté listo. En ambos modos aparecerá **Ver comprobante** al emitirlo, aunque la tienda nunca lo envíe por WhatsApp. El avance continúa visible después de la entrega.

| Etapa | Cuándo aparece |
|---|---|
| En preparación | Se confirmó el pago y falta registrar el despacho. |
| En camino | La tienda registró el envío por Shalom. |
| En la agencia | Se recibió un aviso de llegada o la tienda la confirmó. |
| Entregado | Se confirmó la entrega por rastreo, en la tienda o con **Ya lo recogí**. |

**Actualizar envío** consulta el último estado guardado por Percha. El comprobante abierto lo consulta también cada 20 segundos hasta la entrega. Los cambios dependen de los avisos que reciba la tienda o de lo que marque el equipo. Una fecha estimada nunca confirma la llegada.

Con Percha Cobros puedes registrar envíos y consultar sus estados sin un cupo por pedido. Cada consulta vuelve a leer lo guardado en Percha. Si el celular pierde la conexión, reintenta enviar los avisos pendientes al recuperarla. Si Shalom no envía un aviso o el celular no lo recibe, el último estado puede quedar desactualizado.

El comprobante muestra las etapas y sus fechas. El ticket impreso y el PDF conservan el avance disponible al generarse. Los códigos, la clave y los movimientos detallados se consultan en el enlace privado del pedido.

Para que el seguimiento también aparezca al abrir directamente un comprobante de WhatsApp o correo, [actualiza el servidor](instalacion.md#en-tu-servidor) con la migración `20261230220000_ticket_shalom.sql`. Hasta entonces, abre el pedido pagado y toca **Ver comprobante** en la misma pestaña.

## Rastreo automático y gratis

[Percha Cobros](percha-cobros.md) lee en tu celular los avisos de Shalom y mueve el pedido: **en camino**, **en la agencia** y **entregado**. No necesita otra cuenta ni se paga.

Percha no fija un cupo de envíos ni de consultas al ticket. El celular guarda los avisos pendientes si pierde internet y los envía en grupos de 40 al recuperar la conexión. El volumen que puede atender la tienda depende de la conexión, del celular y de la capacidad del servidor.

**Para activarlo:**

1. Ten Percha Cobros 1.2 o más nueva en el celular de la tienda.
2. Instala ahí la app de Shalom, entra con la cuenta con la que registras tus envíos y permite sus notificaciones.
3. En Percha Cobros toca **Activar el rastreo**.
4. En **Mi web, Entregas y pagos** debe decir «Activado en…».

**Qué pasa después:**

- El cliente ve cada movimiento en su enlace.
- Si en **Pedidos** aparece una alerta de que el celular lleva 45 minutos sin confirmar la lectura, revisa los permisos, internet y el ahorro de batería. Puedes marcar la llegada a mano.
- El aviso con el número de orden mueve solo su pedido.
- Cuando el paquete llegó, o un día después de enviarlo, el cliente tiene el botón **Ya lo recogí**. Sale solo si ya se emitió su comprobante.
- Si pasa la fecha y no llegó, el pedido te avisa: «Ya debería haber llegado».
- La fecha estimada sale de la demora que escribiste. Desde 5 envíos a la misma región, se calcula con lo que de verdad demoraron.

También puedes marcar **Llegó a la agencia** a mano, con o sin rastreo.

## Avisos por reconocer

Si un aviso no dice de qué pedido es, o su texto no se entiende, aparece arriba en **Ventas, Pedidos de la web**. Toca **Elegir pedido**, di qué avisó Shalom y toca el pedido. Si Shalom usa otro número para ese paquete, Percha lo recuerda para la próxima.

**Una entrega nunca se adivina.** Solo se marca si el aviso trae el número del paquete, si tú lo eliges o si el cliente lo confirma.

Los avisos con varias órdenes o con una fecha inválida quedan para revisar. Usa **Ver más avisos de Shalom** o **Ver más pedidos** para seguir consultando. Cuando hay muchos envíos, **Elegir pedido** permite buscar por orden, número de pedido o nombre. Después de 45 días, el rastreo automático necesita el número y el código de orden en el aviso de la app para evitar confundir números reutilizados.

## 17TRACK, opcional

Es un servicio externo que también rastrea Shalom. Trae [200 envíos gratis una sola vez](https://plus.17track.net/docs/guides/quickstart) y después se paga. Con el celular no hace falta. Se conecta en la misma tarjeta, con **Usar 17TRACK**. Solo recibe el número de orden, sin datos del cliente.

## Lo que no hace

- **No se conecta directamente con Shalom.** Shalom no publica una API para terceros. Su página de rastreo pide un captcha, y Percha no lo salta ni pide tus claves de Shalom Pro.
- **No registra el paquete por ti.** Eso se hace en Shalom.
- **No puede avisar lo que Shalom no avisa.** Si la app de Shalom no muestra una notificación, Percha no se entera.
- Los textos de Shalom pueden cambiar. Se ajustan en el servidor (`percha_privado.leer_shalom`), casi siempre sin reinstalar la app.
