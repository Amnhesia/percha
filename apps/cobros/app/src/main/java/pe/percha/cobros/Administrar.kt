package pe.percha.cobros

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlertDialog
import android.content.ActivityNotFoundException
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.MatrixCursor
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintManager
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Base64
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.webkit.JavascriptInterface
import android.webkit.MimeTypeMap
import android.webkit.RenderProcessGoneDetail
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import java.io.File
import java.io.FileNotFoundException

/**
 * La gestión de la tienda dentro de la app: ventas, pedidos, visitas y caja, con el correo y la contraseña de cada persona.
 * Es la misma gestión de la web; aquí se le presta lo que un navegador tiene y una app no: imprimir, compartir, fotos y enlaces.
 */
class Administrar : Activity() {
    private val a by lazy { Ajustes(this) }
    private lateinit var raiz: FrameLayout
    private var web: WebView? = null
    private var fotos: ValueCallback<Array<Uri>>? = null
    private var tomada: Uri? = null

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        raiz = FrameLayout(this).apply { setBackgroundColor(0xFF1F3A34.toInt()); dentroDeLaPantalla() }; setContentView(raiz)
        a.administra = true; Archivos.limpiar(this); abrir(b)
    }

    @SuppressLint("SetJavaScriptEnabled", "JavascriptInterface")
    private fun abrir(b: Bundle? = null) {
        val w = try { WebView(this) } catch (_: Exception) { return falla("No se puede abrir", "Actualiza «Android System WebView» en Google Play y vuelve a intentar.") }
        web = w
        w.setBackgroundColor(Color.WHITE)
        w.settings.apply { javaScriptEnabled = true; domStorageEnabled = true; allowFileAccess = false; allowContentAccess = false; setGeolocationEnabled(false); textZoom = 100; cacheMode = WebSettings.LOAD_DEFAULT; mediaPlaybackRequiresUserGesture = false }
        w.webViewClient = Cliente(); w.webChromeClient = Ventanas(); w.addJavascriptInterface(Puente(), "PerchaApp")
        raiz.removeAllViews(); raiz.addView(w, MATCH_PARENT, MATCH_PARENT)
        if (b == null || w.restoreState(b) == null) w.loadUrl(BuildConfig.GESTION)
    }

    override fun onSaveInstanceState(b: Bundle) { super.onSaveInstanceState(b); web?.saveState(b) }
    override fun onResume() { super.onResume(); web?.onResume(); if (a.llave != null) { Servidor.enviar(this); RevisionSola.siToca(this, true) } }
    override fun onPause() { super.onPause(); web?.onPause() }
    override fun onDestroy() { web?.destroy(); web = null; super.onDestroy() }
    @Deprecated("Alcanza para volver dentro de la gestión") override fun onBackPressed() { val w = web; if (w != null && w.canGoBack()) w.goBack() else moveTaskToBack(true) }

    private fun falla(t: String, d: String) { if (!isFinishing) AlertDialog.Builder(this).setTitle(t).setMessage(d).setCancelable(false).setPositiveButton("Intentar de nuevo") { _, _ -> web?.destroy(); abrir() }.setNegativeButton("Cerrar") { _, _ -> salir() }.show() }
    private fun salir() { a.administra = false; if (isTaskRoot) startActivity(Intent(this, Principal::class.java)); finish() }

    /** Dentro de la app solo va la gestión. La tienda pública, WhatsApp, mapas y lo demás se abren en su propia app. */
    private fun propia(u: Uri): Boolean { val g = Uri.parse(BuildConfig.GESTION); return u.scheme == g.scheme && u.host == g.host && u.port == g.port && u.path.orEmpty().startsWith(g.path.orEmpty()) }
    private fun fuera(u: Uri) {
        if (u.scheme !in setOf("https", "http", "tel", "mailto", "whatsapp", "geo")) return
        try { startActivity(Intent(Intent.ACTION_VIEW, u).addCategory(Intent.CATEGORY_BROWSABLE)) } catch (_: ActivityNotFoundException) { AlertDialog.Builder(this).setMessage("Este celular no tiene con qué abrir ese enlace.").setPositiveButton("Entendido", null).show() }
    }

    private inner class Cliente : WebViewClient() {
        override fun shouldOverrideUrlLoading(v: WebView, r: WebResourceRequest): Boolean { if (!r.isForMainFrame || propia(r.url)) return false; fuera(r.url); return true }
        override fun onReceivedError(v: WebView, r: WebResourceRequest, e: WebResourceError) { if (r.isForMainFrame) { v.loadUrl("about:blank"); falla("Sin conexión", "No se pudo abrir tu tienda. Revisa tu internet.") } }
        override fun onRenderProcessGone(v: WebView, d: RenderProcessGoneDetail): Boolean { web = null; raiz.removeAllViews(); v.destroy(); if (!isFinishing) abrir(); return true }
    }

    // ---------- Fotos de las prendas ----------
    private inner class Ventanas : WebChromeClient() {
        override fun onShowFileChooser(v: WebView, listo: ValueCallback<Array<Uri>>, p: FileChooserParams): Boolean {
            fotos?.onReceiveValue(null); fotos = listo; varias = p.mode == FileChooserParams.MODE_OPEN_MULTIPLE
            tipos = p.acceptTypes.flatMap { it.split(',') }.map { it.trim() }.filter { it.isNotEmpty() }.map { if (it.startsWith(".")) MimeTypeMap.getSingleton().getMimeTypeFromExtension(it.drop(1).lowercase()) ?: "*/*" else it }.distinct()
            if (conFoto && checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) requestPermissions(arrayOf(Manifest.permission.CAMERA), 2) else elegir()
            return true
        }
    }
    private var varias = false
    private var tipos = listOf<String>()
    private val conFoto get() = tipos.any { it.startsWith("image/") }
    override fun onRequestPermissionsResult(n: Int, p: Array<out String>, r: IntArray) { if (n == 2) elegir() }

    private fun elegir() {
        val i = Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType(tipos.singleOrNull() ?: if (tipos.isNotEmpty() && tipos.all { it.startsWith("image/") }) "image/*" else "*/*").putExtra(Intent.EXTRA_ALLOW_MULTIPLE, varias)
        if (tipos.size > 1) i.putExtra(Intent.EXTRA_MIME_TYPES, tipos.toTypedArray())
        val todo = Intent.createChooser(i, "Elegir archivo")
        tomada = null
        if (conFoto && checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            val u = Archivos.nuevo(this, "foto-${System.currentTimeMillis()}.jpg"); tomada = u
            todo.putExtra(Intent.EXTRA_INITIAL_INTENTS, arrayOf(Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, u).addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION).apply { clipData = android.content.ClipData.newRawUri("", u) }))
        }
        try { startActivityForResult(todo, 3) } catch (_: Exception) { fotos?.onReceiveValue(null); fotos = null }
    }

    @Deprecated("Alcanza para volver del selector") override fun onActivityResult(n: Int, r: Int, d: Intent?) {
        if (n != 3) return
        val l = if (r != RESULT_OK) null else d?.clipData?.let { c -> (0 until c.itemCount).mapNotNull { c.getItemAt(it).uri } }?.ifEmpty { null } ?: d?.data?.let { listOf(it) } ?: tomada?.takeIf { Archivos.pesa(this, it) }?.let { listOf(it) }
        fotos?.onReceiveValue(l?.toTypedArray()); fotos = null
    }

    // ---------- Lo que la gestión le pide a la app ----------
    /** Todo termina en una ventana de Android que la persona confirma. */
    private inner class Puente {
        @JavascriptInterface fun version() = BuildConfig.VERSION_CODE
        @JavascriptInterface fun imprimir(datos: String, nombre: String) = recibir(datos, nombre) { u, n -> AlertDialog.Builder(this@Administrar).setTitle(n).setItems(arrayOf("Imprimir", "Enviar o compartir", "Abrir")) { _, i -> when (i) { 0 -> alPapel(u, n); 1 -> compartir(u); else -> ver(u) } }.setNegativeButton("Cancelar", null).show() }
        @JavascriptInterface fun guardar(datos: String, nombre: String) = recibir(datos, nombre) { u, n -> AlertDialog.Builder(this@Administrar).setTitle(n).setItems(arrayOf("Enviar o compartir", "Abrir")) { _, i -> if (i == 0) compartir(u) else ver(u) }.setNegativeButton("Cancelar", null).show() }
        @JavascriptInterface fun cobros() { runOnUiThread { salir() } }
    }
    private fun recibir(datos: String, nombre: String, luego: (Uri, String) -> Unit) {
        val u = try { Archivos.guardar(this, nombre, Base64.decode(datos, Base64.DEFAULT)) } catch (_: Exception) { return }
        runOnUiThread { if (!isFinishing) luego(u, u.lastPathSegment.orEmpty()) }
    }
    private fun intento(que: String, u: Uri) = Intent(que).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION).apply { clipData = android.content.ClipData.newRawUri("", u) }
    private fun compartir(u: Uri) = lanzar(Intent.createChooser(intento(Intent.ACTION_SEND, u).setType(Archivos.tipo(u)).putExtra(Intent.EXTRA_STREAM, u), "Enviar"))
    private fun ver(u: Uri) = lanzar(intento(Intent.ACTION_VIEW, u).setDataAndType(u, Archivos.tipo(u)))
    private fun lanzar(i: Intent) { try { startActivity(i) } catch (_: Exception) { AlertDialog.Builder(this).setMessage("Este celular no tiene una app para abrir ese archivo. Usa «Enviar o compartir».").setPositiveButton("Entendido", null).show() } }

    /** Android cierra la app que le manda a imprimir un PDF dañado, y hay celulares sin servicio de impresión. */
    private fun alPapel(u: Uri, nombre: String) {
        val sano = try { contentResolver.openFileDescriptor(u, "r")!!.use { android.graphics.pdf.PdfRenderer(it).use { p -> p.pageCount > 0 } } } catch (_: Exception) { false }
        if (!sano) { AlertDialog.Builder(this).setMessage("El archivo llegó dañado. Vuelve a tocar imprimir en el comprobante.").setPositiveButton("Entendido", null).show(); return }
        val m: PrintManager? = getSystemService(PrintManager::class.java)
        val sirve = m != null && packageManager.hasSystemFeature(PackageManager.FEATURE_PRINTING) && try { m.print(nombre, Papel(u, nombre), null); true } catch (_: Exception) { false }
        if (!sirve) AlertDialog.Builder(this).setMessage("Este celular no puede imprimir directo. Usa «Enviar o compartir» para mandarlo a la app de tu impresora.").setPositiveButton("Enviar o compartir") { _, _ -> compartir(u) }.setNegativeButton("Cancelar", null).show()
    }

    private inner class Papel(private val u: Uri, private val nombre: String) : PrintDocumentAdapter() {
        override fun onLayout(antes: PrintAttributes?, ahora: PrintAttributes, s: CancellationSignal, r: LayoutResultCallback, x: Bundle?) = if (s.isCanceled) r.onLayoutCancelled() else r.onLayoutFinished(PrintDocumentInfo.Builder(nombre).setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT).build(), antes != ahora)
        override fun onWrite(p: Array<out PageRange>, d: ParcelFileDescriptor, s: CancellationSignal, r: WriteResultCallback) = try {
            contentResolver.openInputStream(u)!!.use { de -> ParcelFileDescriptor.AutoCloseOutputStream(d).use { de.copyTo(it) } }; r.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
        } catch (e: Exception) { r.onWriteFailed(e.message) }
    }
}

/** Presta a otra app, solo mientras la persona la usa, el comprobante que va a enviar o la foto que está tomando. */
class Archivos : ContentProvider() {
    override fun onCreate() = true
    override fun getType(u: Uri) = tipo(u)
    override fun openFile(u: Uri, modo: String): ParcelFileDescriptor = ParcelFileDescriptor.open(ruta(context!!, u.lastPathSegment ?: throw FileNotFoundException()), ParcelFileDescriptor.parseMode(modo))
    override fun query(u: Uri, p: Array<out String>?, s: String?, x: Array<out String>?, o: String?) = MatrixCursor(arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)).apply { addRow(arrayOf(u.lastPathSegment, ruta(context!!, u.lastPathSegment ?: "").length())) }
    override fun insert(u: Uri, v: ContentValues?): Uri? = null
    override fun update(u: Uri, v: ContentValues?, s: String?, x: Array<out String>?) = 0
    override fun delete(u: Uri, s: String?, x: Array<out String>?) = 0

    companion object {
        private fun carpeta(c: Context) = File(c.cacheDir, "prestados").apply { mkdirs() }
        /** Solo un nombre, nunca una ruta. */
        fun nombre(n: String) = n.replace(Regex("""[^\p{L}\p{N}._ -]"""), "-").trimStart('.', ' ').takeLast(80).ifEmpty { "archivo" }
        private fun ruta(c: Context, n: String) = File(carpeta(c), nombre(n))
        private fun de(c: Context, n: String): Uri = Uri.Builder().scheme("content").authority("${c.packageName}.archivos").appendPath(nombre(n)).build()
        fun guardar(c: Context, n: String, b: ByteArray): Uri { ruta(c, n).writeBytes(b); return de(c, n) }
        fun nuevo(c: Context, n: String): Uri = guardar(c, n, ByteArray(0))
        fun pesa(c: Context, u: Uri) = ruta(c, u.lastPathSegment ?: "").length() > 0
        fun tipo(u: Uri): String = MimeTypeMap.getSingleton().getMimeTypeFromExtension(u.lastPathSegment.orEmpty().substringAfterLast('.', "").lowercase()) ?: "application/octet-stream"
        fun limpiar(c: Context) = Thread { carpeta(c).listFiles()?.filter { System.currentTimeMillis() - it.lastModified() > 86_400_000 }?.forEach { it.delete() } }.start()
    }
}
