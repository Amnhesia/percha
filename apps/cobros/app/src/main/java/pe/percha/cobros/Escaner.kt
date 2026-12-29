@file:Suppress("DEPRECATION")      // la cámara antigua: alcanza para leer un QR y funciona igual desde Android 8

package pe.percha.cobros

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.hardware.Camera
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.widget.Button
import android.widget.FrameLayout
import android.widget.TextView
import java.util.concurrent.Executors

/** Apunta al QR de la gestión y devuelve su código. La cámara solo se enciende en esta pantalla. */
class Escaner : Activity(), SurfaceHolder.Callback {
    private val hilo = Executors.newSingleThreadExecutor()
    private var camara: Camera? = null
    private var listo = false
    private lateinit var vista: SurfaceView
    private lateinit var aviso: TextView

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        fun dp(n: Int) = (n * resources.displayMetrics.density).toInt()
        vista = SurfaceView(this).apply { holder.addCallback(this@Escaner) }
        aviso = TextView(this).apply { text = "Apunta al código QR que sale en la gestión"; textSize = 18f; setTextColor(Color.WHITE); gravity = Gravity.CENTER; typeface = Typeface.DEFAULT_BOLD; setBackgroundColor(0x99000000.toInt()); setPadding(dp(16), dp(14), dp(16), dp(14)) }
        val marco = android.view.View(this).apply { background = GradientDrawable().apply { setColor(Color.TRANSPARENT); cornerRadius = dp(18).toFloat(); setStroke(dp(4), 0xFFF2B632.toInt()) } }
        val cancelar = Button(this).apply { text = "Cancelar"; isAllCaps = false; textSize = 17f; setOnClickListener { finish() } }
        val encima = FrameLayout(this).apply {
            addView(aviso, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.TOP))
            addView(marco, FrameLayout.LayoutParams(dp(250), dp(250), Gravity.CENTER))
            addView(cancelar, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.BOTTOM).apply { setMargins(dp(20), 0, dp(20), dp(20)) })
            setOnApplyWindowInsetsListener { v, i ->
                if (Build.VERSION.SDK_INT >= 30) { val s = i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout()); v.setPadding(s.left, s.top, s.right, s.bottom) }
                else v.setPadding(i.systemWindowInsetLeft, i.systemWindowInsetTop, i.systemWindowInsetRight, i.systemWindowInsetBottom)
                i
            }
        }
        setContentView(FrameLayout(this).apply { setBackgroundColor(Color.BLACK); addView(vista, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT, Gravity.CENTER)); addView(encima, MATCH_PARENT, MATCH_PARENT) })
        if (!permitida()) requestPermissions(arrayOf(Manifest.permission.CAMERA), 1)
    }

    private fun permitida() = checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
    override fun onRequestPermissionsResult(n: Int, p: Array<out String>, r: IntArray) { if (permitida()) encender() else if (r.isNotEmpty()) volver(SIN_CAMARA) }
    override fun onResume() { super.onResume(); encender() }
    override fun onPause() { super.onPause(); apagar() }
    override fun onDestroy() { super.onDestroy(); hilo.shutdown() }
    override fun surfaceCreated(h: SurfaceHolder) = encender()
    override fun surfaceChanged(h: SurfaceHolder, f: Int, w: Int, a: Int) = Unit
    override fun surfaceDestroyed(h: SurfaceHolder) = apagar()

    private fun encender() {
        if (camara != null || listo || !permitida() || vista.holder.surface?.isValid != true) return
        try {
            val id = (0 until Camera.getNumberOfCameras()).firstOrNull { info(it).facing == Camera.CameraInfo.CAMERA_FACING_BACK } ?: 0
            val c = Camera.open(id); camara = c
            val p = c.parameters
            val t = p.supportedPreviewSizes.filter { it.width <= 1280 && it.height <= 960 }.maxByOrNull { it.width * it.height } ?: p.previewSize
            p.setPreviewSize(t.width, t.height)
            listOf(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE, Camera.Parameters.FOCUS_MODE_AUTO).firstOrNull { it in p.supportedFocusModes.orEmpty() }?.let { p.focusMode = it }
            c.parameters = p
            c.setDisplayOrientation(info(id).orientation)          // la pantalla está fija en vertical
            // Que llene la pantalla sin estirarse: lo que sobra queda fuera.
            val dentro = vista.parent as FrameLayout; val largo = maxOf(dentro.height, dentro.width * t.width / t.height)
            vista.layoutParams = FrameLayout.LayoutParams(largo * t.height / t.width, largo, Gravity.CENTER)
            c.setPreviewDisplay(vista.holder); c.startPreview(); mirar(c, t.width, t.height)
        } catch (_: Exception) { volver(SIN_CAMARA) }
    }

    private fun info(id: Int) = Camera.CameraInfo().also { Camera.getCameraInfo(id, it) }

    /** Un cuadro a la vez: el siguiente se pide cuando se terminó de mirar este. */
    private fun mirar(c: Camera, w: Int, h: Int) {
        if (camara !== c) return
        c.setOneShotPreviewCallback { datos, _ ->
            if (hilo.isShutdown) return@setOneShotPreviewCallback
            hilo.execute {
                val texto = Qr.leer(datos, w, h); val codigo = Qr.codigo(texto)
                runOnUiThread {
                    if (codigo != null) { if (!listo) { listo = true; setResult(RESULT_OK, Intent().putExtra("codigo", codigo)); finish() } }
                    else { if (texto != null) aviso.text = "Ese QR es de otra cosa. Busca el de Vincular celular, en la gestión"; runCatching { mirar(c, w, h) } }
                }
            }
        }
    }

    private fun apagar() { camara?.run { runCatching { setOneShotPreviewCallback(null); stopPreview() }; release() }; camara = null }
    private fun volver(r: Int) { listo = true; setResult(r); finish() }

    companion object { const val SIN_CAMARA = 2 }
}
