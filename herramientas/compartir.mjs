// Páginas que leen WhatsApp, Facebook y Google: una por tienda y una por prenda, con su foto, nombre y precio.
//   node herramientas/compartir.mjs sitio /percha/ https://usuario.github.io
// Cada página ya trae el contenido escrito y encima abre la web de verdad. No se guardan en el repositorio: se arman al publicar y cada hora.
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const limpio = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const soles = (n) => `S/ ${Number(n).toFixed(2).replace(/\B(?=(\d{3})+(?!\d))/g, ',')}`, corto = (s, n) => { const t = String(s ?? '').replace(/\s+/g, ' ').trim(); return t.length > n ? t.slice(0, n - 1).replace(/\s+\S*$/, '') + '…' : t; };
const json = (o) => JSON.stringify(o).replace(/</g, '\\u003c');

/** [plantilla] = index.html de la tienda ya compilada. */
export function pagina({ plantilla, titulo, descripcion, imagen, url, ruta, contenido, datos, tienda, raiz }) {
  const cabeza = `<title>${limpio(titulo)}</title>
  <link rel="canonical" href="${limpio(url)}">
  <meta property="og:type" content="website"><meta property="og:site_name" content="${limpio(tienda)}"><meta property="og:locale" content="es_PE"><meta property="og:url" content="${limpio(url)}">
  <meta property="og:title" content="${limpio(titulo)}"><meta property="og:description" content="${limpio(descripcion)}"><meta property="og:image" content="${limpio(imagen)}"><meta name="twitter:card" content="summary_large_image">
  <script type="application/ld+json">${json(datos)}</script>
  <style>body #espera{position:static;display:block;max-width:640px;margin:auto;padding:22px;font:17px/1.55 system-ui,sans-serif;color:#16211e}body #espera img{width:100%;max-height:62vh;object-fit:contain;background:#f4f6f5}body #espera h1{font-size:27px;line-height:1.2;margin:16px 0 4px}body #espera b{font-size:21px}body #espera a{color:#a3154c}body #espera ul{padding:0;list-style:none;columns:2}body #espera li{margin:0 0 9px}</style>
  <script>history.replaceState(null, '', ${json(`${raiz}tienda/`)} + (location.search || '') + ${json(`#${ruta}`)})</script>`;
  const h = plantilla.replace(/<base href="[^"]*">/, `<base href="${raiz}tienda/">`).replace(/<meta name="description"[^>]*>/, `<meta name="description" content="${limpio(descripcion)}">`)
    .replace(/<meta property="og:[^>]*>\s*/g, '').replace(/<title>[^<]*<\/title>/, () => cabeza).replace(/<noscript>[\s\S]*?<\/noscript>/, '').replace(/<div id="espera"[\s\S]*?<\/div>/, () => `<div id="espera">${contenido}</div>`);
  if (!h.includes(limpio(url)) || !h.includes(contenido)) throw new Error('La página de la tienda cambió: revisa herramientas/compartir.mjs');
  return h;
}

export function paginasDe(t, { plantilla, raiz, origen, storage, generica }) {
  const { tienda, web, prendas } = t, foto = (p) => p ? (p.startsWith('http') ? p : `${storage}${p}`) : null, precio = (p) => p.precio_oferta ?? p.precio, base = `${origen}${raiz}t/${tienda.slug}/`, salida = [];
  const con = (p) => foto(p.fotos?.[0]?.path) ?? foto(web.logo_path) ?? generica, lugar = [tienda.distrito, tienda.provincia].filter(Boolean).map((x) => x[0] + x.slice(1).toLowerCase()).filter((x, i, l) => l.indexOf(x) === i).join(', ');
  const primera = prendas.find((p) => p.fotos?.length);
  salida.push({ ruta: `t/${tienda.slug}/index.html`, url: base, html: pagina({ plantilla, raiz, tienda: tienda.nombre, titulo: `${tienda.nombre}${lugar ? `, ropa en ${lugar}` : ', tienda de ropa'}`, descripcion: `Mira ${prendas.length === 1 ? 'la prenda' : `las ${prendas.length} prendas`} de ${tienda.nombre}, elige tu talla y pide en línea.`, imagen: foto(web.logo_path) ?? (primera ? con(primera) : generica), url: base, ruta: `/${tienda.slug}`,
    contenido: `<h1>${limpio(tienda.nombre)}</h1><p>${limpio([tienda.direccion, lugar].filter(Boolean).join(', '))}</p><ul>${prendas.slice(0, 200).map((p) => `<li><a href="${base}${p.id}/">${limpio(p.nombre)}</a>${precio(p) == null ? '' : ` ${soles(precio(p))}`}</li>`).join('')}</ul>`,
    datos: { '@context': 'https://schema.org', '@type': 'ClothingStore', name: tienda.nombre, url: base, image: foto(web.logo_path) ?? undefined, telephone: tienda.telefono ?? undefined, address: tienda.direccion ? { '@type': 'PostalAddress', streetAddress: tienda.direccion, addressLocality: lugar, addressCountry: 'PE' } : undefined } }) });
  for (const p of prendas) {
    const url = `${base}${p.id}/`, hay = p.variantes.filter((v) => v.stock > 0), tallas = [...new Set([...hay].sort((a, b) => a.talla_orden - b.talla_orden).map((v) => v.talla))], v = precio(p), img = con(p);
    const descripcion = corto([p.descripcion, tallas.length ? `Tallas ${tallas.join(', ')}.` : 'Agotada por ahora.', `En ${tienda.nombre}.`].filter(Boolean).join(' '), 200);
    salida.push({ ruta: `t/${tienda.slug}/${p.id}/index.html`, url, html: pagina({ plantilla, raiz, tienda: tienda.nombre, titulo: `${p.nombre}${v == null ? '' : `, ${soles(v)}`} | ${tienda.nombre}`, descripcion, imagen: img, url, ruta: `/${tienda.slug}/prenda/${p.id}`,
      contenido: `<img src="${limpio(img)}" alt="${limpio(p.nombre)}"><h1>${limpio(p.nombre)}</h1>${v == null ? '' : `<b>${soles(v)}</b>`}<p>${limpio(descripcion)}</p><p><a href="${base}">Ver todo ${limpio(tienda.nombre)}</a></p>`,
      datos: { '@context': 'https://schema.org', '@type': 'Product', name: p.nombre, image: [img], description: p.descripcion ?? descripcion, brand: p.marca ? { '@type': 'Brand', name: p.marca } : undefined, material: p.material ?? undefined, color: [...new Set(p.variantes.map((x) => x.color))].join(', '),
        offers: v == null ? undefined : { '@type': 'Offer', price: Number(v).toFixed(2), priceCurrency: 'PEN', availability: `https://schema.org/${hay.length ? 'InStock' : 'OutOfStock'}`, url, seller: { '@type': 'Organization', name: tienda.nombre } } } }) });
  }
  return salida;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === path.resolve(process.argv[1])) {
  const [sitio, raiz, origen] = process.argv.slice(2), { SUPABASE_URL: S, SUPABASE_ANON_KEY: K } = JSON.parse(fs.readFileSync(new URL('../publico.json', import.meta.url), 'utf8'));
  const rpc = async (f, d = {}) => { const r = await fetch(`${S}/rest/v1/rpc/${f}`, { method: 'POST', headers: { apikey: K, 'Content-Type': 'application/json', 'Content-Profile': 'percha' }, body: JSON.stringify(d) }); if (!r.ok) throw new Error(`${f}: ${r.status} ${(await r.text()).slice(0, 200)}`); return r.json(); };
  const op = { plantilla: fs.readFileSync(path.join(sitio, 'tienda/index.html'), 'utf8'), raiz, origen, storage: `${S}/storage/v1/object/public/percha-tiendas/`, generica: `${origen}${raiz}compartir.png` }, todas = [];
  for (const slug of await rpc('webs_en_linea')) { const t = await rpc('tienda_publica', { p_clave: slug }); if (t) todas.push(...paginasDe(t, op)); }
  for (const p of todas) { const f = path.join(sitio, p.ruta); fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, p.html); }
  fs.writeFileSync(path.join(sitio, 'sitemap.xml'), `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${todas.map((p) => `<url><loc>${limpio(p.url)}</loc></url>`).join('\n')}\n</urlset>\n`);
  // Para no publicar cada hora si nada cambió.
  fs.writeFileSync(path.join(sitio, 't-huella.txt'), crypto.createHash('sha256').update(todas.map((p) => p.html).join('')).digest('hex'));
  console.log(`${todas.length} páginas para compartir`);
}
