package pe.percha.cobros

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings

/**
 * Xiaomi, Oppo, Vivo, Huawei y Honor cierran en segundo plano las apps que no tienen «Inicio automático», un permiso propio de la marca.
 * Android no deja preguntar si ya está dado, así que lo confirma la persona.
 */
object Arranque {
    private val pantallas = mapOf(
        "xiaomi" to listOf("com.miui.securitycenter/com.miui.permcenter.autostart.AutoStartManagementActivity"),
        "oppo" to listOf("com.coloros.safecenter/com.coloros.safecenter.permission.startup.StartupAppListActivity", "com.coloros.safecenter/com.coloros.safecenter.startupapp.StartupAppListActivity"),
        "vivo" to listOf("com.vivo.permissionmanager/com.vivo.permissionmanager.activity.BgStartUpManagerActivity"),
        "huawei" to listOf("com.huawei.systemmanager/com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"),
        "honor" to listOf("com.hihonor.systemmanager/com.hihonor.systemmanager.startupmgr.ui.StartupNormalAppListActivity"),
    )

    /** La familia del celular, o null si su marca no pide este permiso. */
    fun marca(fabricante: String = BuildConfig.MARCA.ifEmpty { Build.MANUFACTURER }) = when (fabricante.lowercase()) {
        "xiaomi", "redmi", "poco" -> "xiaomi"; "oppo", "realme" -> "oppo"; "vivo", "iqoo" -> "vivo"; "huawei" -> "huawei"; "honor" -> "honor"; else -> null
    }

    /** Abre la lista de la marca. Si cambió de sitio, los datos de la app: ahí también suele estar. */
    fun abrir(a: Activity) {
        val directas = pantallas[marca()].orEmpty().map { Intent().setComponent(ComponentName.unflattenFromString(it)) }
        for (i in directas + Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${a.packageName}"))) {
            try { return a.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) { /* no está en este modelo: se prueba la siguiente */ }
        }
    }
}
