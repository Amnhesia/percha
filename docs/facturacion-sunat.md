# Facturación SUNAT

![Ajustes de facturación](imagenes/gestion-sunat.webp)

Todas las tiendas empiezan en el **entorno de pruebas de SUNAT**: puedes practicar todo, sin valor tributario. La firma y el envío ocurren en el servidor, nunca en el navegador.

> Consulta con tu contador antes de emitir de verdad: régimen, impuestos, series y numeración dependen de tu negocio.

## Con RUC o sin RUC

| | Tienda con RUC | Tienda personal, con DNI |
|---|---|---|
| Boletas y facturas electrónicas | Sí | No |
| Notas de venta (control interno, no van a SUNAT) | Sí | Sí |
| Guías de remisión | Sí | No |

Una tienda personal puede registrar su RUC después, en **Ajustes**.

## Emitir de verdad

En **Ajustes, Facturación SUNAT**:

1. **Datos.** Registra RUC, razón social, dirección y distrito.
2. **Certificado digital.** Carga tu archivo `.pfx` o `.p12` con su contraseña.
3. **Clave SOL.** Usa un usuario SOL **secundario**, con permiso para enviar comprobantes. No uses el principal.
4. **Series.** Si vienes de otro sistema, indica tus series y el último número usado, para no repetirlos.
5. **Pasar a producción.** Solo el dueño puede hacerlo. Se puede volver a pruebas.

El certificado y la clave quedan cifrados y nadie los puede volver a leer desde la aplicación.

## Qué pasa con cada venta

| Estado | Qué significa |
|---|---|
| Por enviar | Ya se emitió y está esperando su envío. Si SUNAT o internet fallan, se vuelve a intentar solo |
| Aceptado | SUNAT lo recibió. Puedes descargar el XML y la constancia (CDR) |
| Rechazado | Hay un dato por corregir. Usa **Corregir y emitir** |
| Anulado | Se dio de baja o se hizo una nota de crédito por el total |

- **Cambio o devolución:** se hace una nota de crédito desde el comprobante. Puedes devolver el dinero o dar un vale.
- **Dar de baja:** solo si el comprobante no se entregó al cliente. Las prendas vuelven al stock cuando SUNAT la acepta.
- **Venta al crédito:** la factura va a SUNAT con sus cuotas.

## Guías de remisión

Se hacen desde una boleta o factura, para llevarla al cliente, o desde un traslado entre locales. SUNAT las recibe por otra puerta y pide otra credencial:

1. En SUNAT Operaciones en Línea, con el usuario principal, crea una credencial en **Credenciales de API SUNAT** y marca **Guías de Remisión Electrónica**.
2. Cárgala en **Ajustes, Facturación SUNAT, Guías de remisión**. Se comprueba con SUNAT antes de guardarla.
3. Para trasladar entre locales, cada uno necesita dirección, distrito y código de establecimiento, iguales a los de tu ficha RUC.

SUNAT **no tiene un entorno de pruebas para guías**: mientras estés en pruebas se arman y se firman, pero no se envían. La baja de una guía se hace en SUNAT Operaciones en Línea.

## Completar datos con RUC y DNI

Al escribir el documento, el resto se llena solo: en la venta, en los pedidos de la web, en Clientes, en Ajustes y al crear una tienda. Si faltan dígitos, lo avisa.

| | De dónde sale | Qué trae |
|---|---|---|
| **RUC** | Clientes de la tienda y luego el padrón de SUNAT ([copia diaria](https://github.com/Amnhesia/romsystems-padron-ruc)) | Razón social, estado, condición y, si SUNAT la publica, la dirección |
| **DNI** | Clientes de la tienda, luego datos.org.pe y, si no responde, el padrón (personas con RUC 10) | Nombres y apellidos |

- Si nada responde, se escribe a mano.
- Avisa cuando un RUC está de baja o no habido.
- datos.org.pe es un servicio gratuito de terceros. No está acreditado que lo opere RENIEC ni que encuentre a todas las personas.
