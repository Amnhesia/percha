package pe.percha.cobros

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.security.MessageDigest

/** Android le avisa de cada notificación. Solo mira las de Yape y los bancos con Plin; las demás ni las abre. */
class EscuchaPagos : NotificationListenerService() {
    override fun onListenerConnected() {
        conectado = true
        // Lo que llegó mientras estaba apagado y sigue en la barra.
        runCatching { activeNotifications?.forEach(::mirar) }
        Servidor.enviar(this)
        Servidor.alCambiar?.invoke()
    }

    /** Algunos celulares cortan el servicio para ahorrar batería: se pide volver. */
    override fun onListenerDisconnected() { conectado = false; Servidor.alCambiar?.invoke(); reconectar(this) }
    override fun onDestroy() { conectado = false; super.onDestroy() }

    override fun onNotificationPosted(n: StatusBarNotification) = mirar(n)

    private fun mirar(n: StatusBarNotification) {
        if (n.packageName !in Lector.apps || Ajustes(this).llave == null) return
        val x = n.notification.extras ?: return
        val cuerpo = listOfNotNull(x.getCharSequence(Notification.EXTRA_BIG_TEXT), x.getCharSequence(Notification.EXTRA_TEXT)).map { it.toString() }
        val lineas = x.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.map { it.toString() } ?: emptyList()
        val cuando = n.notification.`when`.takeIf { it > 0 } ?: n.postTime
        val pagos = (listOfNotNull(Lector.leer(n.packageName, cuerpo)) + lineas.mapNotNull { Lector.leer(n.packageName, listOf(it)) }).distinct()
        var nuevo = false
        for (p in pagos) {
            // Con código de seguridad, el mismo pago tiene siempre la misma clave aunque el aviso se repita.
            val huella = listOf(n.packageName, p.monto, p.nombre, p.codigo ?: "", if (p.codigo != null) cuando / 86_400_000 else cuando / 1000).joinToString("|")
            val clave = MessageDigest.getInstance("SHA-256").digest(huella.toByteArray()).take(16).joinToString("") { "%02x".format(it) }
            nuevo = Cola.de(this).guardar(clave, p, cuando) || nuevo
        }
        if (nuevo) { Servidor.alCambiar?.invoke(); Servidor.enviar(this) { bien -> if (!bien) Tarea.reintentar(this) } }
    }

    companion object {
        /** Android está entregando los avisos ahora mismo. Tener el permiso no basta. */
        @Volatile var conectado = false; private set

        fun reconectar(c: Context) { if (!conectado && conPermiso(c)) runCatching { requestRebind(ComponentName(c, EscuchaPagos::class.java)) } }
        fun conPermiso(c: Context) = Settings.Secure.getString(c.contentResolver, "enabled_notification_listeners").orEmpty().split(':').any { ComponentName.unflattenFromString(it)?.packageName == c.packageName }
    }
}
