# Percha

Gestión, facturación electrónica SUNAT y página web para tiendas de ropa del Perú.

![La web de una tienda, con las prendas colgadas en un perchero](docs/imagenes/tienda-inicio.webp)

| | Para quién | Qué hace | Abrir |
|---|---|---|---|
| **Gestión** | El equipo de la tienda y quien administra la plataforma | Prendas por talla y color, ventas, caja, comprobantes SUNAT, pedidos, reportes y diseño de la web | [Entrar](https://amnhesia.github.io/percha/gestion/) |
| **Tienda** | Los clientes | Catálogo, bolsa, pagos, seguimiento del pedido, comprobantes y libro de reclamaciones | [Ver Retama, la tienda de muestra](https://amnhesia.github.io/percha/tienda/#/retama) |
| **Percha Cobros** | El celular de la tienda (Android) | Confirma Yapes y Plines, y revisa los envíos en Shalom | [Descargar](https://amnhesia.github.io/percha/app/) |

## Documentación

**Para usarla**

- [Guía de la tienda](docs/guia-de-la-tienda.md): cada pantalla, del primer ingreso al cierre de caja.
- [Percha Cobros](docs/percha-cobros.md): instalar la app, vincular el celular y resolver problemas.
- [Envíos por Shalom](docs/envios-shalom.md): activarlos, despachar y revisarlos con tu cuenta.
- [Facturación SUNAT](docs/facturacion-sunat.md): qué necesitas para emitir de verdad, y guías de remisión.
- [Problemas frecuentes](docs/problemas-frecuentes.md)

**Para administrarla y mantenerla**

- [Administrar la plataforma](docs/plataforma.md): crear tiendas, entregar accesos y contratos.
- [Instalación](docs/instalacion.md): servidor, GitHub Pages, demostración y trabajo en tu computadora.
- [Documentación técnica](docs/tecnica.md): cómo está hecha, base de datos, funciones, pruebas y cómo agregar cambios.
- [Seguridad y datos](docs/seguridad-y-datos.md): qué se guarda, por cuánto tiempo y quién lo ve.
- [Historial de cambios](CAMBIOS.md)

## Qué incluye

**Vender**
- Venta con lector de código de barras, varios medios de pago, descuentos, vales y venta sin internet.
- Boletas, facturas, notas de crédito, notas de venta y guías de remisión electrónicas, con quince diseños y tu logo.
- Caja por persona, separaciones con adelanto y ventas al crédito en cuotas.
- Varios locales, cada uno con su stock y su caja.

**La web de la tienda**
- Constructor visual con 21 plantillas y 33 tipos de cuadro: videos, carruseles, botones, formularios y más.
- El menú va arriba, abajo, a los lados o escondido, y los colores salen del logo.
- Cada prenda sale en la web solo cuando la tienda la autoriza con un check.
- Pedidos con seguimiento propio, cupones, promociones, guía de medidas y «avísame cuando llegue».
- Enlaces que muestran foto y precio al compartirlos por WhatsApp.

**Automático**
- Yape, Plin y las transferencias de BCP, Interbank, BBVA y Banco de la Nación se confirman solos desde el celular de la tienda, también cuando paga otra persona o se paga por partes.
- El comprobante sale solo al completarse el pago.
- Los datos del cliente se llenan con su DNI o RUC.
- Los envíos por Shalom avanzan solos: en camino, en la agencia y entregado.

**En el celular**
- Percha Cobros, la app de Android: ventas, pedidos, análisis, visitas y caja, con el permiso de cada persona.

![La gestión, con lo vendido hoy y lo que falta atender](docs/imagenes/gestion-hoy.webp)

## Empezar rápido

```bash
npm install
npm run probar        # recorre toda la plataforma sin internet ni servidor
```

Para instalarla en tu propio servidor sigue la [guía de instalación](docs/instalacion.md).

> **Importante.** Percha comparte su proyecto de Supabase con ROM Systems. Nunca uses `supabase db push` ni `supabase config push` desde aquí: para instalar o actualizar se usa `npm run revisar` y luego `npm run instalar`. [Por qué](docs/instalacion.md#cómo-conviven-percha-y-rom-systems).

## Con qué está hecha

Flutter 3.50.4 para las dos webs, Kotlin para la app de Android, y Supabase (Postgres y funciones en Deno) para el servidor. Se prueba y se publica sola con GitHub Actions en cada cambio a `main`.

Las letras son de Google Fonts, con [licencia abierta](paquetes/comun/lib/letras/LICENCIAS.txt).
