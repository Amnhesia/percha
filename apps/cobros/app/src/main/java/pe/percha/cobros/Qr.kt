package pe.percha.cobros

import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader

/** Lee el QR de «Vincular celular». La imagen no se guarda ni sale del celular. */
object Qr {
    private val nuestro = Regex("""^(?:https://\S{1,200}/app/#|perchacobros://vincular\?c=)?([A-Z0-9]{8})$""", RegexOption.IGNORE_CASE)

    /** El texto del QR de un cuadro de la cámara (NV21), o null si no se ve ninguno. No importa si está girado. */
    fun leer(cuadro: ByteArray, ancho: Int, alto: Int): String? = try {
        QRCodeReader().decode(BinaryBitmap(HybridBinarizer(PlanarYUVLuminanceSource(cuadro, ancho, alto, 0, 0, ancho, alto, false))), mapOf(DecodeHintType.TRY_HARDER to true)).text
    } catch (_: Exception) { null }

    /** El código para vincular que trae, o null si es el QR de otra cosa. */
    fun codigo(texto: String?) = nuestro.find(texto.orEmpty().trim())?.groupValues?.get(1)?.uppercase()
}
