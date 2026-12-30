# Administrar la plataforma

Para quien ofrece Percha a varias tiendas. Entras a la misma [gestión](https://amnhesia.github.io/percha/gestion/) con tu cuenta de plataforma.

## Crear una tienda

Cuando un cliente acepte el contrato:

1. Toca **Crear tienda**.
2. Elige si es una tienda **con RUC** o **personal, con DNI**. Al escribir el documento se llenan los nombres.
3. Escribe el nombre de la tienda, su dirección web, y el correo y la contraseña del dueño.
4. Si quieres que vea cómo queda, marca **Cargar 12 prendas de ejemplo**. Se borran con un botón.
5. Toca **Crear tienda y acceso** y envíale el mensaje por WhatsApp desde la misma pantalla.

La contraseña no se vuelve a mostrar. Si se pierde, puedes crear otra. Un correo sirve en Percha o en ROM Systems, no en los dos.

## Después

El menú de cada tienda permite:

| Opción | Para qué |
|---|---|
| **Entrar a ayudar** | Abrir su gestión para darle soporte |
| **Ver su web** | Abrir la página de la tienda |
| **Contrato y dominio** | Fecha de fin, contacto y dominio propio |
| **Nueva contraseña del dueño** | Si la perdió y no tiene correo de recuperación |
| **Suspender** o **Reactivar** | Suspendida, su web sale de línea y no puede vender ni emitir. Sí puede entrar, consultar y descargar sus datos |

La pantalla avisa qué contratos vencen pronto o ya vencieron.

## Lista para dejar todo funcionando

Lo que depende de ti o de cada tienda, no del código:

- [ ] En Supabase, **Authentication, Sign In / Providers**: apagar **Allow new users to sign up**, si ROM Systems no lo necesita. Las cuentas las creas tú.
- [ ] Correo para recuperar contraseñas y avisar llegadas: [cómo configurarlo](instalacion.md#correo).
- [ ] Cada tienda con RUC: certificado, clave SOL y paso a producción. [Facturación SUNAT](facturacion-sunat.md).
- [ ] Guías de remisión: credencial de API SUNAT de cada tienda.
- [ ] Pago en línea: llaves de Culqi de cada tienda, en **Mi web, Entregas y pagos**.
- [ ] Celular de la tienda con [Percha Cobros](percha-cobros.md).
- [ ] Guardar una copia de la llave de firma de Percha Cobros fuera de Supabase. Sin ella no se podrá actualizar la app.
