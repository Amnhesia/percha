package pe.percha.cobros

/** Un pago recibido, ya leído del aviso. [monto] va como "1250.50". */
data class Pago(val app: String, val monto: String, val nombre: String, val codigo: String?)

/**
 * Entiende los avisos de pago de Yape y de los bancos con Plin. Todo pasa dentro del celular: de aquí solo sale un [Pago].
 * Lo que no es un pago recibido (claves, promociones, dinero enviado) devuelve null y no se guarda ni se manda.
 */
object Lector {
    /** Solo estas aplicaciones. El sistema dice de cuál es cada aviso: otra app no puede hacerse pasar por Yape. */
    val apps = mapOf(
        "com.bcp.innovacxion.yapeapp" to ("yape" to "Yape"),
        "com.bbva.nxt_peru" to ("plin" to "Plin de BBVA"),
        "pe.com.interbank.mobilebanking" to ("plin" to "Plin de Interbank"),
        "pe.com.scotiabank.blpm.android.client" to ("plin" to "Plin de Scotiabank"),
        "pe.com.banbif.pnappmobile" to ("plin" to "Plin de BanBif"),
    )

    private const val MONTO = """S/\s*\.?\s*(\d{1,3}(?:[., ]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)(?!\d)"""
    // Sin \b: Java y Android no tratan igual las tildes al buscar el fin de una palabra.
    private val sinCaso = setOf(RegexOption.IGNORE_CASE)
    // "ROSA QUISPE te envió un pago por S/ 1", "ROSA QUISPE te plineó S/1 ."
    private val quienTe = Regex("""^(.{2,80}?)\s+te\s+(?:ha\s+|han\s+)?(?:envi[oóÓ]|enviado|yape[oóÓ]|yapeado|yapearon|pline[oóÓ]|plineado|plinearon|transfiri[oóÓ]|transferido|pag[oóÓ]|hizo\s+un\s+(?:plin|yape))(?!\p{L})[^/]{0,40}?$MONTO""", sinCaso)
    // "Recibiste un Plin de S/ 20 de ROSA QUISPE", "Recibiste S/ 25.50 de MARIA LOPEZ"
    private val recibiste = Regex("""(?:recibiste|has\s+recibido|te\s+lleg[oóÓ])\s+(?:un\s+)?(?:plin|yape|pago|yapeo|plineo)?\s*(?:de|por)?\s*$MONTO\s+(?:de|enviado\s+por)\s+(.{2,80}?)(?:[.!]|$)""", sinCaso)
    // "Recibiste un Plin de ROSA QUISPE por S/ 20"
    private val recibisteDe = Regex("""(?:recibiste|has\s+recibido|te\s+lleg[oóÓ])\s+un\s+(?:plin|yape|pago|yapeo|plineo)\s+de\s+(.{2,80}?)\s+por\s+$MONTO""", sinCaso)
    private val codigo = Regex("""c[oóÓ]d(?:igo|\.)?\s*(?:de\s+)?seguridad\s*(?:es)?\s*:?\s*(\d{3,6})(?!\d)""", sinCaso)
    private val salida = Regex("""(?<!\p{L})(enviaste|plineaste|yapeaste|hiciste|realizaste|pagaste|transferiste|enviado\s+a|fue\s+enviado)(?!\p{L})""", sinCaso)
    private val ajeno = Regex("""(?<!\p{L})(clave|token|otp|verificaci[oóÓ]n|cashback|devoluci[oóÓ]n|devolvieron|promoci[oóÓ]n|sorteo|premio|cup[oóÓ]n|solicit\w*|te\s+pide|te\s+est[aáÁ]\s+pidiendo|cobro\s+pendiente)(?!\p{L})""", sinCaso)
    private val inicio = Regex("""^(?:confirmaci[oóÓ]n\s+de\s+pago\s*:?\s*)?(?:[¡!]?\s*yape\s*!\s*)?""", sinCaso)

    /** [textos]: el cuerpo del aviso y sus líneas, del más completo al más corto. */
    fun leer(paquete: String, textos: List<String>): Pago? {
        val app = apps[paquete]?.first ?: return null
        for (crudo in textos) {
            val t = crudo.replace(Regex("""\s+"""), " ").trim().replace(inicio, "")
            if (t.length !in 6..600 || salida.containsMatchIn(t) || ajeno.containsMatchIn(t)) continue
            val (nombre, monto) = quienTe.find(t)?.let { it.groupValues[1] to it.groupValues[2] }
                ?: recibisteDe.find(t)?.let { it.groupValues[1] to it.groupValues[2] }
                ?: recibiste.find(t)?.let { it.groupValues[2] to it.groupValues[1] } ?: continue
            val m = aMonto(monto) ?: continue
            return Pago(app, m, limpio(nombre), codigo.find(t)?.groupValues?.get(1))
        }
        return null
    }

    private fun limpio(n: String) = n.trim().trim('.', ',', ':', '!', '¡', '-', ' ').take(80)

    /** "1,250.50", "1.250,50", "5,50" y "20" a "1250.50", "5.50" y "20.00". */
    fun aMonto(s: String): String? {
        val t = s.replace(" ", "")
        val i = t.indexOfLast { it == '.' || it == ',' }
        val conDecimales = i >= 0 && t.length - i - 1 in 1..2
        val entero = (if (conDecimales) t.substring(0, i) else t).filter { it.isDigit() }.trimStart('0').ifEmpty { "0" }
        val dec = (if (conDecimales) t.substring(i + 1) else "").padEnd(2, '0')
        if (entero.length > 6 || (entero == "0" && dec == "00")) return null
        return "$entero.$dec"
    }
}
