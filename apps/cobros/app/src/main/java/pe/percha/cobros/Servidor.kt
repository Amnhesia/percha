package pe.percha.cobros

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executors

class ErrorPercha(m: String, val desvinculado: Boolean = false) : Exception(m)

/** Lo que se sabe de la vinculación. La llave solo vive en este celular. */
class Ajustes(c: Context) {
    private val p = c.applicationContext.getSharedPreferences("percha", Context.MODE_PRIVATE)
    var llave: String? get() = p.getString("llave", null); set(v) = p.edit().putString("llave", v).apply()
    var tienda: String get() = p.getString("tienda", "") ?: ""; set(v) = p.edit().putString("tienda", v).apply()
    var ultimo: Long get() = p.getLong("ultimo", 0); set(v) = p.edit().putLong("ultimo", v).apply()
    /** Ya encendió el inicio automático de su marca. */
    var arranque: Boolean get() = p.getBoolean("arranque", false); set(v) = p.edit().putBoolean("arranque", v).apply()
    /** La tienda envía por Shalom: solo entonces se ofrece el rastreo. */
    var usaShalom: Boolean get() = p.getBoolean("usaShalom", false); set(v) = p.edit().putBoolean("usaShalom", v).apply()
    /** La persona activó la lectura de los avisos de Shalom. */
    var shalom: Boolean get() = p.getBoolean("shalom", false); set(v) = p.edit().putBoolean("shalom", v).apply()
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
            val r = JSONObject(rpc("telefono_vincular", JSONObject().put("p_codigo", codigo).put("p_modelo", "${Build.MANUFACTURER} ${Build.MODEL}")))
            Ajustes(c).apply { llave = r.getString("llave"); tienda = r.getString("tienda"); ultimo = System.currentTimeMillis(); this.error = "" }
            Tarea.programar(c)
            null
        } catch (e: ErrorPercha) { e.message } catch (_: Exception) { "No hay conexión. Revisa tu internet e intenta de nuevo." }
        listo(error)
    }

    /** Manda lo pendiente. Vacío también sirve: le dice a la tienda que el celular sigue escuchando. */
    fun enviar(c: Context, listo: (Boolean) -> Unit = {}) = hilo.execute { listo(enviarAhora(c.applicationContext)) }

    private fun iso(t: Long) = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(t))

    /** Los avisos de Shalom. Si fallan se reintentan después, sin estorbar a los pagos. */
    private fun envios(a: Ajustes, llave: String, cola: Cola): Boolean = try {
        do {
            val l = if (a.shalom) cola.enviosPendientes() else emptyList()
            val lista = JSONArray(l.map { f -> JSONObject().put("clave", f.clave).put("fuente", f.envio.fuente).put("texto", f.envio.texto).put("fecha", iso(f.fecha)) })
            val r = JSONObject(rpc("telefono_avisos", JSONObject().put("p_llave", llave).put("p_lee", a.shalom && EscuchaPagos.conectado).put("p_avisos", lista)))
            a.usaShalom = r.optBoolean("usa")
            val v = r.getJSONArray("avisos"); val dicho = (0 until v.length()).associate { v.getJSONObject(it).getString("clave") to v.getJSONObject(it) }
            l.forEach { f -> val x = dicho[f.clave]; cola.marcar(f.clave, x?.optString("estado") ?: "descartado", x?.takeUnless { it.isNull("detalle") }?.optString("detalle") ?: "", "envios") }
        } while (l.size == 40)
        true
    } catch (_: Exception) { !a.shalom || cola.enviosPendientes().isEmpty() }

    private fun enviarAhora(c: Context): Boolean {
        val a = Ajustes(c); val llave = a.llave ?: return true; val cola = Cola.de(c)
        return try {
            do {
                val l = cola.pendientes()
                // Vacío significa «sigo escuchando»: si no es cierto, no se dice. Al reconectarse, el servicio manda el suyo.
                if (l.isEmpty() && !EscuchaPagos.conectado) return envios(a, llave, cola)
                val pagos = JSONArray(l.map { f -> JSONObject().put("clave", f.clave).put("app", f.pago.app).put("monto", f.pago.monto).put("nombre", f.pago.nombre).put("codigo", f.pago.codigo ?: "").put("fecha", iso(f.fecha)) })
                val r = JSONArray(rpc("telefono_pagos", JSONObject().put("p_llave", llave).put("p_pagos", pagos)))
                val dicho = (0 until r.length()).associate { r.getJSONObject(it).getString("clave") to r.getJSONObject(it) }
                l.forEach { f -> val x = dicho[f.clave]; cola.marcar(f.clave, x?.optString("estado") ?: "descartado", x?.takeUnless { it.isNull("detalle") }?.optString("detalle") ?: "") }
            } while (l.size == 40)
            a.ultimo = System.currentTimeMillis(); a.error = ""
            envios(a, llave, cola)
        } catch (e: ErrorPercha) {
            a.error = e.message ?: ""
            if (e.desvinculado) a.llave = null
            e.desvinculado
        } catch (_: Exception) {
            a.error = "Sin conexión. Los pagos se guardan y se envían solos cuando vuelva."
            false
        } finally { alCambiar?.invoke() }
    }
}

/** Reintenta cuando vuelve el internet, y cada 15 minutos avisa que el celular sigue encendido. */
class Tarea : JobService() {
    override fun onStartJob(p: JobParameters): Boolean { EscuchaPagos.reconectar(this); Servidor.enviar(this) { bien -> jobFinished(p, !bien) }; return true }
    override fun onStopJob(p: JobParameters) = true

    companion object {
        private fun armar(c: Context, id: Int) = JobInfo.Builder(id, ComponentName(c, Tarea::class.java)).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
        private fun agenda(c: Context) = c.getSystemService(JobScheduler::class.java)
        fun programar(c: Context) { agenda(c).schedule(armar(c, 1).setPeriodic(15 * 60_000L).setPersisted(true).build()) }
        fun reintentar(c: Context) { agenda(c).schedule(armar(c, 2).setBackoffCriteria(20_000L, JobInfo.BACKOFF_POLICY_LINEAR).setPersisted(true).build()) }
        fun parar(c: Context) = agenda(c).cancelAll()
    }
}
