# Percha

Gestión, facturación electrónica SUNAT y página web para tiendas de ropa. Son **dos webs** sobre los mismos datos:

| | Para quién | Qué hace |
|---|---|---|
| **Gestión** (`apps/gestion`) | El equipo de la tienda y quien administra la plataforma | Prendas por talla y color, venta con lector, caja, boletas, facturas, notas de crédito, pedidos, reportes y el diseño de la web |
| **Tienda** (`apps/tienda`) | Los clientes de la tienda | Catálogo, bolsa, pedidos, pago con Yape o Plin, WhatsApp, comprobantes y libro de reclamaciones |

## Cómo se usa

1. **Entregas el acceso.** Cuando un cliente acepta el contrato, entras con tu cuenta de plataforma, tocas *Crear tienda*, escribes su correo y contraseña y se los envías por WhatsApp desde la misma pantalla. Nadie puede registrarse por su cuenta.
   Hay dos clases de tienda: **con RUC**, que da boletas y facturas, y **personal, con DNI**, para quien todavía no tiene RUC. La personal solo da notas de venta (control interno, no van a SUNAT) y su dueño puede registrar el RUC después, en *Ajustes*.
2. **La tienda completa su gestión.** Al entrar ve la guía *Deja tu tienda lista*: datos, prendas y stock. Mientras no termine, la parte de la web está cerrada.
3. **Arma su web.** Elige una de seis plantillas y la cambia a su gusto: arrastra cuadros (un cuadro de venta de un jean, títulos, imágenes, ofertas…), jala sus bordes para poner dos, tres o cuatro por fila, sube su logo y sus fotos, y cambia colores y letras. Todo se guarda solo y se puede deshacer.
4. **Autoriza qué se ve.** Cada prenda nueva queda *Por autorizar*. Con un check aparece en la web al instante; sin el check, solo existe en la gestión.
5. **Conecta su WhatsApp.** Escribe su número y listo: los mensajes ya están escritos (consulta por una prenda, pedido, pago, cómo llegar, cambio de talla y los avisos al cliente) y se pueden ajustar.
6. **Marca su mapa**, si quiere, en *Ajustes → Mapa* (también desde el cuadro «Dónde estamos» y en *Mi web → Datos y redes*): se mueve el mapa hasta que el pin quede en la puerta, o se usa «Estoy en la tienda ahora». El punto exacto se ve en la web solo si la tienda lo permite; si no, el servidor no lo entrega. Para marcar se usa OpenStreetMap y la web muestra el mapa de Google, sin claves en ninguno de los dos.
7. **Publica.** Los pedidos llegan solos a la gestión, con sonido.

## Qué más hace

- **Locales.** Cada local lleva su stock y su caja; se trasladan prendas y se asigna a cada vendedor el suyo. Con un solo local no se nota.
- **Reservas.** Un pedido de la web guarda sus prendas (de 2 horas a 3 días, según la tienda). Si no se paga, vuelven solas a la venta.
- **Separaciones.** El cliente deja un adelanto, abona por partes y se lleva las prendas al completar. El comprobante se emite al entregar.
- **Ventas al crédito.** Hasta 12 cuotas por semana, quincena o mes. La factura va a SUNAT con sus cuotas; se cobra por partes y se recuerda por WhatsApp.
- **Gastos y ganancia real.** Lo ganado en las prendas menos alquiler, sueldos y demás. Si el gasto salió de la caja, la caja lo descuenta.
- **Promociones.** 2x1, 3x2 o un porcentaje al llevar varias, en todo, por categoría o en prendas escogidas. Se aplican solas en la tienda y en la web.
- **Yape y Plin que se confirman solos.** El cliente paga con el QR de la tienda. La app **Percha Cobros** (`apps/cobros`, Android) lee el aviso en el celular de la tienda y el pedido se aprueba con su comprobante. El monto debe ser exacto; el nombre no, porque puede yapear otra persona: solo desempata entre pedidos iguales. También cobra en el mostrador. Al completarse el pago sale solo el comprobante que pidió el cliente: boleta, o factura con la razón social que da SUNAT.
- **Pagos por partes.** El comprador elige cuánto paga ahora y puede completar otro día, él u otra persona. Cada parte queda en `percha.pedido_pagos` con su monto, quién pagó y el código de seguridad de la notificación. Se anota sola si el monto es lo que falta, si es la parte anunciada, o si paga quien compró; lo dudoso queda en *Por reconocer*. No hay comprobante hasta tener el total. Se apaga en *Ventas → Yape y Plin*.
- **Seguimiento del pedido.** Cada pedido tiene su enlace, sin cuenta: muestra lo pagado y lo que falta, los códigos, el comprobante con su estado en SUNAT y la hora de cada paso. Se actualiza solo.
- **Tarjeta y Yape en línea** con la cuenta de Culqi de cada tienda (función `percha-culqi`). La llave secreta va cifrada en Vault; el aviso de Culqi se consulta antes de creerle.
- **Envío por Shalom a todo el Perú.** El comprador busca su agencia por ciudad, distrito o calle, o por cercanía, y dice quién recoge. Shalom no tiene una API pública: la lista sale del archivo abierto que usa su propia web (`shalom.com.pe/data/agencias`) y la función `percha-agencias` la copia una vez al día. La tienda registra el paquete en Shalom y anota el número de orden, el código y la clave de recojo; el comprador los ve en su pedido, y la clave solo cuando su pago está completo. El rastreo de la web de Shalom está protegido con un captcha: Percha no lo salta ni pide claves de Shalom Pro.
- **Rastreo automático y gratuito de Shalom.** Shalom no tiene una API pública y su página de rastreo pide un captcha, así que Percha usa lo que Shalom ya le manda a la tienda: **Percha Cobros** lee en su celular los avisos de la app de Shalom (y los SMS o WhatsApp cuyo remitente sea Shalom), tapa la clave de recojo y los envía a `telefono_avisos`. La base interpreta el texto (`percha_privado.leer_shalom`), lo empareja con el pedido por su número de orden y lo mueve: en camino, en la agencia, entregado. Lo que no se reconoce aparece en Pedidos para elegirlo con un toque; una entrega nunca se adivina. Las reglas están en el servidor: si Shalom cambia sus textos no hace falta reinstalar la app. El comprador ve cuándo debería llegar (según lo que de verdad demoraron los envíos anteriores a esa región) y puede confirmar que lo recogió.
- **17TRACK, opcional.** Con la llave de la API oficial de [17TRACK](https://api.17track.net/en/doc) de cada tienda (cifrada en Vault), la función `percha-rastreo` registra el número de orden al anotar el envío y lo lee cada media hora: el pedido pasa solo a «en la agencia» y a «entregado», el comprador ve los movimientos y recibe un correo si la tienda tiene correo configurado. A 17TRACK solo se le manda el número de orden. Si no lo encuentra, se marca a mano como antes.
- **Vender sin internet.** La gestión guarda una copia en el equipo (`apps/gestion/web/sw.js` y la caché del navegador). Las ventas esperan en una cola y se envían al volver la conexión, con su fecha real y una clave que impide repetirlas.
- **Versiones nuevas.** Con internet, al abrir siempre carga lo último. Si la gestión ya estaba abierta cuando se publicó, muestra *Hay una versión nueva de Percha* con el botón **Actualizar** (`apps/gestion/lib/version.dart`).
- **Compartir con foto y precio.** `herramientas/compartir.mjs` arma una página por prenda (`/t/tienda/prenda/`) al publicar y cada hora: es lo que leen WhatsApp y Google. El mapa del sitio está en `/sitemap.xml`.
- **Contraseña por correo** (función `percha-acceso`). Necesita dos secretos en *Edge Functions → Secrets*: `PERCHA_CORREO_LLAVE` (de Brevo o Resend) y `PERCHA_CORREO_REMITENTE` (`Percha <correo@verificado>`). No toca el correo de ROM Systems.
- **Avísame cuando llegue.** El cliente deja su celular en una talla agotada; al llegar, la gestión lo recuerda con el mensaje listo.
- **Guía de medidas** por categoría o por prenda, y **visitas de la web**: de dónde llegan, qué miran y cuántos compran, sin guardar quién entra.
- **Guías de remisión** electrónicas para llevar una venta al cliente o mover prendas entre locales, con auto, camioneta o empresa de transporte.
- **Registro de cambios.** Quién cambió un precio, ajustó stock, anuló una venta o dio permisos. Se guarda un año y no se puede editar.

### Percha Cobros en un celular

Se descarga de `/app/` y no está en Google Play. Play Protect bloquea las apps que leen avisos y no vienen de ahí, así que se pausa solo para instalarla. La página lo explica paso a paso. Se vincula escaneando el QR de *Ventas → Yape y Plin → Vincular celular*, o escribiendo el código.

### Publicar una versión nueva de Percha Cobros

1. Sube `versionCode` en `apps/cobros/app/build.gradle.kts` y manda los cambios: GitHub la prueba en un celular virtual y deja el APK sin firmar en la rama `salida-cobros`.
2. La llave de firma está en la bóveda de Supabase (`vault.decrypted_secrets`, nombre `percha_cobros_firma`: `p12` en base64 y `clave`). **Si se pierde, los celulares ya instalados no se podrán actualizar.**
3. `FIRMA_CLAVE=… python3 herramientas/firmar-cobros.py firma.p12 app-release-unsigned.apk portada/app/percha-cobros.apk`

## Demostración

Mientras `publico.json` esté vacío, GitHub Pages publica una **demostración completa que no necesita servidor**: las mismas tablas, reglas y funciones corren dentro del navegador (carpeta `demo/`, con [PGlite](https://pglite.dev)).

| Cuenta | Correo | Contraseña |
|---|---|---|
| Administrador de la plataforma | `plataforma@percha.demo` | `percha-demo` |
| Dueña de la tienda Retama | `retama@percha.demo` | `percha-demo` |

- Lo que se hace se guarda **solo en ese navegador**. En otro equipo empieza de nuevo.
- El XML se arma y se firma de verdad, pero **la respuesta de SUNAT es simulada**. No guarda certificados ni claves SOL.
- Sirve para mostrar y probar. Para trabajar con clientes hace falta el servidor, como sigue.

Armarla en tu computadora: compila las dos webs con `--dart-define=DEMO=true`, júntalas en `sitio/` con lo que hay en `portada/` y ejecuta `node herramientas/demo.mjs sitio`.

## Ponerlo en marcha

Percha está hecha para **compartir un proyecto de [Supabase](https://supabase.com) con ROM Systems** sin mezclarse con él (también funciona sola en un proyecto vacío). Necesitas Node 20 o superior y una llave de acceso de Supabase (*Account → Access tokens*).

```bash
npm install
export SUPABASE_ACCESS_TOKEN=…  PROYECTO=…       # la referencia de 20 letras del proyecto
node herramientas/instalar.mjs                   # solo revisa y dice qué haría
node herramientas/instalar.mjs --aplicar         # base, API y funciones
cp .env.ejemplo .env                             # complétalo
node --env-file=.env herramientas/preparar.mjs --muestra
```

El último comando crea tu cuenta de plataforma y la tienda de muestra **Retama**. Sin `--muestra` crea solo tu cuenta.

Después escribe la dirección y la clave pública del proyecto en `publico.json`. Esas dos sí pueden estar en GitHub, porque viajan en cualquier web y lo que protege los datos son las reglas de la base. **La clave de servicio nunca va ahí.**

### Cómo conviven los dos sistemas

| | Percha | ROM Systems |
|---|---|---|
| Tablas y funciones de la base | esquemas `percha` y `percha_privado` | `public` y `private` |
| Archivos | `percha-tiendas`, `percha-comprobantes` | los suyos |
| Funciones del servidor | `percha-…` | las suyas |
| Configuración (secretos) | `PERCHA_…` | la suya |

- **Nunca uses `supabase db push` ni `supabase config push` desde este repositorio** contra ese proyecto: son para el historial y la configuración de ROM Systems. `instalar.mjs` lleva su propia cuenta.
- El instalador compara una huella de todo lo ajeno antes y después de cada migración. Si algo de ROM Systems cambiara, se deshace solo.
- **Un correo sirve en uno solo de los dos sistemas.** Nadie puede sumar a su equipo, ni cambiarle la contraseña, a alguien del otro.
- El espacio, el tráfico y las caídas sí se comparten: son del mismo proyecto.
- Una migración nueva solo crea cosas en los esquemas de Percha y cierra sus funciones (`revoke … from public, anon, authenticated`).

### GitHub Pages

En *Settings → Pages* elige **GitHub Actions** como origen. Cada cambio en `main` prueba todo y publica (conectado a Supabase si `publico.json` está completo; si no, la demostración):

- `https://TU-USUARIO.github.io/REPO/` portada con los dos enlaces
- `…/gestion/` la gestión
- `…/tienda/#/retama` la web de una tienda (cambia `retama` por su dirección)

Con el plan gratuito de GitHub, Pages necesita que el repositorio sea público.

### En tu computadora

```bash
npx supabase start
cd apps/gestion && flutter run -d chrome --dart-define=SUPABASE_ANON_KEY=…   # la muestra "supabase status"
```

Flutter 3.50.4.

## Facturación electrónica

Todas las tiendas empiezan en el **entorno de pruebas de SUNAT**: se puede practicar sin valor tributario. La firma y el envío ocurren en el servidor (`supabase/functions/percha-sunat`), nunca en el navegador.

Para emitir de verdad, el dueño entra a *Ajustes → Facturación SUNAT* y:

1. Registra RUC, razón social, dirección y distrito.
2. Carga su certificado digital (`.pfx` o `.p12`) y un usuario SOL **secundario** con permiso para enviar comprobantes. Quedan cifrados y no se pueden volver a leer desde la aplicación.
3. Si viene de otro sistema, indica sus series y el último número usado.
4. Toca *Pasar a producción*.

Cada venta se envía al momento. Si SUNAT o internet fallan, el servidor lo reintenta solo.

### Guías de remisión

Se hacen desde una boleta o factura (para llevarla al cliente) o desde un traslado entre locales. SUNAT las recibe por otra puerta y con otra credencial:

1. En SUNAT Operaciones en Línea, con el usuario principal, crea una credencial en *Credenciales de API SUNAT* y marca *Guías de Remisión Electrónica*.
2. Cárgala en *Ajustes → Facturación SUNAT → Guías de remisión*. Se prueba con SUNAT antes de guardarla y queda cifrada.
3. Para trasladar entre locales, cada local necesita su dirección, su distrito y su código de establecimiento, iguales a los de la ficha RUC.

SUNAT **no tiene servidor de pruebas** para guías: en el entorno de pruebas se arman y se firman, pero no se envían.

## Completar datos por RUC y DNI

Al escribir el documento, el resto se llena solo: en la venta, en los pedidos de la web (también cuando los hace el comprador), en Clientes, en Ajustes y al crear una tienda (RUC del negocio o DNI del dueño). Si faltan dígitos lo avisa, y al RUC le completa el último.

| | De dónde sale | Qué trae |
|---|---|---|
| **RUC** | Clientes de la tienda y luego el padrón de SUNAT ([copia diaria](https://github.com/Amnhesia/romsystems-padron-ruc)) | Razón social, estado, condición y, si SUNAT la publica, la dirección |
| **DNI** | Clientes de la tienda, luego datos.org.pe y, si no responde, el padrón (personas con RUC 10) | Nombres y apellidos |

- Si nada responde, se escribe a mano. Avisa cuando un RUC está de baja o no habido.
- datos.org.pe es un servicio gratuito de terceros: no está acreditado que lo opere RENIEC ni que encuentre a todos. Se consulta solo desde el servidor, a lo más 2 veces cada 10 segundos entre todas las tiendas, y solo en los turnos que ROM Systems deja libres. No se guarda ni se registra lo consultado, salvo que la tienda guarde al cliente.
- En la web de la tienda, el comprador puede escribir su DNI o RUC sin tener cuenta. Tiene tope: 8 consultas cada 10 minutos y 40 al día por visitante, 90 por hora por tienda, y solo uno de los dos turnos de DNI. Nunca muestra los clientes guardados por la tienda.
- Para apagarlo: `npx supabase secrets set PERCHA_DATOS_ORG_PE=false --project-ref …`.
- En la demostración no se usa, porque ese servicio no admite consultas desde un navegador: ahí el DNI solo encuentra a personas con RUC.

## Pruebas

```bash
cd paquetes/comun && flutter test      # cuadros, plantillas y PDF
cd apps/gestion && flutter test        # cada pantalla y ventana en computadora, tableta y celular
cd apps/tienda && flutter test         # la web del cliente
node pruebas/demo.mjs                  # recorrido completo, sin red (SUNAT simulada)
npx deno test --allow-env supabase/functions/_shared   # consulta de DNI y RUC, sin red
SUPABASE_URL=http://127.0.0.1:54321 ANON=… SERVICE=… node pruebas/flujo.mjs
```

La última recorre todo contra un Supabase local y envía comprobantes de prueba a SUNAT.

## Cómo está organizado

```
apps/gestion        gestión y constructor de la web
apps/tienda         web pública
paquetes/comun      modelos, cuadros, plantillas, dibujos, mensajes y PDF (los usan las dos)
supabase            base de datos y funciones del servidor
demo                servidor dentro del navegador para la demostración
portada             página de inicio de GitHub Pages
herramientas        preparación de la nube
pruebas             recorrido completo
```

Los cuadros del constructor y los de la web son los mismos (`paquetes/comun/lib/src/bloques.dart`), así que lo que se ve al editar es lo que verá el cliente.

Las letras son de Google Fonts, con licencia abierta (`paquetes/comun/lib/letras/LICENCIAS.txt`).
