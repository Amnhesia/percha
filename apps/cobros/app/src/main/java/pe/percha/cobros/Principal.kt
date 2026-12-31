package pe.percha.cobros

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.graphics.Color
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.text.InputFilter
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.inputmethod.EditorInfo
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private const val TINTA = 0xFF16211E.toInt()
private const val TENUE = 0xFF5C6B65.toInt()
private const val CHILCA = 0xFF1F3A34.toInt()
private const val COCHINILLA = 0xFFA3154C.toInt()

/** Una sola pantalla: vincular, dar el permiso y ver que los pagos van llegando. */
class Principal : Activity() {
    private lateinit var cuerpo: LinearLayout
    private val ui = Handler(Looper.getMainLooper())
    private val a by lazy { Ajustes(this) }
    private var escrito = ""
    private var dormida = false
    private var uniendo = false
    private var falla = ""

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        cuerpo = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(20), dp(18), dp(20), dp(28)) }
        val cabeza = TextView(this).apply { text = "Percha Cobros"; textSize = 21f; setTextColor(Color.WHITE); typeface = Typeface.create("sans-serif-medium", Typeface.BOLD); setBackgroundColor(CHILCA); setPadding(dp(20), dp(16), dp(20), dp(16)) }
        val raiz = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(CHILCA); addView(cabeza, MATCH_PARENT, WRAP_CONTENT); addView(ScrollView(context).apply { setBackgroundColor(getColor(R.color.fondo)); isFillViewport = true; addView(cuerpo) }, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f)) }
        raiz.dentroDeLaPantalla()
        setContentView(raiz)
        if (b == null) { if (a.administra && intent?.data == null) administrar() else recibir(intent) }
    }

    override fun onResume() { super.onResume(); Servidor.alCambiar = { ui.post { if (!isFinishing) pintar() } }; pintar(); if (a.llave != null) { Servidor.enviar(this); RevisionSola.siToca(this, true) }
        // Recién abierta, Android tarda un momento en conectar el servicio: solo se avisa si pasado ese tiempo sigue cortado.
        dormida = false; EscuchaPagos.reconectar(this); ui.postDelayed(revisar, 5000) }
    override fun onPause() { super.onPause(); Servidor.alCambiar = null; ui.removeCallbacks(revisar) }
    private val revisar = Runnable { if (!EscuchaPagos.conectado) { dormida = true; pintar() } }

    private fun pintar(ya: Boolean = false) {
        val foco = (currentFocus as? EditText) != null
        if (ya) currentFocus?.clearFocus() else if (a.llave == null && foco) return          // no borrar lo que se está escribiendo
        cuerpo.removeAllViews()
        boton("Administrar mi tienda") { administrar() }
        texto("Ventas, pedidos, visitas y caja, con tu correo y tu contraseña de Percha.", s = 14.5f)
        espacio()
        when { a.llave == null -> vincular(); !EscuchaPagos.conPermiso(this) -> permiso(); else -> escuchando() }
    }

    private fun administrar() = startActivity(Intent(this, Administrar::class.java))

    // ---------- Vincular ----------
    private fun vincular() {
        titulo("Vincula este celular")
        texto("Debe ser el celular donde te llegan los avisos de Yape, Plin o tu banco.")
        if (a.error.isNotEmpty()) texto(a.error, COCHINILLA)
        paso("1", "En Percha, entra a Ventas, Yape, Plin y bancos, y toca Vincular celular.")
        paso("2", "Escanea el código QR que aparece.")
        boton(if (uniendo) "Vinculando" else "Escanear el código QR", false) { falla = ""; startActivityForResult(Intent(this, Escaner::class.java), 1) }.isEnabled = !uniendo
        if (falla.isNotEmpty()) texto(falla, COCHINILLA).accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        subtitulo("O escribe el código")
        val campo = EditText(this).apply {
            hint = "Tu código"; textSize = 24f; letterSpacing = .12f; gravity = Gravity.CENTER; setText(escrito); inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_CHARACTERS or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            filters = arrayOf(InputFilter.LengthFilter(9), InputFilter.AllCaps()); contentDescription = "Código para vincular"; background = caja(Color.WHITE, 0xFFB9C4BF.toInt()); setPadding(dp(12), dp(14), dp(12), dp(14)) }
        poner(campo, arriba = 10)
        val listo = {
            escrito = campo.text.toString()
            if (escrito.count { it.isLetterOrDigit() } != 8) { falla = "El código tiene 8 letras o números."; pintar(true) } else unir(escrito)
        }
        val v = boton("Vincular", false) { listo() }; v.isEnabled = !uniendo
        // El teclado tapaba el botón: se sube la pantalla y también vale la tecla de aceptar.
        campo.imeOptions = EditorInfo.IME_ACTION_DONE; campo.setOnEditorActionListener { _, _, _ -> if (!uniendo) listo(); true }
        campo.setOnFocusChangeListener { _, si -> if (si) v.postDelayed({ v.requestRectangleOnScreen(Rect(0, 0, v.width, v.height)) }, 450) }
        texto("Percha Cobros solo mira los avisos de Yape, BCP, Interbank, BBVA, Banco de la Nación, Scotiabank y BanBif. De cada pago recibido manda a tu tienda el monto, el nombre y el código de seguridad. No lee tus mensajes ni guarda tus claves. Si conectas tu cuenta de Shalom, mira ahí el estado de tus envíos. La cámara solo se usa para el QR.", TENUE, 13.5f)
    }

    private fun unir(codigo: String) {
        if (uniendo) return
        uniendo = true; falla = ""; pintar(true)
        Servidor.vincular(this, codigo) { error -> ui.post { uniendo = false; if (error == null) { escrito = "" } else falla = error; if (!isDestroyed) pintar(true) } }
    }

    @Deprecated("Alcanza para volver del escáner") override fun onActivityResult(n: Int, r: Int, d: Intent?) {
        if (r == RESULT_OK) d?.getStringExtra("codigo")?.let(::unir)
        else if (r == Escaner.SIN_CAMARA) { falla = "No se pudo usar la cámara. Escribe el código que sale debajo del QR."; pintar(true) }
    }

    /** Llega desde la página de la app. Cualquier web podría abrirla con un código suyo, así que siempre se pregunta. */
    private fun recibir(i: Intent?) {
        val codigo = Qr.codigo(i?.dataString) ?: return
        i?.data = null
        if (a.llave != null) { AlertDialog.Builder(this).setTitle("Este celular ya está vinculado").setMessage("Manda sus pagos a ${a.tienda}. Para cambiar de tienda, la administración debe quitarlo en Yape, Plin y bancos.").setPositiveButton("Entendido", null).show(); return }
        AlertDialog.Builder(this).setTitle("¿Vincular este celular?").setMessage("Los pagos que reciba por Yape, Plin o banco se mandarán a la tienda que te dio el código ${codigo.chunked(4).joinToString(" ")}.").setNegativeButton("Cancelar", null).setPositiveButton("Vincular") { _, _ -> unir(codigo) }.show()
    }
    override fun onNewIntent(i: Intent) { super.onNewIntent(i); recibir(i) }

    // ---------- Permiso ----------
    private fun permiso() {
        titulo("Falta un permiso")
        texto("Vinculado con ${a.tienda}. Ahora deja que Percha Cobros vea los avisos de pago.")
        boton("Dar permiso") { abrir(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)) }
        paso("1", "Busca Percha Cobros en la lista y enciéndelo.")
        paso("2", "Confirma con Permitir y vuelve aquí.")
        tarjeta("¿Dice «Configuración restringida»?", "Android protege las apps que no vienen de Google Play. Toca el botón, luego los tres puntos de arriba y «Permitir configuración restringida». Después vuelve a dar el permiso. Los tres puntos aparecen recién cuando ya intentaste darlo una vez.")
        boton("Abrir los datos de la app", false) { abrir(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))) }
        desvincular()
    }

    // ---------- Escuchando ----------
    private fun escuchando() {
        val cortada = dormida && !EscuchaPagos.conectado
        titulo(if (cortada) "No está escuchando" else "Escuchando pagos")
        if (cortada) {
            tarjeta("Android detuvo la app", "Apaga y vuelve a encender el permiso de Percha Cobros. Mientras tanto, los pagos no se confirman solos.")
            boton("Abrir el permiso") { abrir(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)) }
        }
        texto("${a.tienda}. ${if (a.ultimo > 0) "Último contacto con la tienda: ${hora(a.ultimo)}" else ""}")
        if (a.error.isNotEmpty()) tarjeta("Atención", a.error)
        if (Arranque.marca() != null && !a.arranque) {
            tarjeta("Enciende el inicio automático", "Tu celular cierra las apps que no tienen este permiso y los pagos dejarían de confirmarse. Busca Percha Cobros y enciéndelo.")
            boton("Abrir inicio automático") { Arranque.abrir(this) }
            boton("Ya lo encendí", false) { a.arranque = true; pintar() }
        }
        if (!getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName)) {
            tarjeta("Para que no se duerma", "Algunos celulares cierran las apps para ahorrar batería. Busca Percha Cobros y elige «Sin restricciones» o «No optimizar».")
            boton("Abrir ajustes de batería", false) { abrir(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) }
        }
        if (a.usaShalom || a.shalom || a.cuenta) shalom()
        val l = Cola.de(this).ultimos()
        subtitulo("Últimos pagos")
        if (l.isEmpty()) texto("Aquí saldrá cada Yape, Plin o transferencia que recibas. Pide que te manden S/ 1 para probar.")
        l.forEach { f ->
            val v = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; background = caja(Color.WHITE, 0xFFDDE4E0.toInt()); setPadding(dp(14), dp(11), dp(14), dp(11)) }
            fun linea(t: String, s: Float, c: Int, fuerte: Boolean = false) = v.addView(TextView(this).apply { text = t; textSize = s; setTextColor(c); if (fuerte) typeface = Typeface.DEFAULT_BOLD })
            linea("S/ %,.2f".format(Locale.US, f.pago.monto.toDouble()), 18f, TINTA, true)
            linea("${f.pago.nombre.ifEmpty { "Sin nombre" }}, ${medio(f.pago)}, ${hora(f.fecha)}", 14.5f, TENUE)
            linea(when (f.estado) { "asignado" -> f.detalle.ifEmpty { "Confirmado" } + if (f.detalle.startsWith("Pedido")) " confirmado" else ""; "pendiente" -> "Por enviar a la tienda"; else -> f.detalle.ifEmpty { "Recibido" } }, 14.5f, if (f.estado == "asignado") 0xFF1B6B47.toInt() else 0xFF8A5A00.toInt(), true)
            poner(v, arriba = 8)
        }
        dudas()
        desvincular()
    }

    private fun medio(p: Pago) = when (p.app) { "yape" -> "Yape"; "plin" -> if (p.banco.isEmpty()) "Plin" else "Plin de ${p.banco}"; else -> if (p.banco.isEmpty()) "Transferencia" else "Transferencia en ${p.banco}" }

    /** Los bancos cambian cómo escriben sus avisos. Lo que no se entendió se muestra, y la persona decide si lo manda. */
    private fun dudas() {
        val l = a.dudas; if (l.isEmpty()) return
        subtitulo("Avisos del banco que no entendí")
        texto("Si alguno es un pago recibido, compártelo con quien te dio Percha para que la app aprenda a leerlo. Los números van tapados.")
        l.forEach { d -> poner(TextView(this).apply { text = d; textSize = 15f; setTextColor(TINTA); background = caja(Color.WHITE, 0xFFDDE4E0.toInt()); setPadding(dp(14), dp(11), dp(14), dp(11)) }, 8) }
        boton("Compartir", false) { startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, l.joinToString("\n\n")), "Compartir")) }
        boton("Borrar esta lista", false) { a.dudas = emptyList(); pintar() }
    }

    // ---------- Shalom ----------
    private fun shalom() {
        subtitulo("Envíos por Shalom")
        if (!a.cuenta) {
            tarjeta("Usa tu cuenta de Shalom Pro", "Entra una vez con tu cuenta y Percha Cobros mirará sola el estado de cada envío que registraste en Percha. Tu contraseña la escribes en la página de Shalom: Percha no la ve ni la guarda.")
            boton("Conectar mi cuenta de Shalom") { startActivity(Intent(this, CuentaShalom::class.java)) }
        } else {
            if (a.avisoShalom.isNotEmpty()) tarjeta(if (a.salio) "Vuelve a entrar a Shalom" else "Shalom detuvo la revisión", a.avisoShalom)
            texto(if (RevisionSola.ocupada) "Revisando tus envíos ahora." else if (a.revisado > 0) "Última revisión: ${hora(a.revisado)}" else "Cuenta conectada.")
            texto(if (a.sola) "Se revisan solos cada 4 horas, de 7 de la mañana a 10 de la noche, y al abrir la app." else "La revisión automática está apagada.", s = 14.5f)
            a.revision.lines().filter { it.isNotEmpty() }.forEach { l -> poner(TextView(this).apply { text = l; textSize = 15.5f; setTextColor(TINTA); background = caja(Color.WHITE, 0xFFDDE4E0.toInt()); setPadding(dp(14), dp(11), dp(14), dp(11)) }, 8) }
            boton(if (a.salio) "Entrar a Shalom" else "Revisar mis envíos ahora") { startActivity(Intent(this, CuentaShalom::class.java)) }
            boton(if (a.sola) "Apagar la revisión automática" else "Encender la revisión automática", false) { a.sola = !a.sola; if (!a.sola) RevisionSola.parar(); pintar() }
            boton("Quitar mi cuenta de Shalom", false) { a.quitarCuenta(); pintar() }
        }
        if (!a.shalom) {
            texto("Si la app de Shalom te manda avisos a este celular, Percha Cobros también puede leerlos. De los demás mensajes solo comprueba si son de Shalom; si no lo son, los ignora.")
            boton("Leer los avisos de Shalom", false) { a.shalom = true; EscuchaPagos.repasar(); Servidor.enviar(this); pintar() }
            return
        }
        if (runCatching { packageManager.getPackageInfo(Envios.SHALOM, 0) }.isFailure) {
            tarjeta("Falta la app de Shalom", "Para leer sus avisos, instálala en este celular, entra con la cuenta con la que registras tus envíos y permite sus notificaciones.")
            boton("Instalar la app de Shalom") { tienda(Envios.SHALOM) }
        }
        val l = Cola.de(this).ultimosEnvios()
        if (l.isEmpty()) texto("Lectura de avisos encendida. Aquí saldrá cada aviso que mande Shalom.")
        l.forEach { f ->
            val v = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; background = caja(Color.WHITE, 0xFFDDE4E0.toInt()); setPadding(dp(14), dp(11), dp(14), dp(11)) }
            fun linea(t: String, s: Float, c: Int, fuerte: Boolean = false) = v.addView(TextView(this).apply { text = t; textSize = s; setTextColor(c); if (fuerte) typeface = Typeface.DEFAULT_BOLD })
            linea(if (f.estado == "pendiente") "Por enviar a la tienda" else f.detalle.ifEmpty { "Recibido" }, 16f, TINTA, true)
            linea(f.envio.texto, 14.5f, TENUE); linea(hora(f.fecha), 14.5f, TENUE)
            poner(v, arriba = 8)
        }
        boton("Dejar de leer los avisos de Shalom", false) { a.shalom = false; Servidor.enviar(this); pintar() }
    }

    private fun tienda(paquete: String) = try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$paquete"))) } catch (_: Exception) { abrir(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$paquete"))) }

    private fun desvincular() = boton("Desvincular este celular", false) {
        AlertDialog.Builder(this).setTitle("¿Desvincular?").setMessage("Se detendrán los pagos y el rastreo de Shalom. Para usar otra tienda, la administración debe quitar este celular en Yape, Plin y bancos.").setNegativeButton("Cancelar", null)
            .setPositiveButton("Desvincular") { _, _ -> a.desconectar(); a.error = ""; Cola.de(this).vaciar(); Tarea.parar(this); pintar() }.show()
    }

    // ---------- Piezas ----------
    private fun dp(n: Int) = (n * resources.displayMetrics.density).toInt()
    private fun hora(t: Long) = SimpleDateFormat("d MMM, HH:mm", Locale("es", "PE")).format(Date(t))
    private fun caja(fondo: Int, borde: Int) = GradientDrawable().apply { setColor(fondo); cornerRadius = dp(9).toFloat(); setStroke(dp(1), borde) }
    private fun poner(v: View, arriba: Int = 0) = cuerpo.addView(v, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(arriba) })
    private fun espacio() = cuerpo.addView(View(this).apply { setBackgroundColor(0xFFDDE4E0.toInt()) }, LinearLayout.LayoutParams(MATCH_PARENT, dp(1)).apply { topMargin = dp(22); bottomMargin = dp(22) })
    private fun titulo(t: String) = poner(TextView(this).apply { text = t; textSize = 26f; setTextColor(TINTA); typeface = Typeface.DEFAULT_BOLD; if (android.os.Build.VERSION.SDK_INT >= 28) isAccessibilityHeading = true })
    private fun subtitulo(t: String) = poner(TextView(this).apply { text = t; textSize = 19f; setTextColor(TINTA); typeface = Typeface.DEFAULT_BOLD }, 24)
    private fun texto(t: String, c: Int = TENUE, s: Float = 16f) = TextView(this).apply { text = t; textSize = s; setTextColor(c); setLineSpacing(0f, 1.15f) }.also { poner(it, 10) }
    private fun paso(n: String, t: String) = poner(LinearLayout(this).apply {
        isBaselineAligned = false; gravity = Gravity.CENTER_VERTICAL      // alineado por renglón, el texto de dos líneas salía cortado
        addView(TextView(context).apply { text = n; textSize = 17f; gravity = Gravity.CENTER; setTextColor(CHILCA); typeface = Typeface.DEFAULT_BOLD; background = caja(0xFFF9E3AE.toInt(), 0xFFF2B632.toInt()) }, LinearLayout.LayoutParams(dp(32), dp(32)).apply { marginEnd = dp(12) })
        addView(TextView(context).apply { text = t; textSize = 16f; setTextColor(TINTA) }, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)) }, 14)
    private fun tarjeta(t: String, d: String) = poner(LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; background = caja(0xFFFFF7E2.toInt(), 0xFFF2B632.toInt()); setPadding(dp(14), dp(12), dp(14), dp(12))
        addView(TextView(context).apply { text = t; textSize = 16f; setTextColor(TINTA); typeface = Typeface.DEFAULT_BOLD }); addView(TextView(context).apply { text = d; textSize = 15f; setTextColor(TINTA) }) }, 16)
    private fun boton(t: String, lleno: Boolean = true, f: () -> Unit) = Button(this).apply { text = t; isAllCaps = false; textSize = 17f; stateListAnimator = null; minHeight = dp(52)
        setTextColor(if (lleno) Color.WHITE else COCHINILLA); background = if (lleno) caja(COCHINILLA, COCHINILLA) else caja(Color.TRANSPARENT, 0xFFD9B4C2.toInt()); setOnClickListener { f() } }.also { poner(it, 16) }
    /** Los ajustes del celular van aparte: al volver a tocar el ícono de Percha se ve Percha. */
    private fun abrir(i: Intent) = try { startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) { startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}
