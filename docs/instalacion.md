# Instalación

- [En tu servidor](#en-tu-servidor)
- [Cómo conviven Percha y ROM Systems](#cómo-conviven-percha-y-rom-systems)
- [Configuración](#configuración)
- [GitHub Pages](#github-pages)
- [Demostración sin servidor](#demostración-sin-servidor)
- [En tu computadora](#en-tu-computadora)

## En tu servidor

Percha está hecha para **compartir un proyecto de [Supabase](https://supabase.com) con ROM Systems** sin mezclarse con él. También funciona sola en un proyecto vacío. Necesitas Node 20 o más nuevo y una llave de acceso de Supabase (**Account, Access tokens**).

```bash
npm install
export SUPABASE_ACCESS_TOKEN=…  PROYECTO=…       # la referencia de 20 letras del proyecto
npm run revisar                                  # solo revisa y dice qué haría
npm run instalar                                 # base, API y funciones
cp .env.ejemplo .env                             # complétalo
node --env-file=.env herramientas/preparar.mjs --muestra
```

El último comando crea tu cuenta de plataforma y la tienda de muestra **Retama**. Sin `--muestra` crea solo tu cuenta.

Después escribe la dirección y la clave **pública** del proyecto en `publico.json`. Esas dos sí pueden estar en GitHub: viajan en cualquier web, y lo que protege los datos son las reglas de la base. **La clave de servicio nunca va ahí.**

**Para actualizar** se usan los mismos dos comandos: `npm run revisar` y `npm run instalar`. Solo se aplica lo nuevo.

Para la actualización de Shalom y Percha Cobros 1.3, consulta [las cuatro migraciones y el SQL consolidado](actualizaciones/20261231-shalom.md).

## Cómo conviven Percha y ROM Systems

| | Percha | ROM Systems |
|---|---|---|
| Tablas y funciones de la base | esquemas `percha` y `percha_privado` | `public` y `private` |
| Archivos | `percha-tiendas`, `percha-comprobantes` | los suyos |
| Funciones del servidor | `percha-…` | las suyas |
| Configuración (secretos) | `PERCHA_…` | la suya |

- **Nunca uses `supabase db push` ni `supabase config push` desde este repositorio** contra ese proyecto. Son para el historial y la configuración de ROM Systems. El instalador lleva su propia cuenta.
- El instalador compara una huella de todo lo ajeno antes y después de cada migración. Si algo de ROM Systems cambiara, se deshace solo.
- Un correo sirve en uno solo de los dos sistemas. Nadie puede sumar a su equipo, ni cambiarle la contraseña, a alguien del otro.
- El espacio, el tráfico y las caídas sí se comparten, porque es el mismo proyecto.

## Configuración

Van en **Edge Functions, Secrets** de Supabase. Todas son opcionales.

| Secreto | Para qué | Si falta |
|---|---|---|
| `PERCHA_CORREO_LLAVE` | Llave de Brevo o Resend para mandar correos | No se mandan correos |
| `PERCHA_CORREO_REMITENTE` | Quién los manda: `Percha <correo@verificado>` | No se mandan correos |
| `PERCHA_DATOS_ORG_PE` | Con `false` apaga la consulta de DNI en datos.org.pe | Está encendida |
| `PERCHA_GESTION_URL` | Dirección de la gestión, para los enlaces de los correos | La de GitHub Pages de este repositorio |
| `PERCHA_TIENDA_URL` | Dirección de la web de tiendas, para los enlaces de los correos | La de GitHub Pages de este repositorio |
| `PERCHA_PADRON_URL` y `PERCHA_PADRON_RESPALDO_URL` | Otra copia del padrón RUC | Se usa la copia pública diaria |

Si instalas Percha con otra cuenta de GitHub, define `PERCHA_GESTION_URL` y `PERCHA_TIENDA_URL` con tus direcciones.

### Correo

1. Crea una cuenta en Brevo o Resend y verifica tu remitente o tu dominio.
2. Crea ahí una llave de API.
3. Guarda los dos secretos, `PERCHA_CORREO_LLAVE` y `PERCHA_CORREO_REMITENTE`.

Con eso funcionan la recuperación de contraseña y el correo de «tu pedido ya llegó a la agencia». No toca el correo de ROM Systems.

## GitHub Pages

En **Settings, Pages** elige **GitHub Actions** como origen. Cada cambio en `main` prueba todo y publica:

- `https://TU-USUARIO.github.io/REPO/` portada
- `…/gestion/` la gestión
- `…/tienda/#/retama` la web de una tienda (cambia `retama` por su dirección)
- `…/app/` Percha Cobros

Si `publico.json` tiene los datos del servidor, se publica conectada. Si está vacío, se publica la demostración. Con el plan gratuito de GitHub, Pages necesita que el repositorio sea público.

## Demostración sin servidor

Las mismas tablas, reglas y funciones corren dentro del navegador (carpeta `demo/`, con [PGlite](https://pglite.dev)). Sirve para mostrar y probar, no para trabajar con clientes.

| Cuenta de la demostración | Correo | Contraseña |
|---|---|---|
| Administrador de la plataforma | `plataforma@percha.demo` | `percha-demo` |
| Dueña de la tienda Retama | `retama@percha.demo` | `percha-demo` |

- Lo que se hace se guarda **solo en ese navegador**.
- El XML se arma y se firma de verdad, pero **la respuesta de SUNAT es simulada**.
- No guarda certificados ni claves SOL.

Para armarla: compila las dos webs con `--dart-define=DEMO=true`, júntalas en `sitio/` con lo que hay en `portada/` y ejecuta `node herramientas/demo.mjs sitio`.

## En tu computadora

Necesitas Flutter 3.50.4, Node 20 o más nuevo y Docker.

```bash
npm install
npx supabase start
cd apps/gestion && flutter run -d chrome --dart-define=SUPABASE_ANON_KEY=…   # la muestra "supabase status"
```

La tienda se abre igual, desde `apps/tienda`. Para la app de Android hace falta el SDK de Android, o dejar que GitHub la compile.
