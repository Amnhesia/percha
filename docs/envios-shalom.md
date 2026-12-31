# Envíos por Shalom

Tu cliente elige una agencia de Shalom de todo el Perú y recoge ahí. Con tu cuenta de Shalom Pro, Percha Cobros revisa en qué va cada paquete y actualiza el pedido.

- [Activar los envíos](#activar-los-envíos)
- [Despachar un pedido](#despachar-un-pedido)
- [Seguimiento en el ticket pagado](#seguimiento-en-el-ticket-pagado)
- [Rastreo con tu cuenta de Shalom Pro](#rastreo-con-tu-cuenta-de-shalom-pro)
- [Leer los avisos de Shalom, opcional](#leer-los-avisos-de-shalom-opcional)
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
| En la agencia | Shalom muestra que llegó, o la tienda lo confirmó. |
| Entregado | Se confirmó la entrega por rastreo, en la tienda o con **Ya lo recogí**. |

**Actualizar envío** consulta el último estado guardado por Percha. El comprobante abierto lo consulta también cada 20 segundos hasta la entrega. Los cambios llegan cuando la tienda revisa sus envíos o los marca a mano. Una fecha estimada nunca confirma la llegada.

Si nadie revisa los envíos, el último estado puede quedar desactualizado.

El comprobante muestra las etapas y sus fechas. El ticket impreso y el PDF conservan el avance disponible al generarse. Los códigos, la clave y los movimientos detallados se consultan en el enlace privado del pedido.

Para que el seguimiento también aparezca al abrir directamente un comprobante de WhatsApp o correo, [actualiza el servidor](instalacion.md#en-tu-servidor) con la migración `20261230220000_ticket_shalom.sql`. Hasta entonces, abre el pedido pagado y toca **Ver comprobante** en la misma pestaña.

## Rastreo con tu cuenta de Shalom Pro

Shalom pide una cuenta de Shalom Pro para rastrear. [Percha Cobros](percha-cobros.md) abre la página de Shalom en tu celular, tú entras con tu cuenta y la app busca ahí cada envío que registraste en Percha. No se paga.

**La primera vez:**

1. Ten Percha Cobros 1.5 o más nueva en el celular de la tienda.
2. Toca **Conectar mi cuenta de Shalom** y entra con tu correo y tu contraseña de Shalom Pro.

**Desde ahí se revisan solos,** cada 4 horas de 7 de la mañana a 10 de la noche y cada vez que abres la app. No tienes que dejarla abierta. Android puede retrasar una revisión si el celular ahorra batería.

Para hacerlo en el momento, toca **Revisar mis envíos ahora**. Para dejar de hacerlo, **Apagar la revisión automática**.

Si Shalom cierra tu sesión o pide comprobar que eres una persona, la app se detiene y te manda un aviso. Toca **Entrar a Shalom**, entra tú y la revisión sigue sola.

| Shalom dice | En Percha |
|---|---|
| Envío no confirmado | No cambia. Shalom todavía no recibe el paquete |
| En origen | Shalom recibió el paquete |
| En tránsito, En reparto | En camino |
| En destino | En la agencia. Al cliente le llega un correo, si dejó el suyo |
| Entregado | Entregado, si ya se emitió su comprobante |
| Demora, rechazado, cambió de destino o retornó | Una alerta en el pedido, para que lo revises |

**Lo que conviene saber:**

- **Tu contraseña no pasa por Percha.** La escribes en la página de Shalom. La sesión queda solo en ese celular, y se borra con **Quitar mi cuenta de Shalom** o al desvincularlo.
- **El número y el código deben ser los de tu ticket.** Shalom acepta de 8 a 10 dígitos y un código de 4 letras o números. Si un dato no sirve, la app te dice en qué pedido.
- **No mueve un pedido por error.** El estado vale solo si Shalom lo muestra junto al mismo número. Si el envío es anterior al pedido, te pide revisar el número.
- **Si Shalom pone un freno, la app se detiene.** Su página tiene una protección contra robots. Percha no la evita: intenta más tarde.
- **Si Shalom cierra tu sesión,** vuelve a entrar y la revisión sigue sola.

> No encontramos una conexión oficial de Shalom para tiendas. Percha usa su página, con tu cuenta, y Shalom puede cambiarla o limitarla cuando quiera. Si envías mucho, pídele a Shalom una conexión autorizada.

**Además:**

- Cuando el paquete llegó, o un día después de enviarlo, el cliente tiene el botón **Ya lo recogí**. Sale solo si ya se emitió su comprobante.
- Si pasa la fecha y no llegó, el pedido te avisa: «Ya debería haber llegado».
- La fecha estimada sale de la demora que escribiste. Desde 5 envíos a la misma región, se calcula con lo que de verdad demoraron.
- También puedes marcar **Llegó a la agencia** a mano, con o sin rastreo.

## Leer los avisos de Shalom, opcional

Si la app de Shalom manda notificaciones a ese celular, Percha Cobros también puede leerlas. Toca **Leer los avisos de Shalom**. No está comprobado qué avisos manda Shalom ni cuándo, así que no dependas solo de esto.

Los avisos pendientes se guardan si no hay internet y se envían al recuperarla. Si en **Pedidos** aparece una alerta de que el celular lleva 45 minutos sin confirmar la lectura, revisa los permisos, internet y el ahorro de batería.

## Avisos por reconocer

Si un aviso no dice de qué pedido es, o su texto no se entiende, aparece arriba en **Ventas, Pedidos de la web**. Toca **Elegir pedido**, di qué avisó Shalom y toca el pedido. Si Shalom usa otro número para ese paquete, Percha lo recuerda para la próxima.

**Una entrega nunca se adivina.** Solo se marca si el aviso trae el número del paquete, si tú lo eliges o si el cliente lo confirma.

Los avisos con varias órdenes o con una fecha inválida quedan para revisar. Usa **Ver más avisos de Shalom** o **Ver más pedidos** para seguir consultando. Cuando hay muchos envíos, **Elegir pedido** permite buscar por orden, número de pedido o nombre. Después de 45 días, el rastreo automático necesita el número y el código de orden en el aviso de la app para evitar confundir números reutilizados.

## 17TRACK, ya no se ofrece

17TRACK consulta la página pública de Shalom, que ahora pide una cuenta. **No pagues por ese servicio.** La opción solo aparece en las tiendas que ya lo tenían conectado.

Lo que sigue describe cómo funciona para ellas. El [cupo de 17TRACK](https://help.17track.net/hc/en-us/articles/37575217580825-Plan-Details) se usa al registrar un número. Solo se envían el número de orden y el identificador del transportista.

Supabase programa la revisión cada media hora, en los minutos 09 y 39. GitHub Actions pide una revisión de respaldo en los minutos 24 y 54. Percha omite la tienda si ya tomó un turno en los últimos 25 minutos. El horario de GitHub puede retrasarse. Si no hay envíos pendientes o la tienda no tiene cuenta conectada, no se consulta a 17TRACK. El repositorio no recibe órdenes, clientes ni credenciales.

Con la migración `20261231010000_verificar_shalom.sql`, se revisan hasta 200 pedidos por turno y tienda, dando prioridad a los que llevan más tiempo sin consulta. Solo participan envíos activos de los últimos 30 días. Los despachos más antiguos requieren comprobar el estado en la agencia o en Shalom. Después de aplicar las migraciones, actualiza también la función `percha-rastreo` con el instalador de Percha para que el respaldo informe errores de proveedor y omita los correos de llegada.

Desde esa migración, los SMS, WhatsApp, las preguntas y los mensajes ambiguos quedan para revisar. La app de Shalom debe aportar una orden que identifique un solo paquete de la tienda para cerrar una entrega automáticamente. La coincidencia del nombre de un contacto no acredita el origen del aviso.

## Lo que no hace

- **No resuelve ni evita el CAPTCHA de Shalom.** Si aparece, te avisa y espera a que entres. Tampoco te pide tu contraseña fuera de la página de Shalom.
- **No registra el paquete por ti.** Eso se hace en Shalom.
- **Puede faltar un movimiento.** Si Shalom no muestra el estado, se conserva el último. Comprueba la orden antes de marcar una llegada o entrega.
- **Shalom puede cambiar su página.** Entonces la app dirá que no mostró el estado, y habrá que ajustarla.
