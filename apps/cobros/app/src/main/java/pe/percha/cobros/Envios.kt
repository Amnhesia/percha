package pe.percha.cobros

/** Un aviso de Shalom sobre un envío. [fuente] es "app", "sms" o "whatsapp". */
data class Envio(val fuente: String, val texto: String)

/**
 * Reconoce los avisos de Shalom, si la tienda activó el rastreo. Se manda su texto y la tienda lo interpreta: si Shalom cambia
 * cómo escribe, no hace falta otra versión de la app. Lo que no es de Shalom, o trae una clave de acceso, no sale del celular.
 */
object Envios {
    const val SHALOM = "pe.com.shalom.overskull"
    private val whatsapp = setOf("com.whatsapp", "com.whatsapp.w4b")
    private val mensajes = setOf("com.google.android.apps.messaging", "com.android.mms", "com.samsung.android.messaging", "com.miui.mms")

    private val sinCaso = setOf(RegexOption.IGNORE_CASE)
    private val firma = Regex("""(?<!\p{L})shalom(?!\p{L})""", sinCaso)
    private val empieza = Regex("""^[^\p{L}]{0,6}shalom(?!\p{L})""", sinCaso)
    // Con las tildes en mayúscula escritas: Java y Android no las tratan igual.
    private val deEnvio = Regex("""(?<!\p{L})(env[iíÍ]os?|encomiendas?|paquetes?|pedidos?|gu[iíÍ]as?|[oóÓ]rden(?:es)?)(?!\p{L})""", sinCaso)
    private val numero = Regex("""(?<!\d)\d{5,12}(?!\d)""")
    private val acceso = Regex("""verificaci[oóÓ]n|contrase[nñÑ]a|(?<!\p{L})(otp|token)(?!\p{L})|(iniciar|inicio\s+de)\s+sesi[oóÓ]n|clave\s+(din[aáÁ]mica|de\s+acceso|web)|c[oóÓ]digo\s+de\s+acceso""", sinCaso)
    /** La clave de recojo no hace falta para rastrear: se tapa antes de salir del celular. */
    private val recojo = Regex("""((?:clave|pin|c[oóÓ]digo\s+de\s+seguridad)\D{0,30}?)(?<!\d)\d{4}(?!\d)""", sinCaso)

    /** De dónde viene, o null si esa aplicación no interesa. [sms] es la que el celular usa para los mensajes de texto. */
    fun fuente(paquete: String, sms: String? = null): String? = when { paquete == SHALOM -> "app"; paquete in whatsapp -> "whatsapp"; paquete == sms || paquete in mensajes -> "sms"; else -> null }

    fun leer(fuente: String, titulo: String, cuerpo: String, grupo: Boolean = false): Envio? {
        val t = limpio(titulo); val c = limpio(cuerpo)
        if (c.isEmpty()) return null
        // El sistema asegura que el aviso es de la app de Shalom. En los mensajes cualquiera puede escribir: debe firmar Shalom y hablar de un envío con su número.
        if (fuente != "app") {
            if (grupo || !(firma.containsMatchIn(t) || fuente == "sms" && empieza.containsMatchIn(c))) return null
            if (!deEnvio.containsMatchIn(c) || !numero.containsMatchIn(c)) return null
        }
        if (acceso.containsMatchIn("$t $c")) return null
        val todo = if (fuente == "app" && t.isNotEmpty() && !t.equals("shalom", true) && !c.startsWith(t)) "$t. $c" else c
        return Envio(fuente, recojo.replace(todo) { "${it.groupValues[1]}****" }.take(400))
    }

    private fun limpio(s: String) = s.replace(Regex("""\s+"""), " ").trim()
}
