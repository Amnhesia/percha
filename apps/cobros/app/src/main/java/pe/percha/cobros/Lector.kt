package pe.percha.cobros

/** Un pago recibido, ya leído del aviso. [app] es "yape", "plin" o "transferencia"; [monto] va como "1250.50". */
data class Pago(val app: String, val monto: String, val nombre: String, val codigo: String?, val banco: String = "")

/** La app que manda el aviso. [medio] es lo que se entiende si el texto no dice otra cosa. */
class Origen(val banco: String, val medio: String)

/**
 * Entiende los avisos de pago de Yape, de los bancos con Plin y de las transferencias. Todo pasa dentro del celular: de aquí solo
 * sale un [Pago]. Lo que no es dinero recibido (claves, promociones, dinero enviado) devuelve null y no se guarda ni se manda.
 */
object Lector {
    /** Solo estas aplicaciones. El sistema dice de cuál es cada aviso: otra app no puede hacerse pasar por Yape ni por un banco. */
    val apps = mapOf(
        "com.bcp.innovacxion.yapeapp" to Origen("Yape", "yape"),
        "com.bcp.bank.bcp" to Origen("BCP", "transferencia"),
        "com.bcp.bank.tlc" to Origen("BCP", "transferencia"),                          // Telecrédito, para empresas
        "pe.com.interbank.mobilebanking" to Origen("Interbank", "plin"),
        "pe.interbank.bie" to Origen("Interbank", "transferencia"),                    // Interbank Empresas
        "com.bbva.nxt_peru" to Origen("BBVA", "plin"),
        "com.bbva.GEMA.global" to Origen("BBVA", "transferencia"),                     // BBVA Empresas
        "pe.com.bn.app.bancodelanacion" to Origen("Banco de la Nación", "transferencia"),
        "pe.com.scotiabank.blpm.android.client" to Origen("Scotiabank", "plin"),
        "pe.com.banbif.pnappmobile" to Origen("BanBif", "plin"),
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

    // ---------- Transferencias ----------
    // Cada banco escribe su aviso a su modo y lo cambia sin avisar. Por eso no se espera una frase exacta: tiene que decir que entró dinero y no tener nada que indique otra cosa.
    private const val SOLES = """(?:S/\s*\.?|PEN)\s*(\d{1,3}(?:[., ]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)(?!\d)"""
    private val soles = Regex(SOLES, sinCaso)
    private val entra = Regex("""(?<!\p{L})(recibiste|(?:has|hemos)\s+recibido|recibid[oa]s?|te\s+(?:lleg[oóÓ]|(?:ha\s+|han\s+)?(?:transfiri[oóÓ]|transfirieron|transferido|envi[oóÓ]|enviaron|enviado|deposit[oóÓ]|depositaron|depositado|abon[oóÓ]|abonaron|abonado|hizo\s+una\s+transferencia))|abono|se\s+(?:ha\s+)?(?:abon[oóÓ]|abonado|deposit[oóÓ]|depositado|acredit[oóÓ]|acreditado)|dep[oóÓ]sito|a\s+tu\s+favor)(?!\p{L})""", sinCaso)
    private val transfiere = Regex("""transf|abon|dep[oóÓ]sit|acredit""", sinCaso)
    private val otraCosa = Regex("""(?<!\p{L})(desde\s+tu\s+cuenta|de\s+tu\s+cuenta|entre\s+tus\s+cuentas|cuentas?\s+propias?|cargo|retir\w*|consumo|compra\w*|d[eéÉ]bito|inter[eéÉ]s(?:es)?|pr[eéÉ]stamo|l[iíÍ]nea\s+de\s+cr[eéÉ]dito|tarjeta|cts|(?<!cuenta\s)sueldo|haberes|planilla|remuneraci[oóÓ]n|gratificaci[oóÓ]n|extorn\w*|revers\w*|anul\w*|rechaz\w*|pendiente|programad\w*|aprobad[oa]|oferta|gana|ganaste|ganar|g[aáÁ]nate|ganador|hasta|desde\s+S/|puedes|podr[aáÁ]s|si\s+recibes|recibe|no\s+se\s+pudo|bono|regalo|puntos|millas)(?!\p{L})""", sinCaso)
    private val saldo = Regex("""saldo[^.;]{0,40}?$SOLES""", sinCaso)
    private val persona = """(\p{L}[\p{L}'. ]{1,79}?)(?=\s+(?:en|a|al|el|con|desde|por|hacia|te|para|mediante)(?!\p{L})|\s*[.,;:!(*|-]|\s*\d|\s*$|\s+S/)"""
    private val deQuien = listOf(Regex("""^$persona(?=\s+te\s)""", sinCaso), Regex("""$SOLES\s+(?:de|enviad[oa]\s+por|por\s+parte\s+de)\s+$persona""", sinCaso), Regex("""(?:transferencia|abono|dep[oóÓ]sito|pago|recibida|recibido)\s+(?:de|enviad[oa]\s+por|por\s+parte\s+de)\s+$persona""", sinCaso), Regex("""(?:ordenante|remitente|enviad[oa]\s+por|de\s+parte\s+de)\s*:?\s+$persona""", sinCaso))
    private val noEsNombre = Regex("""^(tu|tus|su|la|el|los|las|una?|otr[oa]s?|cuentas?|ahorros?|terceros|bancos?|bcp|bbva|interbank|scotiabank|banbif|yape|plin|dinero|fondos|soles|cr[eéÉ]dito|transferencia|abono|dep[oóÓ]sito|pago|tercero|cliente|ingreso)(?!\p{L})""", sinCaso)
    private val operacion = Regex("""operaci[oóÓ]n\D{0,12}(\d{4,12})(?!\d)""", sinCaso)

    private fun transferencia(o: Origen, titulo: String, cuerpo: String): Pago? {
        val t = "$titulo. $cuerpo".trimStart('.', ' ')
        if (t.length !in 6..600 || salida.containsMatchIn(t) || ajeno.containsMatchIn(t) || otraCosa.containsMatchIn(t) || !entra.containsMatchIn(t)) return null
        val sin = saldo.replace(cuerpo, "")
        val m = (soles.find(sin) ?: soles.find(titulo))?.groupValues?.get(1)?.let(::aMonto) ?: return null
        val nombre = deQuien.firstNotNullOfOrNull { r -> r.find(sin)?.groupValues?.last()?.let(::limpio)?.takeIf { it.length > 2 && !noEsNombre.containsMatchIn(it) } }.orEmpty()
        return Pago(if (t.contains("plin", true)) "plin" else if (transfiere.containsMatchIn(t)) "transferencia" else o.medio, m, nombre, (codigo.find(t) ?: operacion.find(t))?.groupValues?.get(1), o.banco)
    }

    /** Un aviso de banco con un monto que no se entendió. Va sin números: sirve para enseñarle a la app cómo escribe ese banco. */
    fun duda(paquete: String, titulo: String, cuerpo: String): String? {
        val o = apps[paquete] ?: return null; val t = "$titulo. $cuerpo".replace(Regex("""\s+"""), " ").trim('.', ' ')
        if (!soles.containsMatchIn(t) || salida.containsMatchIn(t) || ajeno.containsMatchIn(t)) return null
        return "${o.banco}: ${t.replace(Regex("""\d"""), "#").take(220)}"
    }

    /** [textos]: el cuerpo del aviso y sus líneas, del más completo al más corto. */
    fun leer(paquete: String, textos: List<String>, titulo: String = ""): Pago? {
        val o = apps[paquete] ?: return null; val app = o.medio
        for (crudo in textos) {
            val t = crudo.replace(Regex("""\s+"""), " ").trim().replace(inicio, "")
            if (app != "yape" && (app == "transferencia" || transfiere.containsMatchIn(t) || transfiere.containsMatchIn(titulo))) { transferencia(o, titulo.replace(Regex("""\s+"""), " ").trim(), t)?.let { return it }; continue }
            if (t.length !in 6..600 || salida.containsMatchIn(t) || ajeno.containsMatchIn(t)) continue
            val (nombre, monto) = quienTe.find(t)?.let { it.groupValues[1] to it.groupValues[2] }
                ?: recibisteDe.find(t)?.let { it.groupValues[1] to it.groupValues[2] }
                ?: recibiste.find(t)?.let { it.groupValues[2] to it.groupValues[1] } ?: continue
            val m = aMonto(monto) ?: continue
            return Pago(app, m, limpio(nombre), codigo.find(t)?.groupValues?.get(1), if (app == "yape") "" else o.banco)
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
