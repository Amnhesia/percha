package pe.percha.cobros

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.security.MessageDigest

/** Android le avisa de cada notificación. Solo mira las de Yape y los bancos de [Lector.apps] y, si la tienda lo activó, las de Shalom; las demás ni las abre. */
class EscuchaPagos : NotificationListenerService() {
    override fun onListenerConnected() {
        conectado = true; yo = this
        // Lo que llegó mientras estaba apagado y sigue en la barra.
        runCatching { activeNotifications?.forEach(::mirar) }
        Servidor.enviar(this)
        Servidor.alCambiar?.invoke()
    }

    /** Algunos celulares cortan el servicio para ahorrar batería: se pide volver. */
    override fun onListenerDisconnected() { conectado = false; yo = null; Servidor.alCambiar?.invoke(); reconectar(this) }
    override fun onDestroy() { conectado = false; yo = null; super.onDestroy() }

    override fun onNotificationPosted(n: StatusBarNotification) = mirar(n)

    private fun mirar(n: StatusBarNotification) {
        val a = Ajustes(this)
        if (a.llave == null) return
        // Al volver a vincular, Android puede volver a publicar avisos de la tienda anterior.
        val fecha = n.notification.`when`.takeIf { it > 0 } ?: n.postTime
        if (fecha < a.desde || n.postTime < a.desde) return
        if (n.packageName in Lector.apps) pago(n)
        else if (a.shalom) Envios.fuente(n.packageName, runCatching { Telephony.Sms.getDefaultSmsPackage(this) }.getOrNull())?.let { envio(n, it) }
    }

    private fun envio(n: StatusBarNotification, fuente: String) {
        val x = n.notification.extras ?: return
        val cuerpo = (x.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: x.getCharSequence(Notification.EXTRA_TEXT) ?: return).toString()
        val e = Envios.leer(fuente, (x.getCharSequence(Notification.EXTRA_TITLE) ?: "").toString(), cuerpo, x.getBoolean("android.isGroupConversation")) ?: return
        val cuando = n.notification.`when`.takeIf { it > 0 } ?: n.postTime
        // Con número, el mismo texto en un día es el mismo aviso. Sin número pueden ser dos paquetes distintos: ahí manda la hora.
        val clave = huella(listOf("shalom", e.texto, if (e.texto.contains(Regex("""\d{5}"""))) cuando / 86_400_000 else cuando / 1000))
        if (Cola.de(this).guardar(clave, e, cuando)) { Servidor.alCambiar?.invoke(); Servidor.enviar(this) { bien -> if (!bien) Tarea.reintentar(this) } }
    }

    private fun huella(l: List<Any>) = MessageDigest.getInstance("SHA-256").digest(l.joinToString("|").toByteArray()).take(16).joinToString("") { "%02x".format(it) }

    private fun pago(n: StatusBarNotification) {
        val x = n.notification.extras ?: return
        val cuerpo = listOfNotNull(x.getCharSequence(Notification.EXTRA_BIG_TEXT), x.getCharSequence(Notification.EXTRA_TEXT)).map { it.toString() }
        val lineas = x.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.map { it.toString() } ?: emptyList()
        val cuando = n.notification.`when`.takeIf { it > 0 } ?: n.postTime
        val titulo = (x.getCharSequence(Notification.EXTRA_TITLE_BIG) ?: x.getCharSequence(Notification.EXTRA_TITLE) ?: "").toString()
        val pagos = (listOfNotNull(Lector.leer(n.packageName, cuerpo, titulo)) + lineas.mapNotNull { Lector.leer(n.packageName, listOf(it), titulo) }).distinct()
        if (pagos.isEmpty()) Lector.duda(n.packageName, titulo, cuerpo.firstOrNull() ?: "")?.let { d -> val a = Ajustes(this); if (d !in a.dudas) { a.dudas = a.dudas + d; Servidor.alCambiar?.invoke() } }
        var nuevo = false
        for (p in pagos) {
            // Con código de seguridad, el mismo pago tiene siempre la misma clave aunque el aviso se repita.
            val clave = huella(listOf(n.packageName, p.monto, p.nombre, p.codigo ?: "", if (p.codigo != null) cuando / 86_400_000 else cuando / 1000))
            nuevo = Cola.de(this).guardar(clave, p, cuando) || nuevo
        }
        if (nuevo) { Servidor.alCambiar?.invoke(); Servidor.enviar(this) { bien -> if (!bien) Tarea.reintentar(this) } }
    }

    companion object {
        /** Android está entregando los avisos ahora mismo. Tener el permiso no basta. */
        @Volatile var conectado = false; private set

        @Volatile private var yo: EscuchaPagos? = null
        /** Al activar el rastreo, los avisos de Shalom que siguen en la barra también cuentan. */
        fun repasar() { yo?.let { e -> runCatching { e.activeNotifications?.forEach(e::mirar) } } }

        fun reconectar(c: Context) { if (!conectado && conPermiso(c)) runCatching { requestRebind(ComponentName(c, EscuchaPagos::class.java)) } }
        fun conPermiso(c: Context) = Settings.Secure.getString(c.contentResolver, "enabled_notification_listeners").orEmpty().split(':').any { ComponentName.unflattenFromString(it)?.packageName == c.packageName }
    }
}
