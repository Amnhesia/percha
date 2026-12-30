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

Para contrastar los avisos del celular, entra a **Mi web → Entregas y pagos → Usar 17TRACK** y conecta la cuenta de esa tienda. El [cupo de 17TRACK](https://help.17track.net/hc/en-us/articles/37575217580825-Plan-Details) se usa al registrar un número. Solo se envían el número de orden y el identificador del transportista.

Supabase programa la revisión cada media hora, en los minutos 09 y 39. GitHub Actions pide una revisión de respaldo en los minutos 24 y 54. Percha omite la tienda si ya tomó un turno en los últimos 25 minutos. El horario de GitHub puede retrasarse. Si no hay envíos pendientes o la tienda no tiene cuenta conectada, no se consulta a 17TRACK. El repositorio no recibe órdenes, clientes ni credenciales.

Con la migración `20261231010000_verificar_shalom.sql`, se revisan hasta 200 pedidos por turno y tienda, dando prioridad a los que llevan más tiempo sin consulta. Solo participan envíos activos de los últimos 30 días. Los despachos más antiguos requieren comprobar el estado en la agencia o en Shalom. Después de aplicar las migraciones, actualiza también la función `percha-rastreo` con el instalador de Percha para que el respaldo informe errores de proveedor y omita los correos de llegada.

Desde esa migración, los SMS, WhatsApp, las preguntas y los mensajes ambiguos quedan para revisar. La app de Shalom debe aportar una orden que identifique un solo paquete de la tienda para cerrar una entrega automáticamente. La coincidencia del nombre de un contacto no acredita el origen del aviso.

## Lo que no hace

- **No se conecta directamente con Shalom.** El respaldo usa la API de 17TRACK. Percha no automatiza el CAPTCHA del sitio de Shalom ni pide tus claves de Shalom Pro.
- **No registra el paquete por ti.** Eso se hace en Shalom.
- **Puede faltar un movimiento.** Si no hay un aviso ni confirmación del proveedor, se conserva el último estado. Comprueba la orden antes de marcar una llegada o entrega.
- Los textos de Shalom pueden cambiar. Se ajustan en el servidor (`percha_privado.leer_shalom`), casi siempre sin reinstalar la app.
