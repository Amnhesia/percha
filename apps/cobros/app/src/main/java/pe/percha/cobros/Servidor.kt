package pe.percha.cobros

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID
import java.util.concurrent.Executors

class ErrorPercha(m: String, val desvinculado: Boolean = false) : Exception(m)

/** Lo que se sabe de la vinculación. La llave solo vive en este celular. */
class Ajustes(private val c: Context) {
    private val p = c.applicationContext.getSharedPreferences("percha", Context.MODE_PRIVATE)
    // Se conserva al desvincular. Solo la tienda anterior puede liberar la instalación.
    val instalacion: String get() = p.getString("instalacion", null) ?: UUID.randomUUID().toString().also {
        check(p.edit().putString("instalacion", it).commit())
    }
    val desde: Long get() = p.getLong("desde", 0L)
    fun activar(r: JSONObject, nueva: Boolean) {
        val cambios = p.edit().putString("llave", r.getString("llave")).putString("tienda", r.getString("tienda"))
            .putString("tiendaId", r.getString("tienda_id")).putLong("desde", r.getLong("desde"))
            .putLong("ultimo", System.currentTimeMillis()).putString("error", "")
        if (nueva) { cambios.putBoolean("shalom", false).putBoolean("usaShalom", false); quitarCuenta() }
        check(cambios.commit())
    }
    fun desconectar() {
        quitarCuenta()
        p.edit().remove("llave").remove("desde").remove("tiendaId").remove("tienda").remove("ultimo").remove("dudas")
            .putBoolean("shalom", false).putBoolean("usaShalom", false).apply()
    }
    var llave: String? get() = p.getString("llave", null); set(v) = p.edit().putString("llave", v).apply()
    var tienda: String get() = p.getString("tienda", "") ?: ""; set(v) = p.edit().putString("tienda", v).apply()
    var ultimo: Long get() = p.getLong("ultimo", 0); set(v) = p.edit().putLong("ultimo", v).apply()
    /** Ya encendió el inicio automático de su marca. */
    var arranque: Boolean get() = p.getBoolean("arranque", false); set(v) = p.edit().putBoolean("arranque", v).apply()
    /** La tienda envía por Shalom: solo entonces se ofrece el rastreo. */
    var usaShalom: Boolean get() = p.getBoolean("usaShalom", false); set(v) = p.edit().putBoolean("usaShalom", v).apply()
    /** La persona activó la lectura de los avisos de Shalom. */
    var shalom: Boolean get() = p.getBoolean("shalom", false); set(v) = p.edit().putBoolean("shalom", v).apply()
    /** La persona ya entró a Shalom en este celular. La sesión la guarda la página de Shalom, no Percha. */
    var cuenta: Boolean get() = p.getBoolean("cuenta", false); set(v) = p.edit().putBoolean("cuenta", v).apply()
    /** Lo último que se vio en Shalom: cuándo, y una línea por envío. */
    var revisado: Long get() = p.getLong("revisado", 0); set(v) = p.edit().putLong("revisado", v).apply()
    var revision: String get() = p.getString("revision", "") ?: ""; set(v) = p.edit().putString("revision", v).apply()
    /** Revisar sin tocar nada. Encendido de fábrica: la persona ya conectó su cuenta para eso. */
    var sola: Boolean get() = p.getBoolean("sola", true); set(v) = p.edit().putBoolean("sola", v).apply()
    /** Cuándo se intentó por última vez y, si Shalom puso un freno, hasta cuándo esperar. */
    var intento: Long get() = p.getLong("intento", 0); set(v) = p.edit().putLong("intento", v).apply()
    var pausa: Long get() = p.getLong("pausa", 0); set(v) = p.edit().putLong("pausa", v).apply()
    /** Shalom cerró la sesión: no se insiste hasta que la persona entre otra vez. */
    var salio: Boolean get() = p.getBoolean("salio", false); set(v) = p.edit().putBoolean("salio", v).apply()
    var avisoShalom: String get() = p.getString("avisoShalom", "") ?: ""; set(v) = p.edit().putString("avisoShalom", v).apply()
    var pidioAvisos: Boolean get() = p.getBoolean("pidioAvisos", false); set(v) = p.edit().putBoolean("pidioAvisos", v).apply()
    /** Avisos de bancos que no se entendieron, sin sus números. No salen del celular si la persona no los comparte. */
    var dudas: List<String> get() = (p.getString("dudas", "") ?: "").lines().filter { it.isNotEmpty() }; set(v) = p.edit().putString("dudas", v.distinct().takeLast(5).joinToString("\n")).apply()
    /** Lo último que usó fue la administración: la app abre ahí. */
    var administra: Boolean get() = p.getBoolean("administra", false); set(v) = p.edit().putBoolean("administra", v).apply()
    fun quitarCuenta() {
        if (cuenta) CuentaShalom.olvidar(c)
        p.edit().remove("cuenta").remove("revisado").remove("revision").remove("intento").remove("pausa").remove("salio").remove("avisoShalom").remove("sola").apply()
    }
    var error: String get() = p.getString("error", "") ?: ""; set(v) = p.edit().putString("error", v).apply()
}

object Servidor {
    private val hilo = Executors.newSingleThreadExecutor()
    @Volatile var alCambiar: (() -> Unit)? = null

    private fun rpc(funcion: String, datos: JSONObject): String {
        val h = URL("${BuildConfig.SERVIDOR}/rest/v1/rpc/$funcion").openConnection() as HttpURLConnection
        try {
            h.requestMethod = "POST"; h.connectTimeout = 15000; h.readTimeout = 20000; h.doOutput = true
            mapOf("apikey" to BuildConfig.LLAVE_PUBLICA, "Content-Type" to "application/json", "Content-Profile" to "percha").forEach { (k, v) -> h.setRequestProperty(k, v) }
            h.outputStream.use { it.write(datos.toString().toByteArray()) }
            val bien = h.responseCode in 200..299
            val t = (if (bien) h.inputStream else h.errorStream)?.bufferedReader()?.use { it.readText() } ?: ""
            if (bien) return t
            val e = runCatching { JSONObject(t) }.getOrNull()
            throw ErrorPercha(e?.optString("message")?.ifEmpty { null } ?: "El servidor no responde (${h.responseCode})", e?.optString("hint") == "vincular")
        } finally { h.disconnect() }
    }

    fun vincular(c: Context, codigo: String, listo: (String?) -> Unit) = hilo.execute {
        val error = try {
            val a = Ajustes(c)
            if (a.llave != null) throw ErrorPercha("El celular ya está vinculado a ${a.tienda}")
            val r = JSONObject(rpc("telefono_activar", JSONObject().put("p_instalacion", a.instalacion).put("p_codigo", codigo).put("p_modelo", "${Build.MANUFACTURER} ${Build.MODEL}")))
            Cola.de(c).vaciar()
            a.activar(r, true)
            Tarea.programar(c)
            null
        } catch (e: ErrorPercha) { e.message } catch (_: Exception) { "No hay conexión. Revisa tu internet e intenta de nuevo." }
        listo(error)
    }

    /** Manda lo pendiente. Vacío también sirve: le dice a la tienda que el celular sigue escuchando. */
    fun enviar(c: Context, listo: (Boolean) -> Unit = {}) = hilo.execute { listo(enviarAhora(c.applicationContext)) }

    private fun iso(t: Long) = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(t))

    /** Los avisos de Shalom. Si fallan se reintentan después, sin estorbar a los pagos. */
    private fun envios(a: Ajustes, llave: String, cola: Cola): Boolean = try {
        do {
            val l = if (a.shalom) cola.enviosPendientes() else emptyList()
            val lista = JSONArray(l.map { f -> JSONObject().put("clave", f.clave).put("fuente", f.envio.fuente).put("texto", f.envio.texto).put("fecha", iso(f.fecha)) })
            val r = JSONObject(rpc("telefono_sincronizar", JSONObject().put("p_instalacion", a.instalacion).put("p_llave", llave).put("p_lee", a.shalom && EscuchaPagos.conectado).put("p_avisos", lista)))
            a.usaShalom = r.optBoolean("usa")
            val v = r.getJSONArray("avisos"); val dicho = (0 until v.length()).associate { v.getJSONObject(it).getString("clave") to v.getJSONObject(it) }
            l.forEach { f -> val x = dicho[f.clave]; cola.marcar(f.clave, x?.optString("estado") ?: "descartado", x?.takeUnless { it.isNull("detalle") }?.optString("detalle") ?: "", "envios") }
        } while (l.size == 40)
        true
    } catch (e: ErrorPercha) {
        if (e.desvinculado) throw e
        !a.shalom || cola.enviosPendientes().isEmpty()
    } catch (_: Exception) { !a.shalom || cola.enviosPendientes().isEmpty() }

    /** Manda lo que se vio en Shalom y trae qué paquetes siguen en camino. */
    fun paquetes(c: Context, vistos: JSONArray, listo: (JSONObject?, String) -> Unit) = hilo.execute {
        val a = Ajustes(c); var r: JSONObject? = null
        val error = try {
            if (a.desde == 0L) enviarAhora(c.applicationContext)          // recién actualizado desde una versión anterior
            r = JSONObject(rpc("telefono_envios", JSONObject().put("p_instalacion", a.instalacion).put("p_llave", a.llave ?: "").put("p_vistos", vistos)))
            ""
        } catch (e: ErrorPercha) { e.message ?: "" } catch (_: Exception) { "No hay conexión con tu tienda. Revisa tu internet." }
        listo(r, error)
    }

    private fun enviarAhora(c: Context): Boolean {
        val a = Ajustes(c); val llave = a.llave ?: return true; val cola = Cola.de(c)
        return try {
            if (a.desde == 0L) {
                val r = JSONObject(rpc("telefono_activar", JSONObject().put("p_instalacion", a.instalacion).put("p_llave", llave)))
                if (a.llave != llave) return true
                a.activar(r, false)
            }
            do {
                val l = cola.pendientes()
                // Vacío significa «sigo escuchando»: si no es cierto, no se dice. Al reconectarse, el servicio manda el suyo.
                if (l.isEmpty() && !EscuchaPagos.conectado) return envios(a, llave, cola)
                val pagos = JSONArray(l.map { f -> JSONObject().put("clave", f.clave).put("app", f.pago.app).put("monto", f.pago.monto).put("nombre", f.pago.nombre).put("codigo", f.pago.codigo ?: "").put("banco", f.pago.banco).put("fecha", iso(f.fecha)) })
                val r = JSONArray(rpc("telefono_sincronizar", JSONObject().put("p_instalacion", a.instalacion).put("p_llave", llave).put("p_pagos", pagos)))
                val dicho = (0 until r.length()).associate { r.getJSONObject(it).getString("clave") to r.getJSONObject(it) }
                l.forEach { f -> val x = dicho[f.clave]; cola.marcar(f.clave, x?.optString("estado") ?: "descartado", x?.takeUnless { it.isNull("detalle") }?.optString("detalle") ?: "") }
            } while (l.size == 40)
            a.ultimo = System.currentTimeMillis(); a.error = ""
            envios(a, llave, cola)
        } catch (e: ErrorPercha) {
            a.error = e.message ?: ""
            if (e.desvinculado && a.llave == llave) { a.desconectar(); cola.vaciar(); Tarea.parar(c) }
            e.desvinculado
        } catch (_: Exception) {
            a.error = "Sin conexión. Los pagos se guardan y se envían solos cuando vuelva."
            false
        } finally { alCambiar?.invoke() }
    }
}

/** Reintenta cuando vuelve el internet, y cada 15 minutos avisa que el celular sigue encendido. */
class Tarea : JobService() {
    private val ui = Handler(Looper.getMainLooper())
    override fun onStartJob(p: JobParameters): Boolean {
        EscuchaPagos.reconectar(this)
        // La revisión de Shalom necesita el hilo principal, y que Android no cierre la app mientras dura.
        Servidor.enviar(this) { bien -> ui.post { val fin = { jobFinished(p, !bien) }; if (!RevisionSola.siToca(this, false, fin)) fin() } }
        return true
    }
    override fun onStopJob(p: JobParameters): Boolean { RevisionSola.parar(); return true }

    companion object {
        private fun armar(c: Context, id: Int) = JobInfo.Builder(id, ComponentName(c, Tarea::class.java)).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
        private fun agenda(c: Context) = c.getSystemService(JobScheduler::class.java)
        fun programar(c: Context) { agenda(c).schedule(armar(c, 1).setPeriodic(15 * 60_000L).setPersisted(true).build()) }
        fun reintentar(c: Context) { agenda(c).schedule(armar(c, 2).setBackoffCriteria(20_000L, JobInfo.BACKOFF_POLICY_LINEAR).setPersisted(true).build()) }
        fun parar(c: Context) = agenda(c).cancelAll()
    }
}
