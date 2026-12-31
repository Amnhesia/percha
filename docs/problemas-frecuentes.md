# Problemas frecuentes

## Entrar y publicar

**Olvidé mi contraseña y no llega el correo.** El correo de recuperación necesita [configurarse una vez](instalacion.md#correo). Mientras tanto, el dueño puede crear otra contraseña en **Ajustes, Equipo**, y la plataforma puede crear la del dueño.

**La parte de Mi web está cerrada.** Falta completar la guía **Deja tu tienda lista**, en **Hoy**.

**Una prenda no sale en la web.** Revisa que tenga el check **En la web** y que tu página esté publicada.

**Cambié el diseño y mis clientes ven el anterior.** Toca **Publicar** en el constructor.

**Hice un cambio en el código y no lo veo.** Espera a que termine **Actions** en GitHub. Si la gestión estaba abierta, toca **Actualizar** cuando lo ofrezca.

## Pagos

**El cliente yapeó y el pedido no se aprobó.** Mira **Ventas, Yape, Plin y bancos**:
- Si el pago está en **Por reconocer**, asígnalo.
- Si no aparece, revisa que el celular diga **Escuchando** y que Yape haya mostrado la notificación.
- El monto debe ser exacto. Si pagó menos, se anota como una parte.

**Una transferencia no se confirma sola.** Comprueba en orden:
1. Tu banco mostró una **notificación** en ese celular. Un correo o un SMS no basta.
2. La app tiene la versión 1.5. Mira si el aviso está en **Avisos del banco que no entendí** y compártelo con quien te dio Percha.
3. En la gestión, mira **Por reconocer**: si dos pedidos esperan el mismo monto, tú eliges.

**Aprobé un pago en el pedido equivocado.** Abre el pedido y quita el pago, antes de emitir el comprobante. Vuelve a **Por reconocer**.

**El pago está completo y no salió el comprobante.** El pedido muestra el motivo. Lo más común es un RUC que SUNAT no reconoce: corrígelo y toca **Emitir comprobante**.

## Comprobantes

**Dice «Por enviar».** SUNAT o internet fallaron. Se vuelve a intentar solo cada pocos minutos.

**Dice «Rechazado».** Ábrelo para ver el motivo que dio SUNAT y toca **Corregir y emitir**.

**Los comprobantes dicen que son de prueba.** Tu tienda sigue en el entorno de pruebas. Ver [cómo emitir de verdad](facturacion-sunat.md#emitir-de-verdad).

## Envíos por Shalom

**Dice «Falta conectar tu cuenta».** Actualiza Percha Cobros a la versión 1.5 y toca **Conectar mi cuenta de Shalom**. El mensaje se va cuando se lee el primer envío.

**La cuenta está conectada y el pedido no avanza.** Comprueba en orden:
1. Abre Percha Cobros y toca **Revisar mis envíos ahora**. La pantalla dice qué pasó con cada pedido.
2. El número y el código anotados son los de tu ticket.
3. Si dice que Shalom no dejó seguir, toca **Entrar a Shalom** y entra tú con tu cuenta.

Mientras tanto, marca **Llegó a la agencia** a mano.

**El cliente no ve su clave de recojo.** Aparece solo cuando su pago está completo.

**El cliente no ve una fecha estimada.** Escribe la **Demora por Shalom** en **Mi web, Entregas y pagos**. Cuenta para los envíos que anotes después.

## Percha Cobros

Ver [Si algo falla](percha-cobros.md#si-algo-falla).

## Reportar un problema

Abre un [issue en GitHub](https://github.com/Amnhesia/percha/issues) con lo que hiciste, lo que esperabas y lo que pasó. El repositorio es público: **no pongas** datos de clientes, contraseñas ni capturas con información real.
