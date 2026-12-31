package pe.percha.cobros

import org.json.JSONObject

/** Un paquete en camino, como lo anotó la tienda. */
class Paquete(val orden: String, val codigo: String, val pedidos: String) {
    /** El buscador de Shalom solo acepta de 8 a 10 dígitos y un código de 4 letras o números. */
    val sirve get() = orden.length in 8..10 && codigo.length == 4
}

/** Lo que se ve ahora en la página de Shalom. */
class Vista(j: JSONObject) {
    val sesion = j.optBoolean("sesion"); val formulario = j.optBoolean("formulario"); val ingreso = j.optBoolean("ingreso"); val vieja = j.optBoolean("vieja")
    val orden: String = j.optString("orden"); val titulo: String = j.optString("titulo"); val desde: String = j.optString("desde"); val cuando: String = j.optString("cuando"); val error: String = j.optString("error").take(160)
    /** El estado vale solo si la página lo muestra junto al mismo número que se buscó. */
    fun esDe(p: Paquete) = titulo.isNotEmpty() && orden.trimStart('0') == p.orden.trimStart('0')
    /** La protección de Shalom no dejó pasar: se deja de buscar. No se intenta sortear. */
    val frenada get() = Regex("seguridad|captcha|robot|demasiad|intentos", RegexOption.IGNORE_CASE).containsMatchIn(error)
    fun visto(p: Paquete): JSONObject = JSONObject().put("orden", p.orden).put("codigo", p.codigo).put("titulo", titulo).put("desde", desde).put("cuando", cuando)
}

object PaginaShalom {
    /**
     * Mira la página sin tocarla. Devuelve el número, el título del estado y sus fechas.
     * No devuelve la sesión, solo si existe, ni el nombre de quien recibió.
     */
    val MIRAR = """(() => {
  const limpio = (e) => (e.textContent || '').replace(/\s+/g, ' ').trim(), r = { vieja: !!window.perchaVieja, sesion: false, formulario: false, ingreso: false, orden: '', titulo: '', desde: '', cuando: '', error: '' };
  try { r.sesion = !!localStorage.getItem('token') && Date.now() < Number(localStorage.getItem('token_expires_at')); } catch (e) {}
  r.ingreso = !!document.querySelector('input[type=password]');
  r.formulario = !!document.querySelector('input[placeholder="N° de Orden"]') && !!document.querySelector('input[placeholder="Código de Orden"]');
  const t = document.querySelector('.swal2-popup.swal2-show .swal2-title'); if (t) r.error = limpio(t);
  const n = [...document.querySelectorAll('p,span,div')].find((e) => !e.children.length && /^N° DE ORDEN: ?\d+$/.test(limpio(e)));
  if (!n) return r;
  r.orden = limpio(n).replace(/\D/g, '');
  let c = n; while (c && !/En origen.*En tránsito.*En destino.*Entregado/.test(limpio(c))) c = c.parentElement;
  if (!c) return r;
  const estado = /^(Envío no confirmado|En origen|En tránsito|Demora de envíos|En destino( \(envío rechazado\))?|En reparto|Entregado|CAMBIÓ DE DESTINO|RETORNÓ AL ORIGEN)$/;
  const h = [...c.querySelectorAll('*')].find((e) => (n.compareDocumentPosition(e) & 2) && !e.contains(n) && estado.test(limpio(e))); if (h) r.titulo = limpio(h);
  const f = limpio(c), d = f.match(/Desde el (\d\d\/\d\d\/\d\d) a las (\d\d:\d\d)/), e = f.match(/[Ee]l día (\d\d\/\d\d\/\d\d) a las (\d\d:\d\d)/);
  if (d) r.desde = d[1] + ' ' + d[2];
  if (r.titulo === 'Entregado' && e) r.cuando = e[1] + ' ' + e[2]; else if (r.titulo === 'En destino') r.cuando = r.desde;
  return r;
})()"""

    /** Marca la página actual: mientras carga la siguiente, esta todavía responde y no hay que buscar en ella. */
    const val MARCAR = "window.perchaVieja = true"

    /** Escribe el número y el código en el buscador de Shalom y lo envía, como el botón Buscar. */
    fun buscar(p: Paquete): String {
        require(p.sirve && (p.orden + p.codigo).all { it in '0'..'9' || it in 'A'..'Z' })
        return """(() => {
  const o = document.querySelector('input[placeholder="N° de Orden"]'), c = document.querySelector('input[placeholder="Código de Orden"]'); if (!o || !c || !o.form) return false;
  for (const [e, v] of [[o, '${p.orden}'], [c, '${p.codigo}']]) { e.value = v; e.dispatchEvent(new Event('input', { bubbles: true })); e.dispatchEvent(new Event('change', { bubbles: true })); }
  setTimeout(() => o.form.requestSubmit(), 400); return true;
})()"""
    }
}
