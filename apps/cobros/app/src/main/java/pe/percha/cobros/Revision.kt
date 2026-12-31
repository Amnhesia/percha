package pe.percha.cobros

import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Notification
import android.app.Presentation
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.TimeZone

private const val INGRESO = "${BuildConfig.SHALOM}/rastrea/login"
private const val BUSCADOR = "${BuildConfig.SHALOM}/rastrea"

enum class Fin { LISTO, SIN_SESION, FRENADA, FALLA }

/**
 * Busca en la página de Shalom, uno por uno, los envíos que la tienda ya registró. La usan la pantalla [CuentaShalom],
 * con la persona mirando, y [RevisionSola]. No lee la contraseña ni la sesión, y se detiene si Shalom no deja seguir.
 */
class Revision(private val c: Context, private val web: WebView, private val sola: Boolean, private val decir: (String, String) -> Unit, private val acabar: (Fin, String) -> Unit) {
    private enum class Paso { ENTRAR, PEDIR, ABRIR, ESPERAR, MANDAR, FIN }

    private val ui = Handler(Looper.getMainLooper())
    private val a = Ajustes(c)
    private var paso = Paso.FIN
    private var cola = ArrayDeque<Paquete>()
    private var vence = 0L
    private var fallas = 0
    private var viva = true
    val lineas = mutableListOf<String>()
    var total = 0; private set
    /** Mientras la persona escribe su contraseña, «atrás» la mueve dentro de la página. */
    val entrando get() = paso == Paso.ENTRAR

    init { web.webViewClient = Cliente() }

    fun empezar() {
        cola.clear(); lineas.clear(); total = 0; fallas = 0; a.intento = System.currentTimeMillis()
        // Sola, primero mira si hay algo en camino: si no hay nada, ni abre Shalom.
        if (sola) pedir(JSONArray()) else entrar("Entra con tu cuenta de Shalom Pro", "Escribes tu contraseña en la página de Shalom. Percha no la ve ni la guarda.")
    }
    fun seguir() { ui.removeCallbacks(mirar); ui.post(mirar) }
    fun pausar() = ui.removeCallbacks(mirar)
    fun cerrar() { viva = false; ui.removeCallbacksAndMessages(null) }

    private fun quedan(ms: Long) { vence = System.currentTimeMillis() + ms }
    private val vencio get() = System.currentTimeMillis() > vence
    private fun entrar(t: String, d: String) { paso = Paso.ENTRAR; quedan(45_000); decir(t, d); web.loadUrl(INGRESO) }

    private val mirar: Runnable = object : Runnable {
        override fun run() {
            if (!viva) return
            if (paso in listOf(Paso.ENTRAR, Paso.ABRIR, Paso.ESPERAR) && propia(Uri.parse(web.url ?: ""))) web.evaluateJavascript(PaginaShalom.MIRAR) { r -> if (viva) runCatching { Vista(JSONObject(r)) }.getOrNull()?.let(::ver) }
            else if (sola && paso == Paso.ENTRAR && vencio) terminar(Fin.FALLA, "Shalom no abrió")
            ui.postDelayed(this, 700)
        }
    }

    private fun ver(v: Vista) {
        val p = cola.firstOrNull()
        when (paso) {
            Paso.ENTRAR -> when {
                v.sesion -> { a.cuenta = true; if (sola || cola.isNotEmpty()) abrir() else pedir(JSONArray()) }
                sola && v.ingreso -> terminar(Fin.SIN_SESION, "Shalom cerró tu sesión. Entra otra vez para que la revisión siga sola.")
                sola && vencio -> terminar(Fin.FALLA, "Shalom no abrió")
            }
            Paso.ABRIR -> when {
                p == null -> terminar(Fin.LISTO)
                v.formulario && !v.ingreso && !v.vieja -> { paso = Paso.ESPERAR; quedan(30_000); web.evaluateJavascript(PaginaShalom.buscar(p), null) }
                vencio -> terminar(Fin.FALLA, "Shalom no terminó de abrir. Intenta de nuevo en unos minutos.")
            }
            Paso.ESPERAR -> when {
                p == null -> terminar(Fin.LISTO)
                v.ingreso || !v.sesion -> if (sola) terminar(Fin.SIN_SESION, "Shalom cerró tu sesión. Entra otra vez para que la revisión siga sola.") else entrar("Vuelve a entrar", "Shalom cerró tu sesión. Entra otra vez y la revisión sigue sola.")
                v.esDe(p) -> { fallas = 0; pedir(JSONArray().put(v.visto(p))) }
                v.frenada -> terminar(Fin.FRENADA, "Shalom no dejó seguir: «${v.error.trimEnd('.', ' ')}». Intenta más tarde.")
                v.error.isNotEmpty() -> saltar(p, "Shalom dice: ${v.error.trimEnd('.', ' ')}")
                vencio -> saltar(p, "Shalom no mostró el estado")
            }
            else -> {}
        }
    }

    /** Cada envío se busca en una página recién abierta: si no, Shalom muestra un momento el estado del anterior. */
    private fun abrir() {
        while (cola.isNotEmpty() && !cola.first().sirve) { val p = cola.removeFirst(); lineas += "Pedido ${p.pedidos}: revisa el número de orden y el código" }
        if (cola.isEmpty()) return terminar(Fin.LISTO)
        paso = Paso.ABRIR; quedan(30_000); web.evaluateJavascript(PaginaShalom.MARCAR) { if (viva) web.loadUrl(BUSCADOR) }
        decir("Revisando ${total - cola.size + 1} de $total", "Pedido ${cola.first().pedidos}. No cierres esta pantalla.")
    }

    private fun saltar(p: Paquete, motivo: String) {
        lineas += "Pedido ${p.pedidos}: $motivo"; cola.removeFirst()
        if (++fallas >= 2 && cola.isNotEmpty()) terminar(Fin.FALLA, "Shalom no está respondiendo. Intenta más tarde.") else siguiente()
    }
    private fun siguiente() { paso = Paso.MANDAR; ui.postDelayed({ if (viva) abrir() }, 3000) }

    /** Entrega a la tienda lo visto. La primera vez, vacío, trae la lista de los que siguen en camino. */
    private fun pedir(vistos: JSONArray) {
        val primera = vistos.length() == 0; paso = if (primera) Paso.PEDIR else Paso.MANDAR
        if (primera) decir("Cuenta conectada", "Buscando tus envíos en camino.")
        Servidor.paquetes(c, vistos) { r, error -> ui.post {
            if (!viva) return@post
            if (r == null) return@post terminar(Fin.FALLA, error)
            if (primera) {
                val l = r.getJSONArray("lista"); cola = ArrayDeque((0 until l.length()).map { l.getJSONObject(it) }.map { Paquete(it.getString("orden"), it.getString("codigo"), it.getString("pedidos")) }.take(if (sola) 15 else 200)); total = cola.size
                if (sola && cola.any { it.sirve }) entrar("Abriendo Shalom", "Un momento.") else abrir()
            } else {
                val d = r.getJSONArray("dichos").getJSONObject(0); val p = cola.removeFirst(); lineas += "Pedido ${p.pedidos}: ${d.optString("detalle")}"
                if (cola.isEmpty()) terminar(Fin.LISTO) else siguiente()
            }
        } }
    }

    private fun terminar(como: Fin, motivo: String = "") {
        if (paso == Paso.FIN) return
        paso = Paso.FIN
        if (como == Fin.LISTO || lineas.isNotEmpty()) { a.revisado = System.currentTimeMillis(); a.revision = lineas.joinToString("\n") }
        if (como == Fin.FRENADA) a.pausa = System.currentTimeMillis() + Turno.FRENO else if (como == Fin.LISTO) a.pausa = 0L
        a.salio = como == Fin.SIN_SESION; a.avisoShalom = if (como == Fin.FRENADA || como == Fin.SIN_SESION) motivo else ""
        acabar(como, motivo)
    }

    private fun propia(u: Uri): Boolean { val s = Uri.parse(BuildConfig.SHALOM); return u.scheme == s.scheme && u.host == s.host && u.port == s.port }

    private inner class Cliente : WebViewClient() {
        /** Aquí solo se abre Shalom. Lo demás, como recuperar la contraseña, va al navegador. */
        override fun shouldOverrideUrlLoading(v: WebView, r: WebResourceRequest): Boolean {
            if (!r.isForMainFrame || propia(r.url)) return false
            if (!sola && r.url.scheme == "https") try { c.startActivity(Intent(Intent.ACTION_VIEW, r.url)) } catch (_: Exception) { }
            return true
        }
        override fun onReceivedError(v: WebView, r: WebResourceRequest, e: WebResourceError) { if (r.isForMainFrame && viva) terminar(Fin.FALLA, "No se pudo abrir Shalom. Revisa tu internet.") }
        override fun onRenderProcessGone(v: WebView, d: RenderProcessGoneDetail): Boolean { if (viva) terminar(Fin.FALLA, "Shalom se cerró. Intenta de nuevo."); return true }
    }
}

/** Cuándo toca revisar. Pocas veces al día: es la cuenta de una persona, no un programa preguntando sin parar. */
object Turno {
    const val HORA = 3_600_000L
    const val CADA = 4 * HORA
    /** Si Shalom puso un freno, se le deja en paz medio día. */
    const val FRENO = 12 * HORA
    fun toca(ahora: Long, hora: Int, ultimo: Long, pausa: Long, abriendo: Boolean) = ahora >= pausa && if (abriendo) ahora - ultimo >= HORA / 2 else hora in 7..21 && ahora - ultimo >= CADA
    fun horaLima(t: Long) = Calendar.getInstance(TimeZone.getTimeZone("America/Lima")).apply { timeInMillis = t }.get(Calendar.HOUR_OF_DAY)
    /** Lo que cambió desde la última vez, para avisar solo de eso. */
    fun nuevas(antes: String, ahora: List<String>): List<String> { val v = antes.lines().toSet(); return ahora.filter { it !in v && Regex("lleg|entreg|destino|agencia", RegexOption.IGNORE_CASE).containsMatchIn(it) } }
}

/**
 * La revisión sin tocar nada: cada cuatro horas de día y al abrir la app, con la sesión que la persona dejó abierta en
 * Shalom. Es la misma página y los mismos pasos que en la pantalla. Si Shalom pide algo, se detiene y avisa a la persona.
 */
object RevisionSola {
    private val ui = Handler(Looper.getMainLooper())
    private var actual: Revision? = null
    private var web: WebView? = null
    private var ventana: Presentation? = null
    private var pantalla: VirtualDisplay? = null
    private var lector: ImageReader? = null
    private var alTerminar: (() -> Unit)? = null
    /** Está revisando ahora, o la persona tiene abierta la pantalla de Shalom. */
    val ocupada get() = actual != null || CuentaShalom.abierta

    /** Empieza si toca. Devuelve false si no hizo falta, y entonces [listo] no se llama. En el hilo principal. */
    fun siToca(c: Context, abriendo: Boolean, listo: () -> Unit = {}): Boolean {
        val a = Ajustes(c); val ahora = System.currentTimeMillis()
        if (ocupada || a.llave == null || !a.cuenta || !a.sola || a.salio || !Turno.toca(ahora, Turno.horaLima(ahora), a.intento, a.pausa, abriendo)) return false
        val antes = a.revision
        return try {
            alTerminar = listo; val w = armar(c.applicationContext)
            actual = Revision(c.applicationContext, w, true, { _, _ -> }) { fin, motivo ->
                val nuevas = Turno.nuevas(antes, actual?.lineas.orEmpty())
                if (fin == Fin.FRENADA || fin == Fin.SIN_SESION) avisar(c.applicationContext, if (fin == Fin.SIN_SESION) "Vuelve a entrar a Shalom" else "Shalom detuvo la revisión", motivo, CuentaShalom::class.java)
                else if (nuevas.isNotEmpty()) avisar(c.applicationContext, if (nuevas.size == 1) "Un envío cambió" else "${nuevas.size} envíos cambiaron", nuevas.joinToString("\n"), Principal::class.java)
                parar()
            }.also { it.empezar(); it.seguir() }
            ui.postDelayed(tope, 6 * 60_000L)
            Servidor.alCambiar?.invoke(); true
        } catch (_: Exception) { alTerminar = null; parar(); false }          // sin WebView en este celular
    }
    private val tope = Runnable { parar() }

    fun parar() {
        ui.removeCallbacks(tope); actual?.cerrar(); actual = null
        // Se suelta después: puede estar llamando desde la misma página.
        val w = web; val v = ventana; val p = pantalla; val l = lector; web = null; ventana = null; pantalla = null; lector = null
        ui.post { runCatching { v?.dismiss() }; runCatching { w?.destroy() }; runCatching { p?.release() }; runCatching { l?.close() } }
        alTerminar?.let { f -> alTerminar = null; f() }
        Servidor.alCambiar?.invoke()
    }

    /** La página necesita una pantalla donde dibujarse para funcionar igual que siempre; si no se puede, va sin ella. */
    private fun armar(c: Context): WebView {
        val ancho = 720; val alto = 1280
        try {
            val l = ImageReader.newInstance(ancho, alto, PixelFormat.RGBA_8888, 2).also { lector = it }
            l.setOnImageAvailableListener({ r -> runCatching { r.acquireLatestImage()?.close() } }, ui)
            val d = c.getSystemService(DisplayManager::class.java).createVirtualDisplay("percha-envios", ancho, alto, 320, l.surface, 0).also { pantalla = it }
            val p = Presentation(c, d.display); val w = pagina(p.context); p.setContentView(w); p.show(); ventana = p; web = w
            return w
        } catch (_: Exception) {
            runCatching { pantalla?.release() }; runCatching { lector?.close() }; pantalla = null; lector = null; ventana = null
            return pagina(c).also { it.layout(0, 0, ancho, alto); web = it }
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    fun pagina(c: Context) = WebView(c).apply { settings.apply { javaScriptEnabled = true; domStorageEnabled = true; allowFileAccess = false; allowContentAccess = false; setGeolocationEnabled(false) } }

    private fun avisar(c: Context, titulo: String, texto: String, donde: Class<*>) {
        val n = c.getSystemService(NotificationManager::class.java)
        n.createNotificationChannel(NotificationChannel("envios", "Envíos por Shalom", NotificationManager.IMPORTANCE_DEFAULT))
        val i = PendingIntent.getActivity(c, donde.name.hashCode(), Intent(c, donde).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        runCatching { n.notify(1, Notification.Builder(c, "envios").setSmallIcon(R.drawable.icono_aviso).setColor(c.getColor(R.color.cochinilla)).setContentTitle(titulo).setContentText(texto.lines().first()).setStyle(Notification.BigTextStyle().bigText(texto)).setContentIntent(i).setAutoCancel(true).build()) }
    }
}
