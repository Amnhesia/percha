# Seguridad y datos

## Cómo se protege

- **Separación entre tiendas.** Todas las tablas de `percha` tienen reglas de acceso por fila (RLS). Una tienda no puede leer lo de otra.
- **Web pública.** Quien visita una tienda no puede leer ninguna tabla. Solo usa funciones que devuelven lo publicado.
- **Enlaces de pedidos y comprobantes.** Llevan un código largo al azar. Quien tenga el enlace puede verlo, así que compártelo solo con el cliente.
- **Certificado, clave SOL y llaves de Culqi y 17TRACK.** Se guardan cifradas en la bóveda de Supabase (Vault). La aplicación nunca las devuelve.
- **Celular de la tienda.** Usa una llave propia. En el servidor solo queda su huella, y se puede quitar cuando quieras.
- **Cuentas.** Nadie se registra solo desde Percha. Las crea la plataforma o el dueño de cada tienda.
- **Registro de cambios.** Precios, stock, anulaciones y permisos quedan anotados por un año y no se pueden editar.

## Qué sí puede ser público

Este repositorio es público. `publico.json` tiene la dirección del servidor y su clave **pública**, que viaja en cualquier web y no da acceso a los datos.

**Nunca** subas a GitHub ni compartas por chat:

- la clave de servicio ni la llave de acceso de Supabase
- certificados `.pfx` o `.p12` y sus contraseñas
- claves SOL, llaves secretas de Culqi, de correo o de 17TRACK
- la llave de firma de Percha Cobros

`.gitignore` ya excluye `.env` y los certificados.

## Cuánto tiempo se guarda cada cosa

| Dato | Tiempo |
|---|---|
| Comprobantes y su XML | No se borran solos. La ley fija cuánto deben conservarse |
| Pedidos y clientes | Hasta que la tienda decida |
| Registro de cambios | 1 año |
| Pagos leídos y sin reconocer | 7 días |
| Avisos de Shalom usados en un pedido | 60 días |
| Avisos de Shalom sin reconocer | 7 días |
| «Avísame cuando llegue» | 30 días después de avisar, o 6 meses si no llega |
| Consultas de DNI o RUC desde la web | Una huella por visitante, por 1 día. El documento no se guarda |

Las visitas se cuentan por día, sin guardar quién entró.

## Con quién se comparten datos

| Servicio | Qué recibe | Cuándo |
|---|---|---|
| SUNAT | El comprobante o la guía | Al emitir |
| datos.org.pe | El número de DNI | Al completar un nombre, si está encendido |
| Culqi | Los datos del pago | Si la tienda lo conecta y el cliente paga en línea |
| Brevo o Resend | El correo del destinatario y el mensaje | Si se configura el correo |
| Shalom | El número y el código de orden, desde el celular de la tienda y con su propia cuenta | Varias veces al día y al abrir la app, si conectaste tu cuenta |
| 17TRACK | Solo el número de orden de Shalom | Si la tienda ya lo tenía conectado |
| YouTube, TikTok, Instagram, Facebook o Vimeo | Lo propio de mostrar un video | Cuando el visitante toca un video enlazado en la web de la tienda |
| Google Maps y OpenStreetMap | Lo propio de mostrar un mapa | Al ver o marcar la ubicación |

El registro en Shalom lo hace la tienda, con el nombre, el documento y el celular de quien recoge.

La web de cada tienda tiene su página de privacidad con esta información, escrita para el comprador.

## Copias de seguridad

Percha usa las copias de seguridad del proyecto de Supabase. **Revisa qué incluye tu plan** en **Database, Backups**. Además, la gestión permite descargar en Excel prendas, clientes, comprobantes y reportes.

## Si algo se filtró

1. Cambia de inmediato la llave afectada en su servicio: Supabase, SUNAT, Culqi o tu proveedor de correo.
2. En la gestión, quita el celular o el acceso de la persona.
3. Mira el **Registro de cambios** para saber qué se movió.
