package pe.percha.cobros

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject

private const val INGRESO = "${BuildConfig.SHALOM}/rastrea/login"
private const val BUSCADOR = "${BuildConfig.SHALOM}/rastrea"

/**
 * La página de Shalom dentro de la app. La persona entra ahí con su cuenta y la app busca, uno por uno, los envíos
 * que la tienda ya registró. No lee la contraseña ni la sesión, y se detiene si Shalom no deja seguir.
 */
class CuentaShalom : Activity() {
    private enum class Paso { ENTRAR, PEDIR, ABRIR, ESPERAR, MANDAR, FIN }

    private val ui = Handler(Looper.getMainLooper())
    private val a by lazy { Ajustes(this) }
    private var web: WebView? = null
    private lateinit var titulo: TextView
    private lateinit var detalle: TextView
    private lateinit var otra: Button
    private var paso = Paso.ENTRAR
    private var cola = ArrayDeque<Paquete>()
    private var total = 0
    private var vence = 0L
    private var fallas = 0
    private val lineas = mutableListOf<String>()

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        fun dp(n: Int) = (n * resources.displayMetrics.density).toInt()
        titulo = TextView(this).apply { textSize = 19f; setTextColor(Color.WHITE); typeface = Typeface.DEFAULT_BOLD }
        detalle = TextView(this).apply { textSize = 15f; setTextColor(Color.WHITE); accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE }
        fun boton(t: String, f: () -> Unit) = Button(this).apply { text = t; isAllCaps = false; textSize = 16f; setTextColor(Color.WHITE); setBackgroundColor(Color.TRANSPARENT); stateListAnimator = null; setOnClickListener { f() } }
        otra = boton("Intentar de nuevo") { empezar() }.apply { visibility = View.GONE }
        val cabeza = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(18), dp(12), dp(18), dp(4)); addView(titulo); addView(detalle)
            addView(LinearLayout(context).apply { gravity = Gravity.END; addView(otra); addView(boton("Cerrar") { finish() }) }, MATCH_PARENT, WRAP_CONTENT) }
        val raiz = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(0xFF1F3A34.toInt()); addView(cabeza, MATCH_PARENT, WRAP_CONTENT) }
        raiz.setOnApplyWindowInsetsListener { v, i ->
            if (android.os.Build.VERSION.SDK_INT >= 30) { val s = i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime() or WindowInsets.Type.displayCutout()); v.setPadding(s.left, s.top, s.right, s.bottom) }
            else @Suppress("DEPRECATION") v.setPadding(i.systemWindowInsetLeft, i.systemWindowInsetTop, i.systemWindowInsetRight, i.systemWindowInsetBottom)
            i
        }
        setContentView(raiz)
        web = try { WebView(this) } catch (_: Exception) { null }          // Android System WebView apagado o a medio actualizar
        val w = web ?: return decir("No se puede abrir Shalom", "Actualiza «Android System WebView» en Google Play y vuelve a intentar.")
        w.settings.apply { javaScriptEnabled = true; domStorageEnabled = true; allowFileAccess = false; allowContentAccess = false; setGeolocationEnabled(false) }
        w.webViewClient = Cliente()
        raiz.addView(w, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        empezar()
    }

    override fun onResume() { super.onResume(); web?.onResume(); ui.removeCallbacks(mirar); if (web != null) ui.post(mirar) }
    override fun onPause() { super.onPause(); ui.removeCallbacks(mirar); web?.onPause() }
    override fun onDestroy() { ui.removeCallbacksAndMessages(null); web?.destroy(); web = null; super.onDestroy() }
    @Deprecated("Alcanza para volver dentro de la página") override fun onBackPressed() { val w = web; if (paso == Paso.ENTRAR && w != null && w.canGoBack()) w.goBack() else @Suppress("DEPRECATION") super.onBackPressed() }

    private fun decir(t: String, d: String, reintento: Boolean = false) { titulo.text = t; detalle.text = d; otra.visibility = if (reintento) View.VISIBLE else View.GONE }
    private fun quedan(ms: Long) { vence = System.currentTimeMillis() + ms }

    private fun empezar() { cola.clear(); lineas.clear(); total = 0; fallas = 0; entrar("Entra con tu cuenta de Shalom Pro", "Escribes tu contraseña en la página de Shalom. Percha no la ve ni la guarda.") }
    private fun entrar(t: String, d: String) { paso = Paso.ENTRAR; decir(t, d); web?.loadUrl(INGRESO) }

    private val mirar: Runnable = object : Runnable {
        override fun run() {
            val w = web ?: return
            if (paso in listOf(Paso.ENTRAR, Paso.ABRIR, Paso.ESPERAR) && propia(Uri.parse(w.url ?: ""))) w.evaluateJavascript(PaginaShalom.MIRAR) { r -> if (web != null) runCatching { Vista(JSONObject(r)) }.getOrNull()?.let(::seguir) }
            ui.postDelayed(this, 700)
        }
    }

    private fun seguir(v: Vista) {
        val p = cola.firstOrNull()
        when (paso) {
            Paso.ENTRAR -> if (v.sesion) { a.cuenta = true; if (cola.isEmpty()) pedir(JSONArray()) else abrir() }
            Paso.ABRIR -> when {
                p == null -> terminar()
                v.formulario && !v.ingreso && !v.vieja -> { paso = Paso.ESPERAR; quedan(30_000); web?.evaluateJavascript(PaginaShalom.buscar(p), null) }
                System.currentTimeMillis() > vence -> parar("Shalom no terminó de abrir. Intenta de nuevo en unos minutos.")
            }
            Paso.ESPERAR -> when {
                p == null -> terminar()
                v.ingreso || !v.sesion -> entrar("Vuelve a entrar", "Shalom cerró tu sesión. Entra otra vez y la revisión sigue sola.")
                v.esDe(p) -> { fallas = 0; pedir(JSONArray().put(v.visto(p))) }
                v.frenada -> parar("Shalom no dejó seguir: «${v.error.trimEnd('.', ' ')}». Intenta más tarde.")
                v.error.isNotEmpty() -> saltar(p, "Shalom dice: ${v.error.trimEnd('.', ' ')}")
                System.currentTimeMillis() > vence -> saltar(p, "Shalom no mostró el estado")
            }
            else -> {}
        }
    }

    /** Cada envío se busca en una página recién abierta: si no, Shalom muestra un momento el estado del anterior. */
    private fun abrir() {
        while (cola.isNotEmpty() && !cola.first().sirve) { val p = cola.removeFirst(); lineas += "Pedido ${p.pedidos}: revisa el número de orden y el código" }
        if (cola.isEmpty()) return terminar()
        paso = Paso.ABRIR; quedan(30_000); web?.let { w -> w.evaluateJavascript(PaginaShalom.MARCAR) { if (web != null) w.loadUrl(BUSCADOR) } }
        decir("Revisando ${total - cola.size + 1} de $total", "Pedido ${cola.first().pedidos}. No cierres esta pantalla.")
    }

    private fun saltar(p: Paquete, motivo: String) {
        lineas += "Pedido ${p.pedidos}: $motivo"; cola.removeFirst()
        if (++fallas >= 2 && cola.isNotEmpty()) parar("Shalom no está respondiendo. Intenta más tarde.") else siguiente()
    }
    private fun siguiente() { paso = Paso.MANDAR; ui.postDelayed({ if (web != null && !isFinishing) abrir() }, 3000) }

    /** Entrega a la tienda lo visto. La primera vez, vacío, trae la lista de los que siguen en camino. */
    private fun pedir(vistos: JSONArray) {
        val primera = vistos.length() == 0; paso = if (primera) Paso.PEDIR else Paso.MANDAR
        if (primera) decir("Cuenta conectada", "Buscando tus envíos en camino.")
        Servidor.paquetes(this, vistos) { r, error -> ui.post {
            if (web == null || isFinishing) return@post
            if (r == null) return@post parar(error)
            if (primera) {
                val l = r.getJSONArray("lista"); cola = ArrayDeque((0 until l.length()).map { l.getJSONObject(it) }.map { Paquete(it.getString("orden"), it.getString("codigo"), it.getString("pedidos")) }); total = cola.size
                abrir()
            } else {
                val d = r.getJSONArray("dichos").getJSONObject(0); val p = cola.removeFirst(); lineas += "Pedido ${p.pedidos}: ${d.optString("detalle")}"
                if (cola.isEmpty()) terminar() else siguiente()
            }
        } }
    }

    private fun anotar() { a.revisado = System.currentTimeMillis(); a.revision = lineas.joinToString("\n") }
    private fun parar(motivo: String) { paso = Paso.FIN; if (lineas.isNotEmpty()) anotar(); decir("La revisión se detuvo", motivo, true) }
    private fun terminar() {
        paso = Paso.FIN; anotar()
        decir(if (total == 0) "Cuenta conectada" else "Listo", if (total == 0) "No tienes envíos en camino. Cuando registres uno en Percha, vuelve aquí y toca «Revisar mis envíos»." else lineas.joinToString("\n"))
    }

    private fun propia(u: Uri): Boolean { val s = Uri.parse(BuildConfig.SHALOM); return u.scheme == s.scheme && u.host == s.host && u.port == s.port }

    private inner class Cliente : WebViewClient() {
        /** Aquí solo se abre Shalom. Lo demás, como recuperar la contraseña, va al navegador. */
        override fun shouldOverrideUrlLoading(v: WebView, r: WebResourceRequest): Boolean {
            if (!r.isForMainFrame || propia(r.url)) return false
            if (r.url.scheme == "https") try { startActivity(Intent(Intent.ACTION_VIEW, r.url)) } catch (_: Exception) { }
            return true
        }
        override fun onReceivedError(v: WebView, r: WebResourceRequest, e: WebResourceError) { if (r.isForMainFrame) parar("No se pudo abrir Shalom. Revisa tu internet.") }
        override fun onRenderProcessGone(v: WebView, d: RenderProcessGoneDetail): Boolean { web = null; v.destroy(); finish(); return true }
    }

    companion object {
        /** Cierra la sesión de Shalom en este celular. */
        fun olvidar() = Handler(Looper.getMainLooper()).post { runCatching { WebStorage.getInstance().deleteAllData(); CookieManager.getInstance().apply { removeAllCookies(null); flush() } } }.let { }
    }
}
