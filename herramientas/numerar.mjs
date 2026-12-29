// Pone el número de la publicación en la dirección de los archivos que cambian: node herramientas/numerar.mjs carpeta numero
// Se llaman igual en todas las versiones, y sin esto el navegador puede reutilizar el anterior hasta 10 minutos aunque se recargue.
import fs from 'node:fs';
const [carpeta, n] = process.argv.slice(2); if (!/^\d+$/.test(n ?? '')) throw new Error('Falta el número');
const cambiar = (f, a, b) => { const r = `${carpeta}/${f}`, t = fs.readFileSync(r, 'utf8'); if (t.split(a).length !== 2) throw new Error(`${f}: se esperaba una vez ${a}`); fs.writeFileSync(r, t.replace(a, b)); };
cambiar('index.html', 'src="flutter_bootstrap.js"', `src="flutter_bootstrap.js?v=${n}"`);
cambiar('flutter_bootstrap.js', '"mainJsPath":"main.dart.js"', `"mainJsPath":"main.dart.js?v=${n}"`);
