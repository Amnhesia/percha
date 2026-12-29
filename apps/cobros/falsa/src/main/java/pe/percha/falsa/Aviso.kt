package pe.percha.falsa

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Publica un aviso con el texto que se le pida, para probar en el emulador. */
class Aviso : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val m = c.getSystemService(NotificationManager::class.java)
        m.createNotificationChannel(NotificationChannel("p", "Pagos", NotificationManager.IMPORTANCE_DEFAULT))
        m.notify(i.getIntExtra("id", 1), Notification.Builder(c, "p").setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle(i.getStringExtra("titulo") ?: "Confirmación de Pago").setContentText(i.getStringExtra("texto")).build())
    }
}
