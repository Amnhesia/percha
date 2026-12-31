package pe.percha.cobros

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.WebStorage
import android.webkit.WebView
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

/** La página de Shalom dentro de la app. La persona entra ahí con su cuenta; después [Revision] busca los envíos de la tienda. */
class CuentaShalom : Activity() {
    private val a by lazy { Ajustes(this) }
    private var web: WebView? = null
    private var revision: Revision? = null
    private lateinit var titulo: TextView
    private lateinit var detalle: TextView
    private lateinit var otra: Button

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        abierta = true; if (RevisionSola.ocupada) RevisionSola.parar()          // la persona manda: se deja la que iba sola
        fun dp(n: Int) = (n * resources.displayMetrics.density).toInt()
        titulo = TextView(this).apply { textSize = 19f; setTextColor(Color.WHITE); typeface = Typeface.DEFAULT_BOLD }
        detalle = TextView(this).apply { textSize = 15f; setTextColor(Color.WHITE); accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE }
        fun boton(t: String, f: () -> Unit) = Button(this).apply { text = t; isAllCaps = false; textSize = 16f; setTextColor(Color.WHITE); setBackgroundColor(Color.TRANSPARENT); stateListAnimator = null; setOnClickListener { f() } }
        otra = boton("Intentar de nuevo") { otra.visibility = View.GONE; revision?.empezar() }.apply { visibility = View.GONE }
        val cabeza = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(18), dp(12), dp(18), dp(4)); addView(titulo); addView(detalle)
            addView(LinearLayout(context).apply { gravity = Gravity.END; addView(otra); addView(boton("Cerrar") { finish() }) }, MATCH_PARENT, WRAP_CONTENT) }
        val raiz = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(0xFF1F3A34.toInt()); addView(cabeza, MATCH_PARENT, WRAP_CONTENT) }
        raiz.dentroDeLaPantalla(); setContentView(raiz)
        web = try { RevisionSola.pagina(this) } catch (_: Exception) { null }          // Android System WebView apagado o a medio actualizar
        val w = web ?: return decir("No se puede abrir Shalom", "Actualiza «Android System WebView» en Google Play y vuelve a intentar.")
        raiz.addView(w, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        revision = Revision(this, w, false, ::decir, ::acabo).also { it.empezar() }
    }

    override fun onResume() { super.onResume(); web?.onResume(); revision?.seguir() }
    override fun onPause() { super.onPause(); revision?.pausar(); web?.onPause() }
    override fun onDestroy() { abierta = false; revision?.cerrar(); web?.destroy(); web = null; super.onDestroy() }
    @Deprecated("Alcanza para volver dentro de la página") override fun onBackPressed() { val w = web; if (revision?.entrando == true && w != null && w.canGoBack()) w.goBack() else @Suppress("DEPRECATION") super.onBackPressed() }

    private fun decir(t: String, d: String) { titulo.text = t; detalle.text = d }

    private fun acabo(como: Fin, motivo: String) {
        val r = revision ?: return
        if (como != Fin.LISTO) { otra.visibility = View.VISIBLE; return decir("La revisión se detuvo", motivo) }
        if (r.total == 0) decir("Cuenta conectada", "No tienes envíos en camino. Cuando registres uno en Percha, se revisará solo.") else decir("Listo", r.lineas.joinToString("\n"))
        // Para poder avisar de un envío que llegó, o de que Shalom pide entrar otra vez.
        if (Build.VERSION.SDK_INT >= 33 && !a.pidioAvisos && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) { a.pidioAvisos = true; requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 5) }
    }

    companion object {
        /** La persona tiene la pantalla abierta: la revisión sola espera. */
        @Volatile var abierta = false; private set
        /** Cierra la sesión de Shalom en este celular, sin tocar la de Percha, que vive en el mismo navegador interno. */
        fun olvidar(c: Context) = Handler(Looper.getMainLooper()).post { runCatching {
            RevisionSola.parar()
            CookieManager.getInstance().apply { getCookie(BuildConfig.SHALOM)?.split(';')?.forEach { x -> val n = x.substringBefore('=').trim(); for (d in listOf("", "; Domain=shalom.com.pe")) setCookie(BuildConfig.SHALOM, "$n=; Max-Age=0; Path=/$d") }; flush() }
            // Lo guardado por una página solo se borra entero desde esa misma dirección.
            val w = RevisionSola.pagina(c.applicationContext); w.loadDataWithBaseURL(BuildConfig.SHALOM, "<script>localStorage.clear();sessionStorage.clear()</script>", "text/html", "utf-8", null)
            WebStorage.getInstance().deleteOrigin(BuildConfig.SHALOM); Handler(Looper.getMainLooper()).postDelayed({ w.destroy() }, 4000)
        } }.let { }
    }
}
