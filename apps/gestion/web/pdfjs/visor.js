// Convierte un PDF en imágenes para mostrarlo dentro de la aplicación. pdf.js (Apache 2.0) se descarga recién al usarse.
import * as pdf from './pdf.js';
pdf.GlobalWorkerOptions.workerSrc = new URL('./pdf.worker.js', import.meta.url).href;
export async function paginas(bytes, ancho, tope) {
  const tarea = pdf.getDocument({ data: bytes, isEvalSupported: false }), doc = await tarea.promise, r = [];
  try {
    for (let n = 1; n <= Math.min(doc.numPages, tope); n++) {
      const p = await doc.getPage(n), base = p.getViewport({ scale: 1 }), v = p.getViewport({ scale: ancho / base.width }), c = document.createElement('canvas');
      c.width = Math.round(v.width); c.height = Math.round(v.height);
      await p.render({ canvas: c, viewport: v, background: '#ffffff' }).promise;
      const b = await new Promise((si) => c.toBlob(si, 'image/png'));
      r.push(new Uint8Array(await b.arrayBuffer())); c.width = c.height = 0;
    }
  } finally { await tarea.destroy(); }
  return r;
}
