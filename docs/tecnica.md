# Documentación técnica

- [Cómo está organizado](#cómo-está-organizado)
- [Cómo viajan los datos](#cómo-viajan-los-datos)
- [Base de datos](#base-de-datos)
- [Funciones del servidor](#funciones-del-servidor)
- [Tareas programadas](#tareas-programadas)
- [Recorridos importantes](#recorridos-importantes)
- [Pruebas](#pruebas)
- [Agregar un cambio](#agregar-un-cambio)

## Cómo está organizado

```
apps/gestion        gestión y constructor de la web (Flutter)
apps/tienda         web pública de las tiendas (Flutter)
apps/cobros         Percha Cobros, la app de Android (Kotlin)
paquetes/comun      modelos, cuadros, plantillas, dibujos, mensajes y PDF: los usan las dos webs
supabase/migrations base de datos
supabase/functions  funciones del servidor (Deno)
demo                servidor dentro del navegador para la demostración
portada             página de inicio de GitHub Pages y descarga de la app
herramientas        instalación, publicación y firma
pruebas             recorrido completo, para el servidor y para la demostración
docs                esta documentación
```

- Los cuadros del constructor y los de la web son los mismos (`paquetes/comun/lib/src/bloques.dart`). Lo que se ve al editar es lo que verá el cliente.
- En la gestión, cada pantalla está en `apps/gestion/lib/areas/`, las piezas compartidas en `piezas/`, las rutas en `rutas.dart` y el estado de la sesión en `sesion.dart`.
- En la tienda, cada página está en `apps/tienda/lib/paginas/` y el estado en `control.dart`.

## Cómo viajan los datos

```mermaid
flowchart LR
  G[Gestión] -->|con sesión| B[(Postgres<br/>esquema percha)]
  T[Tienda] -->|solo funciones públicas| B
  C[Percha Cobros] -->|llave del celular| B
  G --> F[Funciones percha-*]
  T --> F
  B -->|tareas programadas| F
  F --> B
  F --> S[SUNAT]
  F --> P[Culqi, padrón RUC,<br/>datos.org.pe, Shalom, 17TRACK]
```

- **El navegador nunca decide lo importante.** Precios, stock, totales, numeración y pagos se calculan en la base.
- **La tienda pública no lee ninguna tabla.** Solo llama funciones que devuelven lo publicado.
- **Cada fila lleva su `tienda_id`** y las reglas de acceso (RLS) separan a unas tiendas de otras.

## Base de datos

Todo vive en dos esquemas: `percha`, que usa la aplicación, y `percha_privado`, con lo interno.

| Tema | Tablas de `percha` |
|---|---|
| Tiendas y equipo | `tiendas`, `miembros`, `plataforma_admins`, `locales`, `series`, `cambios`, `recuperaciones` |
| Prendas y stock | `prendas`, `variantes`, `prenda_fotos`, `categorias`, `existencias`, `movimientos_stock`, `ingresos`, `traslados`, `guias_medidas`, `promociones` |
| Ventas | `comprobantes`, `comprobante_items`, `comprobante_pagos`, `clientes`, `vales`, `cajas`, `caja_movimientos`, `gastos` |
| Crédito y separaciones | `creditos`, `credito_cuotas`, `credito_abonos`, `separaciones`, `separacion_items`, `separacion_abonos` |
| SUNAT | `sunat_credenciales`, `sunat_lotes`, `guias`, `ubigeos` |
| Web y pedidos | `tienda_web`, `pedidos`, `pedido_items`, `pedido_pagos`, `reservas`, `cupones`, `avisos`, `visitas`, `reclamos` |
| Pagos automáticos | `telefonos_pago`, `pagos_recibidos`, `cobros_espera`, `pasarelas` |
| Envíos por Shalom | `agencias`, `avisos_envio`, `rastreos` |

**Quién puede llamar cada función de `percha`:**

- **Público, sin sesión:** `tienda_publica`, `crear_pedido`, `pedido_publico`, `pagar_parte`, `informar_pago_pedido`, `pedido_recogido`, `probar_cupon`, `avisame`, `agencias_envio`, `comprobante_publico`, `buscar_comprobante`, `registrar_reclamo`, `reclamo_publico`, `contar_web`, `webs_en_linea`, y las tres del celular, que piden su código o su llave: `telefono_vincular`, `telefono_pagos` y `telefono_avisos`.
- **Con sesión:** las de la gestión, como `vender`, `abrir_caja`, `cobrar_pedido` o `emitir_guia`. Cada una comprueba primero que la persona sea de esa tienda y su rol.
- **Solo el servidor:** las que leen credenciales o anotan lo que responden SUNAT, Culqi y 17TRACK.

## Funciones del servidor

Están en `supabase/functions`. Lo compartido vive en `_shared`.

| Función | Qué hace |
|---|---|
| `percha-sunat` | Arma el XML, lo firma y lo envía. Bajas, guías de remisión, certificado y credenciales |
| `percha-archivo-cpe` | Descarga del XML o del CDR con el enlace secreto del comprobante |
| `percha-consulta-documento` | Completa datos por DNI o RUC, con tope de consultas |
| `percha-equipo` | Crea tiendas y accesos, y cambia contraseñas |
| `percha-acceso` | Contraseña olvidada, por correo |
| `percha-culqi` | Pago en línea con la cuenta de Culqi de cada tienda |
| `percha-agencias` | Copia diaria de las agencias de Shalom |
| `percha-rastreo` | Correo de «ya llegó» y rastreo opcional con 17TRACK |

## Tareas programadas

En `cron.job`, con la hora en UTC. Lima es UTC−5.

| Tarea | Cuándo | Qué hace |
|---|---|---|
| `percha-sunat` | cada 2 minutos | Envía lo pendiente a SUNAT |
| `percha-reservas` | cada 5 minutos | Devuelve a la venta las reservas vencidas |
| `percha-rastreo` | minutos 9 y 39 | Lee 17TRACK y manda correos de llegada |
| `percha-pagos` | cada hora | Borra pagos sin reconocer de más de 7 días |
| `percha-agencias` | 09:13 | Actualiza las agencias de Shalom |
| `percha-avisos`, `percha-avisos-envio`, `percha-recuperaciones` | cada día | Borran lo que ya venció |
| `percha-cambios`, `percha-visitas` | cada domingo | Borran lo que ya venció |

Además, GitHub arma cada hora las páginas para compartir (`.github/workflows/compartir.yml`).

## Recorridos importantes

**Un pago se confirma solo.** Percha Cobros lee el aviso (`Lector.kt`) y manda medio, banco, monto, nombre y código a `telefono_pagos`. La base busca un pedido o un cobro del mostrador con ese monto exacto. Si hay uno solo, lo anota y, si el total quedó completo, emite el comprobante. Si hay duda, queda `por_asignar` y la tienda elige con `asignar_pago`.

**Administrar desde la app.** `Administrar.kt` abre la gestión publicada en un WebView y le ofrece `PerchaApp` para imprimir, compartir y descargar. `apps/gestion/lib/celular.dart` detecta la app y cambia el menú. Si agregas algo a ese puente, sube `versionCode` y `Celular.ultima`.

**La cuenta de Shalom mueve el pedido.** `CuentaShalom.kt` abre la página real de Shalom en un WebView. La persona entra ahí con su cuenta. Después `RevisionSola` repite la búsqueda sin pantalla, cada 4 horas de día (`Turno`).
1. La app pide a `telefono_envios` los paquetes en camino: número, código y pedidos. Nada del cliente.
2. Por cada uno abre el buscador en una página nueva. Si se reutilizara, Shalom mostraría un momento el estado del envío anterior.
3. `PaginaShalom.MIRAR` lee el título del estado, sus fechas y el número. Solo vale si el número es el que se buscó. De la sesión solo comprueba si existe.
4. `percha_privado.anotar_cuenta` traduce el estado y descarta un envío anterior al pedido.

La app no resuelve ni evita la protección de Shalom: si aparece un freno, se detiene.

**Un aviso de Shalom mueve el pedido.** Percha Cobros manda el texto a `telefono_avisos`, con la clave de recojo tapada.
1. `percha_privado.leer_shalom` interpreta qué dice. Ignora lo que habla del futuro, como «te avisaremos cuando llegue».
2. `percha_privado.emparejar_aviso` busca el pedido: por número de orden, por código o, si no trae ningún número, solo cuando hay un único envío posible. Una entrega sin número nunca se da por hecha.
3. `percha_privado.anotar_rastreo` es el único sitio que mueve el pedido, venga del celular, de 17TRACK o del comprador. Solo avanza.

Si Shalom cambia sus textos, se corrige `leer_shalom` en una migración nueva y se agrega el caso a `pruebas/flujo.mjs`.

**Una venta sin internet.** La gestión guarda la venta en el equipo con una clave única. Al volver la conexión la envía; si llega dos veces, la base reconoce la clave y no la repite.

**Una versión nueva.** Con internet, siempre se carga lo último publicado. Si la gestión ya estaba abierta, muestra «Hay una versión nueva de Percha» con el botón **Actualizar** (`apps/gestion/lib/version.dart`).

**Compartir con foto y precio.** `herramientas/compartir.mjs` arma una página por prenda en `/t/tienda/prenda/`. Es lo que leen WhatsApp y Google. El mapa del sitio está en `/sitemap.xml`.

## Pruebas

```bash
npm run probar                         # recorrido completo, sin internet (SUNAT simulada)
cd paquetes/comun && flutter test      # cuadros, plantillas, fechas y PDF
cd apps/gestion && flutter test        # cada pantalla en computadora, tableta y celular
cd apps/tienda && flutter test         # la web del cliente
npx deno test --allow-env supabase/functions/_shared    # funciones del servidor
```

Contra un Supabase local, que además envía comprobantes de prueba a SUNAT:

```bash
SUPABASE_URL=http://127.0.0.1:54321 ANON=… SERVICE=… node pruebas/flujo.mjs
```

Percha Cobros se prueba en GitHub (`.github/workflows/cobros.yml`): pruebas de lectura de avisos y un recorrido en un celular virtual con un Yape y un Shalom de mentira.

GitHub corre todo esto en cada cambio y **no publica si algo falla**. Las pruebas con la base local no corren en GitHub: hazlas antes de tocar la base.

## Agregar un cambio

1. **Base de datos.** Crea una migración nueva en `supabase/migrations`, con una fecha posterior a la última. Nunca edites una que ya se instaló. Solo puede crear cosas en `percha` y `percha_privado`, y termina con `percha_privado.cerrar_funciones(…)`, que cierra los permisos de las funciones nuevas.
2. **Función del servidor.** Agrégala a `supabase/config.toml` con `verify_jwt = false` y a `demo/funciones.mjs`.
3. **Demostración.** Si cambió la base, sube `EDICION` en `herramientas/demo.mjs`. Así los navegadores estrenan la nueva.
4. **Pruebas.** Agrega el caso y corre todo.
5. **Publica en este orden.** Primero `npm run revisar` y `npm run instalar`, después el cambio a `main`. Así la web nueva nunca llama a algo que el servidor todavía no tiene.
6. **Documenta.** Actualiza la guía que corresponda y [CAMBIOS.md](../CAMBIOS.md).
