# Percha Cobros

La app de Android para el celular de la tienda. Confirma los pagos sola y revisa tus envíos en Shalom con un toque.

<img src="imagenes/cobros-activar.webp" width="260" alt="Percha Cobros con el botón Conectar mi cuenta de Shalom"> <img src="imagenes/cobros-avisos.webp" width="260" alt="Percha Cobros con la cuenta conectada y el resultado de cada envío">

- **Qué necesitas:** Android 8 o más nuevo, en el celular donde llegan los avisos de Yape o Plin. En iPhone no funciona, porque Apple no deja que una app vea los avisos de otra.
- **Qué lee:** Yape, BBVA, Interbank, Scotiabank y BanBif. Si conectas tu cuenta de Shalom, mira ahí el estado de tus envíos.

## Una tienda por instalación

Desde la versión 1.3, vincula el celular con el QR de la tienda. Cada instalación conserva su identificador al desconectarse. Para cambiar de tienda, la administración anterior debe quitar el celular en **Yape y Plin**. Si cambias de equipo o borras los datos de la app, quita también la vinculación anterior.

Usa un celular que reciba únicamente los avisos de las cuentas de esa tienda. Percha asocia los pagos y envíos a los pedidos de la tienda vinculada. No comprueba la titularidad de la cuenta bancaria o de Shalom. Los avisos anteriores a la vinculación se omiten. Si un envío no tiene una orden o código reconocible, revísalo en la tienda.

## Instalar

La app no está en Google Play. Play Protect bloquea las apps que leen avisos y no vienen de ahí, porque los estafadores usan ese mismo permiso. Por eso se pausa **solo mientras la instalas**.

1. Abre Play Store, toca tu foto, **Play Protect** y el engranaje. Apaga **Analizar apps con Play Protect**; si te ofrece **Pausar**, elige eso.
2. Descarga la app desde [amnhesia.github.io/percha/app](https://amnhesia.github.io/percha/app/) y ábrela. Si Android lo pide, permite instalar desde tu navegador.
3. **Vuelve a encender Play Protect.**

> Nunca pauses Play Protect porque te lo pide alguien por teléfono o por mensaje.

## Vincular el celular

1. En la gestión entra a **Ventas, Yape y Plin** y toca **Vincular celular**.
2. En la app toca **Escanear el código QR**. También puedes escribir el código. Vale 15 minutos y una sola vez.
3. Toca **Dar permiso** y enciende Percha Cobros en la lista.
4. Enciende el **inicio automático** y quita el ahorro de batería, si la app te lo pide.
5. Prueba: pide que te yapeen S/ 1. Debe aparecer en segundos.

Para cambiar de celular, vincula el nuevo y quita el anterior en la misma pantalla.

## Cómo confirma un pago

![Pantalla Yape y Plin](imagenes/gestion-pagos.webp)

- **El monto debe ser exacto.** Es lo que decide de qué pedido es.
- **El nombre no es obligatorio.** Otra persona puede yapear por tu cliente. Solo sirve para elegir entre dos pedidos con el mismo monto.
- **Si paga por partes,** cada parte se anota con su monto, quién pagó y su código de seguridad.
- **Si hay duda,** el pago queda en **Por reconocer** y tú eliges el pedido.
- **Si no hay internet,** la app guarda el aviso y lo envía después.

Puedes apagar **Aprobar los pedidos solo** para que Percha solo te sugiera y tú confirmes.

## Rastrear los envíos por Shalom

Aparece cuando tu tienda ofrece envíos por Shalom.

1. Toca **Conectar mi cuenta de Shalom** y entra con tu cuenta de Shalom Pro.
2. Cuando quieras actualizar tus pedidos, toca **Revisar mis envíos** y espera a que diga **Listo**.

Los detalles están en [envíos por Shalom](envios-shalom.md#rastreo-con-tu-cuenta-de-shalom-pro).

## Actualizar

Pausa Play Protect, descarga la app de nuevo y toca **Actualizar**. **No borres la anterior**: así sigue vinculada. Después enciende Play Protect.

## Si algo falla

| Qué pasa | Qué hacer |
|---|---|
| Play Protect no deja instalarla | Páusalo como dice arriba y vuelve a abrir el archivo |
| Sale «Configuración restringida» | Intenta dar el permiso una vez. Luego abre los datos de la app, toca los tres puntos y elige **Permitir configuración restringida** |
| Dice «Sin señal» en la gestión | Revisa que el celular esté encendido, con internet, y con Percha Cobros sin ahorro de batería |
| Deja de escuchar en Xiaomi, Redmi, POCO, Oppo, Vivo, Huawei u Honor | Enciende el **inicio automático**. La app te lleva a esa pantalla |
| No llega un pago | Comprueba que Yape o tu banco sí muestren la notificación. Sin notificación, la app no se entera |
| Dice que el celular ya no está vinculado | Alguien lo quitó en la gestión. Vincúlalo otra vez |

## Qué ve y qué no

- De cada pago recibido manda a tu tienda **el monto, el nombre y el código de seguridad**.
- De tu cuenta de Shalom manda **el número de orden, el estado y sus fechas**. No manda tu contraseña, tu sesión ni el nombre de quien recogió.
- Si activas la lectura de avisos de Shalom, manda **su texto, con la clave de recojo tapada**.
- De los SMS y WhatsApp solo comprueba si son de Shalom. Si no lo son, no los guarda ni los manda.
- No guarda claves y no puede mover tu dinero. La cámara solo se usa para leer el QR.

## Publicar una versión nueva

Para quien mantiene el código.

La versión 1.4 necesita además `20261231020000_cuenta_shalom.sql`. La versión 1.3 necesita en el servidor la migración `20261231000000_celular_tienda.sql` y las anteriores. Los celulares de la versión 1.2 mantienen su vinculación al actualizarse.

1. Sube `versionCode` y `versionName` en `apps/cobros/app/build.gradle.kts` y manda los cambios. GitHub la prueba en un celular virtual y deja el APK sin firmar en la rama `salida-cobros`.
2. Firma el APK. La llave está en la bóveda de Supabase (`vault.decrypted_secrets`, nombre `percha_cobros_firma`: `p12` en base64 y `clave`).

   ```bash
   FIRMA_CLAVE=… python3 herramientas/firmar-cobros.py firma.p12 app-release-unsigned.apk portada/app/percha-cobros.apk
   ```

3. Cambia el número de versión en `portada/app/index.html` y publica.

**Si se pierde la llave de firma, los celulares ya instalados no se podrán actualizar.**
