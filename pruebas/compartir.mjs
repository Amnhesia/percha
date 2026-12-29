// Las páginas que leen WhatsApp y Google.  node pruebas/compartir.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { paginasDe } from '../herramientas/compartir.mjs';

const plantilla = fs.readFileSync(new URL('../apps/tienda/web/index.html', import.meta.url), 'utf8').replace('$FLUTTER_BASE_HREF', '/x/'), op = { plantilla, raiz: '/percha/', origen: 'https://a.pe', storage: 'https://s/', generica: 'https://a.pe/g.png' };
const prenda = (x = {}) => ({ id: '00000000-0000-4000-8000-000000000001', nombre: 'Jean recto', descripcion: 'Denim rígido.', precio: 1250, precio_oferta: 99.9, fotos: [{ path: 't/jean.jpg' }], variantes: [{ talla: 'L', talla_orden: 3, color: 'Azul', stock: 2 }, { talla: 'S', talla_orden: 1, color: 'Azul', stock: 1 }, { talla: 'M', talla_orden: 2, color: 'Azul', stock: 0 }], ...x });
const con = (p) => paginasDe({ tienda: { slug: 'retama', nombre: 'Retama & Co', distrito: 'LA VICTORIA', provincia: 'LIMA' }, web: {}, prendas: p }, op);

const [tienda, jean] = con([prenda()]);
assert.equal(jean.ruta, 't/retama/00000000-0000-4000-8000-000000000001/index.html');
for (const x of ['<title>Jean recto, S/ 99.90 | Retama &amp; Co</title>', 'property="og:image" content="https://s/t/jean.jpg"', 'Tallas S, L.', '<base href="/percha/tienda/">', '#/retama/prenda/00000000', '"availability":"https://schema.org/InStock"', '<h1>Jean recto</h1>']) assert.ok(jean.html.includes(x), x);
assert.equal(jean.html.match(/og:title/g).length, 1);
assert.ok(tienda.html.includes('href="https://a.pe/percha/t/retama/00000000-0000-4000-8000-000000000001/"') && tienda.html.includes('Retama &amp; Co, ropa en La victoria, Lima'));
const agotada = con([prenda({ fotos: [], precio: null, precio_oferta: null, variantes: [{ talla: 'M', talla_orden: 1, color: 'Azul', stock: 0 }] })])[1].html;
assert.ok(agotada.includes('https://a.pe/g.png') && agotada.includes('Agotada por ahora') && !agotada.includes('S/ ') && !agotada.includes('"offers"'));
const raro = con([prenda({ nombre: '"><script>alert(1)</script>', descripcion: '</script><img src=x onerror=y> $& $1' })])[1].html;
assert.ok(!raro.includes('<script>alert') && !raro.includes('<img src=x') && raro.includes('$&amp; $1'));
console.log('páginas para compartir: bien');
